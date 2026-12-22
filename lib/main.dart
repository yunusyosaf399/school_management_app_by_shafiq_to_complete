import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/supabase_config.dart';
import 'core/school_profile.dart';
import 'database/app_database.dart';
import 'features/auth/login_page.dart';
import 'features/dashboard/dashboard_page.dart';
import 'services/auto_sync_service.dart';
import 'services/school_account_service.dart';
import 'widgets/school_profile_fields.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    AppDatabase.requireVerifiedSchool();
    await Supabase.initialize(
      url: SupabaseConfig.projectUrl,
      publishableKey: SupabaseConfig.publishableKey,
    );
    runApp(const SchoolManagementApp());
  } catch (_) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Startup failed. Check your connection and restart the app. Your local records have not been deleted.',
              ),
            ),
          ),
        ),
      ),
    );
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
    subscription = client.auth.onAuthStateChange.listen(
      (state) {
        final next = state.session?.user.id;
        if (next != userId || state.event == AuthChangeEvent.signedOut) {
          AutoSyncService.instance.stop();
          AppDatabase.setActive(null);
          if (mounted)
            setState(() {
              userId = next;
              generation++;
            });
        }
      },
      onError: (Object _) {
        // A transient refresh/network error does not grant another user access.
        if (client.auth.currentSession == null && mounted) {
          AutoSyncService.instance.stop();
          AppDatabase.setActive(null);
          setState(() {
            userId = null;
            generation++;
          });
        }
      },
    );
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
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4F46E5)),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
    ),
    home: userId == null ? const LoginPage() : StartupPage(userId: userId!),
  );
}

/// Open a workspace only after the backend has verified the school owner.
class StartupPage extends StatefulWidget {
  const StartupPage({super.key, required this.userId});
  final String userId;
  @override
  State<StartupPage> createState() => _StartupPageState();
}

class _StartupPageState extends State<StartupPage> {
  final client = Supabase.instance.client;
  late final account = SchoolAccountService(client);
  final form = GlobalKey<FormState>();
  bool busy = true;
  bool allowed = false;
  bool needsRegistration = false;
  String? error;

  @override
  void initState() {
    super.initState();
    verify();
  }

  Future<void> verify({SchoolProfile? details}) async {
    if (!mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    var openingWorkspace = false;
    try {
      final owner = (await client.auth.getUser()).user;
      if (!mounted || client.auth.currentSession?.user.id != widget.userId)
        return;
      if (owner == null || owner.id != widget.userId) {
        throw StateError('The account could not be verified.');
      }

      var cloud = await account.findOwnedSchool(owner.id);
      if (!mounted || client.auth.currentSession?.user.id != owner.id) return;
      if (cloud == null) {
        final draft = details ?? account.registrationDraft(owner);
        if (draft == null) {
          setState(() => needsRegistration = true);
          return;
        }
        cloud = await account.register(owner.id, draft);
      }

      if (!mounted || client.auth.currentSession?.user.id != owner.id) return;
      openingWorkspace = true;
      final workspace = await account.openWorkspace(owner, cloud);
      if (!mounted || client.auth.currentSession?.user.id != owner.id) return;
      AppDatabase.setActive(workspace);
      AutoSyncService.instance.start();
      setState(() => allowed = true);
    } on AuthException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (e) {
      if (mounted) {
        setState(() {
          if (e is StateError) {
            error = e.message.toString();
          } else if (openingWorkspace) {
            error = 'Signed in, but the school database could not be opened on this device.';
          } else {
            error = 'Could not retrieve school details from Supabase. Try again.';
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> signOut() async {
    try {
      await client.auth.signOut();
    } catch (_) {
      if (mounted) setState(() => error = 'Sign out failed. Try again.');
    }
  }

  SchoolProfile details = SchoolProfile(
    name: '',
    registrationYear: SchoolProfile.defaultAcademicYear(),
  );

  void completeRegistration() {
    if (busy || !form.currentState!.validate()) return;
    form.currentState!.save();
    verify(details: details);
  }

  @override
  Widget build(BuildContext context) {
    if (allowed && client.auth.currentSession?.user.id == widget.userId) {
      return const DashboardPage();
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('School access'),
        actions: [
          TextButton(
            onPressed: busy ? null : signOut,
            child: const Text('Sign out'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (busy) const LinearProgressIndicator(),
                    if (needsRegistration) ...[
                      Text(
                        'Complete school registration',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 12),
                      SchoolProfileFields(
                        initial: details,
                        includeYear: true,
                        enabled: !busy,
                        onSaved: (profile) => details = profile,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: busy ? null : completeRegistration,
                        child: const Text('Save school and continue'),
                      ),
                    ],
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    if (!busy && error != null && !needsRegistration)
                      OutlinedButton(
                        onPressed: verify,
                        child: const Text('Retry access check'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
