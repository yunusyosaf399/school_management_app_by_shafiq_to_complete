import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/supabase_config.dart';
import 'database/app_database.dart';
import 'features/auth/login_page.dart';
import 'features/setup/school_setup_page.dart';
import 'services/auto_sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // =====================================================
  // LOCAL SQLITE
  // =====================================================

  await AppDatabase.instance.database;

  // =====================================================
  // SUPABASE
  // =====================================================

  bool supabaseInitialized = false;

  try {
    await Supabase.initialize(
      url: SupabaseConfig.projectUrl,
      publishableKey: SupabaseConfig.publishableKey,
    );

    supabaseInitialized = true;
  } catch (_) {
    // Supabase failure must never prevent
    // the offline SQLite app from starting.
    supabaseInitialized = false;
  }

  // =====================================================
  // START APP
  // =====================================================

  runApp(
    const SchoolManagementApp(),
  );

  // =====================================================
  // AUTOMATIC CLOUD SYNC
  // =====================================================

  if (supabaseInitialized) {
    AutoSyncService.instance.start();
  }
}

class SchoolManagementApp extends StatelessWidget {
  const SchoolManagementApp({
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'School Management System',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4F46E5),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF9FAFB),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      home: const StartupPage(),
    );
  }
}

class StartupPage extends StatefulWidget {
  const StartupPage({
    super.key,
  });

  @override
  State<StartupPage> createState() =>
      _StartupPageState();
}

class _StartupPageState extends State<StartupPage> {
  bool? isConfigured;

  @override
  void initState() {
    super.initState();

    checkSetup();
  }

  Future<void> checkSetup() async {
    final configured =
        await AppDatabase.instance
            .isSchoolConfigured();

    if (!mounted) return;

    setState(() {
      isConfigured = configured;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (isConfigured == null) {
      return const Scaffold(
        backgroundColor: Color(0xFFF5F7FB),
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (isConfigured == true) {
      return const LoginPage();
    }

    return const SchoolSetupPage();
  }
}