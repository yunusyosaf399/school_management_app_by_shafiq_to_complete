import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'core/supabase_config.dart';
import 'database/app_database.dart';
import 'features/auth/login_page.dart';
import 'features/dashboard/dashboard_page.dart';
import 'services/auto_sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await AppDatabase.instance.database;
    await Supabase.initialize(
      url: SupabaseConfig.projectUrl,
      publishableKey: SupabaseConfig.publishableKey,
    );
    runApp(const SchoolManagementApp());
  } catch (_) {
    runApp(const MaterialApp(home: Scaffold(body: Center(
      child: Padding(padding: EdgeInsets.all(24), child: Text('Startup failed. Check your connection and restart the app. Your local records have not been deleted.')),
    )))));
  }
}

class SchoolManagementApp extends StatefulWidget {
  const SchoolManagementApp({super.key});
  @override
  State<SchoolManagementApp> createState() => _SchoolManagementAppState();
}

class _SchoolManagementAppState extends State<SchoolManagementApp> {
  final client = Supabase.instance.client;
  StreamSubscription<AuthState>? subscription;
  String? userId;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    userId = client.auth.currentSession?.user.id;
    subscription = client.auth.onAuthStateChange.listen((state) {
      final next = state.session?.user.id;
      if (next != userId || state.event == AuthChangeEvent.signedOut) {
        AutoSyncService.instance.stop();
        if (mounted) setState(() { userId = next; generation++; });
      }
    }, onError: (Object _) {
      // A transient refresh/network error does not grant another user access.
      if (client.auth.currentSession == null && mounted) {
        AutoSyncService.instance.stop();
        setState(() { userId = null; generation++; });
      }
    });
  }

  @override
  void dispose() {
    subscription?.cancel();
    AutoSyncService.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    key: ValueKey(generation),
    debugShowCheckedModeBanner: false,
    title: 'School Management System',
    theme: ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4F46E5)),
      inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder())),
    home: userId == null ? const LoginPage() : StartupPage(userId: userId!),
  );
}

/// Owner-only access to this single-school local database. A different
/// authenticated account must not see the previous user's local records.
class StartupPage extends StatefulWidget {
  const StartupPage({super.key, required this.userId});
  final String userId;
  @override
  State<StartupPage> createState() => _StartupPageState();
}

class _StartupPageState extends State<StartupPage> {
  final client = Supabase.instance.client;
  final db = AppDatabase.instance;
  final schoolName = TextEditingController();
  final academicYear = TextEditingController(text: '${DateTime.now().year}-${DateTime.now().year + 1}');
  bool busy = true;
  bool allowed = false;
  bool setup = false;
  String? error;
  Map<String, dynamic>? existingCloudSchool;

  @override
  void initState() {
    super.initState();
    verify();
  }

  @override
  void dispose() {
    schoolName.dispose();
    academicYear.dispose();
    super.dispose();
  }

  void checkSession() {
    if (!mounted || client.auth.currentSession?.user.id != widget.userId) {
      throw StateError('Session changed. Sign in again.');
    }
  }

  Future<void> verify() async {
    if (!mounted) return;
    setState(() { busy = true; allowed = false; setup = false; error = null; });
    AutoSyncService.instance.stop();
    try {
      final response = await client.auth.getUser();
      checkSession();
      if (response.user?.id != widget.userId) throw StateError('Account could not be verified.');
      final schoolId = await db.getSchoolSyncId();
      final schools = await client.from('schools').select('id,school_name,address,phone,email,owner_user_id,deleted_at')
        .eq('owner_user_id', widget.userId).isFilter('deleted_at', null);
      checkSession();
      if (schoolId != null) {
        if (!schools.any((s) => s['id'] == schoolId)) {
          throw StateError('This device contains a different or unlinked school. Sign in as its registered owner. Existing local records have been preserved.');
        }
        setState(() => allowed = true);
        AutoSyncService.instance.start();
      } else {
        if (schools.length > 1) throw StateError('More than one school belongs to this account. Contact your administrator before selecting a school.');
        existingCloudSchool = schools.isEmpty ? null : schools.single;
        schoolName.text = existingCloudSchool?['school_name']?.toString() ?? '';
        setState(() => setup = true);
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> configure() async {
    if (busy) return;
    final name = schoolName.text.trim();
    final year = academicYear.text.trim();
    if (name.isEmpty || year.isEmpty) {
      setState(() => error = 'Enter a school name and academic year.');
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      checkSession();
      var cloud = existingCloudSchool;
      if (cloud == null) {
        final id = const Uuid().v4();
        await client.from('schools').insert({
          'id': id, 'school_name': name, 'owner_user_id': widget.userId,
        });
        checkSession();
        cloud = {'id': id, 'school_name': name};
        existingCloudSchool = cloud;
      }
      checkSession();
      // The old local password column is retained for compatibility, but
      // the actual Supabase password is never saved in SQLite.
      await db.createInitialSchool(
        existingSchoolSyncId: cloud['id'] as String,
        schoolName: cloud['school_name']?.toString() ?? name,
        academicYear: year,
        address: cloud['address']?.toString() ?? '',
        phone: cloud['phone']?.toString() ?? '',
        email: cloud['email']?.toString() ?? '',
        adminName: client.auth.currentUser?.email ?? 'Administrator',
        username: widget.userId,
        password: const Uuid().v4(),
      );
      checkSession();
      await verify();
    } catch (e) {
      if (mounted) setState(() { busy = false; error = e.toString(); });
    }
  }

  Future<void> signOut() async {
    try { await client.auth.signOut(); }
    catch (e) { if (mounted) setState(() => error = 'Sign out failed: $e'); }
  }

  @override
  Widget build(BuildContext context) {
    if (allowed && client.auth.currentSession?.user.id == widget.userId) return const DashboardPage();
    return Scaffold(
      appBar: AppBar(title: const Text('School access'), actions: [
        TextButton(onPressed: busy ? null : signOut, child: const Text('Sign out')),
      ]),
      body: SafeArea(child: Center(child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: Column(
          mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (busy) const Center(child: CircularProgressIndicator()),
            if (!busy && setup) ...[
              Text(existingCloudSchool == null ? 'Set up your school' : 'Connect your existing school', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 12),
              TextField(controller: schoolName, readOnly: existingCloudSchool != null, decoration: const InputDecoration(labelText: 'School name')),
              const SizedBox(height: 12),
              TextField(controller: academicYear, decoration: const InputDecoration(labelText: 'Academic year')),
              const SizedBox(height: 12),
              if (existingCloudSchool != null) const Text('Cloud-synchronized records can be restored. Local-only fees and exams from another device cannot be restored from Supabase.'),
              FilledButton(onPressed: configure, child: const Text('Continue')),
            ],
            if (error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
            if (!busy && error != null) OutlinedButton(onPressed: verify, child: const Text('Retry access check')),
          ],
        )),
      ))),
    );
  }
}
