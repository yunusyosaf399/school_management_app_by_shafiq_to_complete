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
    if (!_started || _running) return;

    final client = Supabase.instance.client;
    final owner = client.auth.currentSession?.user.id;
    if (owner == null) {
      status.value = CloudSyncState.signedOut;
      return;
    }
    final workspace = AppDatabase.instance;
    _running = true;
    try {
      await workspace.inScope(() => _syncWorkspace(owner));
    } finally {
      _running = false;
    }
  }

  Future<void> _syncWorkspace(String owner) async {
    final client = Supabase.instance.client;
    bool sameSession() => _started && client.auth.currentUser?.id == owner;
    try {
      final app = AppDatabase.instance;
      final schoolId = await app.getSchoolSyncId();
      if (schoolId == null || !sameSession()) return;
      final owned = await client.from('schools').select('id')
          .eq('id', schoolId).eq('owner_user_id', owner)
          .isFilter('deleted_at', null).maybeSingle();
      if (!sameSession()) return;
      if (owned == null) {
        status.value = CloudSyncState.unavailable;
        return;
      }

      final pendingBefore = await app.getPendingSyncCount();
      if (!sameSession()) return;
      pendingCount.value = pendingBefore;
      status.value = CloudSyncState.syncing;

      var cloudProblem = false;
      if (pendingBefore > 0) {
        try {
          final result = await SyncService.instance.syncNow();
          cloudProblem = result.failedCount > 0;
        } catch (_) {
          cloudProblem = true;
        }
      }

      if (!sameSession()) return;
      try {
        final result = await PullSyncService.instance.pullNow();
        cloudProblem = cloudProblem || result.failedCount > 0;
      } catch (_) {
        cloudProblem = true;
      }

      final pendingAfter = await app.getPendingSyncCount();
      if (!sameSession()) return;
      pendingCount.value = pendingAfter;
      status.value = cloudProblem ? CloudSyncState.unavailable
          : pendingAfter > 0 ? CloudSyncState.pending : CloudSyncState.synced;
    } catch (_) {
      if (sameSession()) status.value = CloudSyncState.unavailable;
    }
  }

  // =====================================================
  // MANUAL FULL SYNC
  // =====================================================

  Future<void> syncNow() async {
    await syncIfNeeded();
  }
}