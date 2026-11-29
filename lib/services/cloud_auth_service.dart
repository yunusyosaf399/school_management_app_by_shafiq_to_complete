import 'package:supabase_flutter/supabase_flutter.dart';

import '../database/app_database.dart';

class CloudConnectResult {
  final bool success;
  final String message;
  final bool requiresEmailConfirmation;

  const CloudConnectResult({
    required this.success,
    required this.message,
    this.requiresEmailConfirmation = false,
  });
}

class CloudAuthService {
  CloudAuthService._();

  static final CloudAuthService instance =
      CloudAuthService._();

  SupabaseClient get _client =>
      Supabase.instance.client;

  User? get currentUser =>
      _client.auth.currentUser;

  Session? get currentSession =>
      _client.auth.currentSession;

  bool get isSignedIn =>
      currentUser != null &&
      currentSession != null;

  String get currentEmail =>
      currentUser?.email ?? '';

  // =====================================================
  // CREATE CLOUD ACCOUNT
  // =====================================================

  Future<CloudConnectResult> createAccount({
    required String email,
    required String password,
  }) async {
    try {
      final response =
          await _client.auth.signUp(
        email: email.trim(),
        password: password,
      );

      if (response.user == null) {
        return const CloudConnectResult(
          success: false,
          message:
              'Cloud account could not be created.',
        );
      }

      // If email confirmation is enabled,
      // Supabase may create the user without
      // creating an authenticated session yet.
      if (response.session == null) {
        return const CloudConnectResult(
          success: false,
          requiresEmailConfirmation: true,
          message:
              'Account created. Please check your email, '
              'confirm the account, then return and sign in.',
        );
      }

      await connectCurrentSchool();

      return const CloudConnectResult(
        success: true,
        message:
            'Cloud account created and school connected.',
      );
    } catch (e) {
      return CloudConnectResult(
        success: false,
        message: _cleanError(e),
      );
    }
  }

  // =====================================================
  // SIGN IN
  // =====================================================

  Future<CloudConnectResult> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final response =
          await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );

      if (response.user == null ||
          response.session == null) {
        return const CloudConnectResult(
          success: false,
          message:
              'Cloud sign in was not completed.',
        );
      }

      await connectCurrentSchool();

      return const CloudConnectResult(
        success: true,
        message:
            'Cloud account connected successfully.',
      );
    } catch (e) {
      return CloudConnectResult(
        success: false,
        message: _cleanError(e),
      );
    }
  }

  // =====================================================
  // CONNECT LOCAL SCHOOL TO CLOUD USER
  // =====================================================

  Future<void> connectCurrentSchool() async {
    final user = currentUser;

    if (user == null) {
      throw Exception(
        'You must sign in to the cloud first.',
      );
    }

    final localSchool =
        await AppDatabase.instance
            .getSchoolForSync();

    if (localSchool == null) {
      throw Exception(
        'Local school record was not found.',
      );
    }

    final schoolSyncId =
        localSchool['sync_id']
                ?.toString() ??
            '';

    if (schoolSyncId.isEmpty) {
      throw Exception(
        'Local school UUID was not found.',
      );
    }

    final createdAt =
        localSchool['created_at']
                ?.toString() ??
            DateTime.now()
                .toUtc()
                .toIso8601String();

    final updatedAt =
        localSchool['updated_at']
                ?.toString() ??
            createdAt;

    // ===================================================
    // CREATE / UPDATE CLOUD SCHOOL
    // ===================================================

    await _client
        .from('schools')
        .upsert(
      {
        'id': schoolSyncId,

        'school_name':
            localSchool['school_name']
                    ?.toString() ??
                '',

        'address': _nullIfEmpty(
          localSchool['address'],
        ),

        'phone': _nullIfEmpty(
          localSchool['phone'],
        ),

        'email': _nullIfEmpty(
          localSchool['email'],
        ),

        'owner_user_id':
            user.id,

        'created_at':
            createdAt,

        'updated_at':
            updatedAt,

        'deleted_at':
            localSchool['deleted_at'],
      },
      onConflict: 'id',
    );

    // ===================================================
    // ADD USER AS SCHOOL ADMIN MEMBER
    // ===================================================

    await _client
        .from('school_members')
        .upsert(
      {
        'school_id':
            schoolSyncId,

        'user_id':
            user.id,

        'role':
            'admin',
      },
      onConflict:
          'school_id,user_id',
    );

    // ===================================================
    // LOCAL SCHOOL IS NOW SYNCED
    // ===================================================

    await AppDatabase.instance
        .markEntitySynced(
      entityType: 'school',
      syncId: schoolSyncId,
    );

    await _removeSchoolFromQueue(
      schoolSyncId,
    );
  }

  // =====================================================
  // REMOVE SCHOOL SYNC QUEUE ITEM
  // =====================================================

  Future<void> _removeSchoolFromQueue(
    String schoolSyncId,
  ) async {
    final pending =
        await AppDatabase.instance
            .getPendingSyncItems(
      limit: 10000,
    );

    for (final item in pending) {
      final entityType =
          item['entity_type']
                  ?.toString() ??
              '';

      final entitySyncId =
          item['entity_sync_id']
                  ?.toString() ??
              '';

      if (entityType == 'school' &&
          entitySyncId == schoolSyncId) {
        final queueId =
            item['id'] as int;

        await AppDatabase.instance
            .removeSyncQueueItem(
          queueId,
        );
      }
    }
  }

  // =====================================================
  // SIGN OUT CLOUD ACCOUNT
  // =====================================================

  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  // =====================================================
  // HELPERS
  // =====================================================

  String? _nullIfEmpty(
    Object? value,
  ) {
    final text =
        value?.toString().trim() ?? '';

    if (text.isEmpty) {
      return null;
    }

    return text;
  }

  String _cleanError(
    Object error,
  ) {
    String message =
        error.toString();

    message = message
        .replaceFirst(
          'AuthException(message: ',
          '',
        )
        .replaceFirst(
          'PostgrestException(message: ',
          '',
        )
        .replaceFirst(
          'Exception: ',
          '',
        );

    return message;
  }
}