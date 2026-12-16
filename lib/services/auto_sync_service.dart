import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../database/app_database.dart';
import 'pull_sync_service.dart';
import 'sync_service.dart';

// =====================================================
// CLOUD SYNC STATUS
// =====================================================

enum CloudSyncState {
  signedOut,
  syncing,
  synced,
  pending,
  unavailable,
}

// =====================================================
// AUTO SYNC SERVICE
// =====================================================

class AutoSyncService {
  AutoSyncService._();

  static final AutoSyncService instance =
      AutoSyncService._();

  Timer? _timer;

  bool _started = false;
  bool _running = false;

  bool get isRunning => _running;

  // =====================================================
  // LIVE STATUS
  // =====================================================

  final ValueNotifier<CloudSyncState> status =
      ValueNotifier<CloudSyncState>(
    CloudSyncState.signedOut,
  );

  final ValueNotifier<int> pendingCount =
      ValueNotifier<int>(0);

  // =====================================================
  // START AUTOMATIC SYNC
  // =====================================================

  void start() {
    if (_started) {
      return;
    }

    _started = true;

    // First synchronization shortly after startup.
    Future.delayed(
      const Duration(seconds: 3),
      () {
        if (_started) syncIfNeeded();
      },
    );

    // Then synchronize every 30 seconds.
    _timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) {
        syncIfNeeded();
      },
    );
  }

  // =====================================================
  // STOP AUTOMATIC SYNC
  // =====================================================

  void stop() {
    _timer?.cancel();

    _timer = null;
    _started = false;

    status.value =
        CloudSyncState.signedOut;
  }

  // =====================================================
  // REFRESH PENDING COUNT
  // =====================================================

  Future<void> refreshPendingCount() async {
    try {
      final count =
          await AppDatabase.instance
              .getPendingSyncCount();

      pendingCount.value = count;

      final session =
          Supabase.instance.client.auth.currentSession;

      if (session == null) {
        status.value =
            CloudSyncState.signedOut;

        return;
      }

      if (!_running) {
        if (count > 0) {
          status.value =
              CloudSyncState.pending;
        } else {
          status.value =
              CloudSyncState.synced;
        }
      }
    } catch (_) {
      // Do not interrupt offline use.
    }
  }

  // =====================================================
  // AUTOMATIC PUSH + PULL
  // =====================================================

  Future<void> syncIfNeeded() async {
    if (!_started || _running) {
      return;
    }

    try {
      final client =
          Supabase.instance.client;

      final session =
          client.auth.currentSession;

      final pendingBefore =
          await AppDatabase.instance
              .getPendingSyncCount();

      pendingCount.value =
          pendingBefore;

      // No Supabase session.
      if (session == null) {
        status.value =
            CloudSyncState.signedOut;

        return;
      }

      _running = true;
      final schoolId = await AppDatabase.instance.getSchoolSyncId();
      if (schoolId == null) return;
      final owned = await client.from('schools').select('id')
          .eq('id', schoolId).eq('owner_user_id', session.user.id)
          .isFilter('deleted_at', null).maybeSingle();
      if (owned == null || !_started || client.auth.currentUser?.id != session.user.id) {
        status.value = CloudSyncState.unavailable;
        return;
      }

      status.value =
          CloudSyncState.syncing;

      bool cloudProblem = false;

      // =================================================
      // STEP 1:
      // SQLITE -> SUPABASE
      // =================================================

      if (pendingBefore > 0) {
        try {
          final pushResult =
              await SyncService.instance
                  .syncNow();

          if (pushResult.failedCount > 0) {
            cloudProblem = true;
          }
        } catch (_) {
          cloudProblem = true;
        }
      }

      // =================================================
      // STEP 2:
      // SUPABASE -> SQLITE
      // =================================================

      if (!_started || client.auth.currentUser?.id != session.user.id) return;
      try {
        final pullResult =
            await PullSyncService.instance
                .pullNow();

        if (pullResult.failedCount > 0) {
          cloudProblem = true;
        }
      } catch (_) {
        cloudProblem = true;
      }

      // =================================================
      // FINAL STATUS
      // =================================================

      final pendingAfter =
          await AppDatabase.instance
              .getPendingSyncCount();

      pendingCount.value =
          pendingAfter;

      if (cloudProblem) {
        status.value =
            CloudSyncState.unavailable;
      } else if (pendingAfter > 0) {
        status.value =
            CloudSyncState.pending;
      } else {
        status.value =
            CloudSyncState.synced;
      }
    } catch (_) {
      status.value =
          CloudSyncState.unavailable;

      try {
        await refreshPendingCount();
      } catch (_) {
        // Ignore.
      }
    } finally {
      _running = false;
    }
  }

  // =====================================================
  // MANUAL FULL SYNC
  // =====================================================

  Future<void> syncNow() async {
    await syncIfNeeded();
  }
}