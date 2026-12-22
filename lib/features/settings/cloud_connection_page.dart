import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../database/app_database.dart';
import '../../services/auto_sync_service.dart';

class CloudConnectionPage extends StatefulWidget {
  const CloudConnectionPage({
    super.key,
  });

  @override
  State<CloudConnectionPage> createState() =>
      _CloudConnectionPageState();
}

class _CloudConnectionPageState
    extends State<CloudConnectionPage> {
  bool loading = true;
  bool syncing = false;
  bool signingOut = false;

  int pendingCount = 0;
  int failedCount = 0;

  List<Map<String, Object?>> failedItems = [];

  String? email;

  @override
  void initState() {
    super.initState();

    _loadStatus();
  }

  // =====================================================
  // LOAD STATUS
  // =====================================================

  Future<void> _loadStatus() async {
    if (mounted) {
      setState(() {
        loading = true;
      });
    }

    try {
      final session =
          Supabase.instance.client.auth.currentSession;

      email =
          session?.user.email;

      final db =
          await AppDatabase.instance.database;

      final queue =
          await db.query(
        'sync_queue',
        orderBy: 'updated_at DESC',
      );

      final failed =
          queue.where(
        (row) {
          final error =
              row['last_error']
                      ?.toString()
                      .trim() ??
                  '';

          return error.isNotEmpty;
        },
      ).toList();

      if (!mounted) return;

      setState(() {
        pendingCount =
            queue.length;

        failedItems =
            failed;

        failedCount =
            failed.length;

        loading = false;
      });

      await AutoSyncService.instance
          .refreshPendingCount();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loading = false;
      });

      _showMessage(
        'Could not read cloud status: $e',
      );
    }
  }

  // =====================================================
  // SYNC NOW
  // =====================================================

  Future<void> _syncNow() async {
    if (syncing) {
      return;
    }

    setState(() {
      syncing = true;
    });

    try {
      await AutoSyncService.instance
          .syncNow();

      await Future<void>.delayed(
        const Duration(
          milliseconds: 400,
        ),
      );

      await _loadStatus();

      if (!mounted) return;

      setState(() {
        syncing = false;
      });

      if (failedCount == 0 &&
          pendingCount == 0) {
        _showMessage(
          'Synchronization completed successfully.',
        );
      } else if (failedCount > 0) {
        _showMessage(
          '$failedCount item(s) failed to synchronize. See the error below.',
        );
      } else {
        _showMessage(
          '$pendingCount item(s) remain pending.',
        );
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        syncing = false;
      });

      await _loadStatus();

      _showMessage(
        'Synchronization error: $e',
      );
    }
  }

  // =====================================================
  // REFRESH
  // =====================================================

  Future<void> _refresh() async {
    await AutoSyncService.instance
        .refreshPendingCount();

    await _loadStatus();
  }

  // =====================================================
  // SIGN OUT
  // =====================================================

  Future<void> _signOut() async {
    final shouldSignOut =
        await showDialog<bool>(
      context: context,
      builder: (
        context,
      ) {
        return AlertDialog(
          title: const Text(
            'Cloud Sign Out',
          ),
          content: const Text(
            'Sign out from the Supabase cloud account?\n\n'
            'Your local records will be preserved. Sign in again to access them.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(
                  context,
                  false,
                );
              },
              child: const Text(
                'Cancel',
              ),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(
                  context,
                  true,
                );
              },
              child: const Text(
                'Sign Out',
              ),
            ),
          ],
        );
      },
    );

    if (shouldSignOut != true ||
        !mounted) {
      return;
    }

    setState(() {
      signingOut = true;
    });

    try {
      await Supabase.instance.client.auth
          .signOut();

      AutoSyncService.instance.stop();

      await AutoSyncService.instance
          .refreshPendingCount();

      if (!mounted) return;

      setState(() {
        signingOut = false;
      });

      await _loadStatus();

      _showMessage(
        'Cloud account signed out.',
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        signingOut = false;
      });

      _showMessage(
        'Could not sign out: $e',
      );
    }
  }

  // =====================================================
  // MAIN BUILD
  // =====================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    final session =
        Supabase.instance.client.auth.currentSession;

    final signedIn =
        session != null;

    return Container(
      color: const Color(
        0xFFF5F7FB,
      ),
      child: Column(
        children: [
          _buildHeader(),

          Expanded(
            child: loading
                ? const Center(
                    child:
                        CircularProgressIndicator(),
                  )
                : SingleChildScrollView(
                    padding:
                        const EdgeInsets.all(
                      28,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints:
                            const BoxConstraints(
                          maxWidth: 820,
                        ),
                        child: Column(
                          children: [
                            _buildAccountCard(
                              signedIn,
                            ),

                            const SizedBox(
                              height: 18,
                            ),

                            _buildConnectionCard(
                              signedIn,
                            ),

                            const SizedBox(
                              height: 18,
                            ),

                            _buildSyncStatusCard(),

                            if (failedItems
                                .isNotEmpty) ...[
                              const SizedBox(
                                height: 18,
                              ),

                              _buildFailedItemsCard(),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // HEADER
  // =====================================================

  Widget _buildHeader() {
    return Container(
      width:
          double.infinity,
      color:
          Colors.white,
      padding:
          const EdgeInsets.fromLTRB(
        28,
        22,
        28,
        18,
      ),
      child: const Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          Text(
            'Cloud Connection',
            style: TextStyle(
              fontSize: 26,
              fontWeight:
                  FontWeight.bold,
            ),
          ),

          SizedBox(
            height: 4,
          ),

          Text(
            'Connect and synchronize this offline school database with Supabase.',
            style: TextStyle(
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // ACCOUNT CARD
  // =====================================================

  Widget _buildAccountCard(
    bool signedIn,
  ) {
    return _card(
      child: Row(
        children: [
          _circleIcon(
            signedIn
                ? Icons.cloud_done_outlined
                : Icons.cloud_off_outlined,
            signedIn
                ? const Color(
                    0xFF2E7D32,
                  )
                : const Color(
                    0xFF757575,
                  ),
            signedIn
                ? const Color(
                    0xFFE8F5E9,
                  )
                : const Color(
                    0xFFF3F4F6,
                  ),
          ),

          const SizedBox(
            width: 15,
          ),

          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  signedIn
                      ? 'Cloud Account Signed In'
                      : 'Cloud Account Signed Out',
                  style:
                      const TextStyle(
                    fontSize: 17,
                    fontWeight:
                        FontWeight.bold,
                  ),
                ),

                const SizedBox(
                  height: 3,
                ),

                Text(
                  signedIn
                      ? (email ??
                          'Supabase account')
                      : 'Sign in to synchronize school data.',
                  style:
                      const TextStyle(
                    color: Colors.grey,
                  ),
                ),
              ],
            ),
          ),

          if (pendingCount > 0)
            Container(
              padding:
                  const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 5,
              ),
              decoration:
                  BoxDecoration(
                color:
                    const Color(
                  0xFFFFF3E0,
                ),
                borderRadius:
                    BorderRadius.circular(
                  20,
                ),
              ),
              child: Text(
                '$pendingCount pending',
                style:
                    const TextStyle(
                  color:
                      Color(
                    0xFFEF6C00,
                  ),
                  fontSize: 11,
                  fontWeight:
                      FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // =====================================================
  // CONNECTION CARD
  // =====================================================

  Widget _buildConnectionCard(
    bool signedIn,
  ) {
    return _card(
      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _circleIcon(
                signedIn
                    ? Icons
                        .cloud_queue_outlined
                    : Icons
                        .cloud_off_outlined,
                signedIn
                    ? const Color(
                        0xFF2E7D32,
                      )
                    : const Color(
                        0xFF757575,
                      ),
                signedIn
                    ? const Color(
                        0xFFE8F5E9,
                      )
                    : const Color(
                        0xFFF3F4F6,
                      ),
              ),

              const SizedBox(
                width: 14,
              ),

              Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment
                          .start,
                  children: [
                    Text(
                      signedIn
                          ? 'Cloud Account Connected'
                          : 'Cloud Account Not Connected',
                      style:
                          const TextStyle(
                        fontSize: 17,
                        fontWeight:
                            FontWeight.bold,
                      ),
                    ),

                    const SizedBox(
                      height: 3,
                    ),

                    Text(
                      signedIn
                          ? 'The local school is linked to an authenticated Supabase account.'
                          : 'Local records are preserved on this device.',
                      style:
                          const TextStyle(
                        color:
                            Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (signedIn) ...[
            const SizedBox(
              height: 20,
            ),

            _detailRow(
              'Email',
              email ?? '-',
            ),

            const SizedBox(
              height: 10,
            ),

            _detailRow(
              'Pending Sync',
              '$pendingCount item(s)',
            ),

            const SizedBox(
              height: 18,
            ),

            SizedBox(
              width:
                  double.infinity,
              height:
                  48,
              child:
                  FilledButton.icon(
                onPressed:
                    syncing
                        ? null
                        : _syncNow,
                icon: syncing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child:
                            CircularProgressIndicator(
                          strokeWidth:
                              2,
                        ),
                      )
                    : const Icon(
                        Icons
                            .sync_rounded,
                      ),
                label: Text(
                  syncing
                      ? 'Synchronizing...'
                      : pendingCount > 0
                          ? 'Sync Now ($pendingCount pending)'
                          : 'Sync Now',
                ),
              ),
            ),

            const SizedBox(
              height: 10,
            ),

            Row(
              children: [
                Expanded(
                  child:
                      OutlinedButton.icon(
                    onPressed:
                        syncing
                            ? null
                            : _refresh,
                    icon:
                        const Icon(
                      Icons
                          .refresh_rounded,
                    ),
                    label:
                        const Text(
                      'Refresh Cloud Connection',
                    ),
                  ),
                ),

                const SizedBox(
                  width: 10,
                ),

                OutlinedButton.icon(
                  onPressed:
                      signingOut
                          ? null
                          : _signOut,
                  icon: signingOut
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child:
                              CircularProgressIndicator(
                            strokeWidth:
                                2,
                          ),
                        )
                      : const Icon(
                          Icons
                              .logout_outlined,
                        ),
                  label: const Text(
                    'Cloud Sign Out',
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // =====================================================
  // SYNC STATUS CARD
  // =====================================================

  Widget _buildSyncStatusCard() {
    final hasFailure =
        failedCount > 0;

    final clean =
        pendingCount == 0 &&
            failedCount == 0;

    Color color;
    Color background;
    IconData icon;
    String title;
    String description;

    if (hasFailure) {
      color =
          const Color(
        0xFFC62828,
      );

      background =
          const Color(
        0xFFFFEBEE,
      );

      icon =
          Icons.error_outline_rounded;

      title =
          'Synchronization Needs Attention';

      description =
          '$failedCount item(s) failed. '
          '$pendingCount item(s) remain pending.';
    } else if (clean) {
      color =
          const Color(
        0xFF2E7D32,
      );

      background =
          const Color(
        0xFFE8F5E9,
      );

      icon =
          Icons.check_circle_outline;

      title =
          'Synchronization Complete';

      description =
          'All queued local changes have been synchronized.';
    } else {
      color =
          const Color(
        0xFFEF6C00,
      );

      background =
          const Color(
        0xFFFFF3E0,
      );

      icon =
          Icons.schedule_outlined;

      title =
          'Synchronization Pending';

      description =
          '$pendingCount item(s) are waiting to synchronize.';
    }

    return Container(
      width:
          double.infinity,
      padding:
          const EdgeInsets.all(
        18,
      ),
      decoration:
          BoxDecoration(
        color:
            background,
        borderRadius:
            BorderRadius.circular(
          14,
        ),
        border: Border.all(
          color:
              color.withValues(
            alpha: 0.20,
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: color,
            size: 26,
          ),

          const SizedBox(
            width: 14,
          ),

          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style:
                      TextStyle(
                    color: color,
                    fontWeight:
                        FontWeight.bold,
                    fontSize: 15,
                  ),
                ),

                const SizedBox(
                  height: 4,
                ),

                Text(
                  description,
                  style:
                      TextStyle(
                    color:
                        color.withValues(
                      alpha: 0.85,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // FAILED ITEMS
  // =====================================================

  Widget _buildFailedItemsCard() {
    return _card(
      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons
                    .bug_report_outlined,
                color:
                    Color(
                  0xFFC62828,
                ),
              ),

              SizedBox(
                width: 10,
              ),

              Text(
                'Synchronization Error Details',
                style:
                    TextStyle(
                  fontSize: 17,
                  fontWeight:
                      FontWeight.bold,
                ),
              ),
            ],
          ),

          const SizedBox(
            height: 6,
          ),

          const Text(
            'The local record is safe. The error below explains why Supabase rejected the synchronization.',
            style:
                TextStyle(
              color:
                  Colors.grey,
            ),
          ),

          const SizedBox(
            height: 16,
          ),

          ...failedItems.map(
            (item) =>
                _buildFailedItem(
              item,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFailedItem(
    Map<String, Object?> item,
  ) {
    final entityType =
        item['entity_type']
                ?.toString() ??
            'Unknown';

    final operation =
        item['operation']
                ?.toString() ??
            '-';

    final syncId =
        item['entity_sync_id']
                ?.toString() ??
            '-';

    final lastError =
        item['last_error']
                ?.toString()
                .trim() ??
            'Unknown synchronization error.';

    final updatedAt =
        item['updated_at']
                ?.toString() ??
            '-';

    return Container(
      width:
          double.infinity,
      margin:
          const EdgeInsets.only(
        bottom: 12,
      ),
      padding:
          const EdgeInsets.all(
        15,
      ),
      decoration:
          BoxDecoration(
        color:
            const Color(
          0xFFFFF7F7,
        ),
        borderRadius:
            BorderRadius.circular(
          12,
        ),
        border:
            Border.all(
          color:
              const Color(
            0xFFFFCDD2,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  entityType,
                  style:
                      const TextStyle(
                    fontWeight:
                        FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),

              Container(
                padding:
                    const EdgeInsets
                        .symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration:
                    BoxDecoration(
                  color:
                      const Color(
                    0xFFFFEBEE,
                  ),
                  borderRadius:
                      BorderRadius
                          .circular(
                    20,
                  ),
                ),
                child: Text(
                  operation,
                  style:
                      const TextStyle(
                    color:
                        Color(
                      0xFFC62828,
                    ),
                    fontSize: 11,
                    fontWeight:
                        FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(
            height: 10,
          ),

          const Text(
            'Error',
            style: TextStyle(
              fontWeight:
                  FontWeight.w600,
            ),
          ),

          const SizedBox(
            height: 4,
          ),

          SelectableText(
            lastError,
            style:
                const TextStyle(
              color:
                  Color(
                0xFFC62828,
              ),
              height: 1.35,
            ),
          ),

          const SizedBox(
            height: 12,
          ),

          Text(
            'Sync ID: $syncId',
            style:
                const TextStyle(
              fontSize: 11,
              color:
                  Colors.grey,
            ),
          ),

          const SizedBox(
            height: 3,
          ),

          Text(
            'Last attempt: $updatedAt',
            style:
                const TextStyle(
              fontSize: 11,
              color:
                  Colors.grey,
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // HELPERS
  // =====================================================

  Widget _card({
    required Widget child,
  }) {
    return Container(
      width:
          double.infinity,
      padding:
          const EdgeInsets.all(
        20,
      ),
      decoration:
          BoxDecoration(
        color:
            Colors.white,
        borderRadius:
            BorderRadius.circular(
          16,
        ),
        border: Border.all(
          color:
              const Color(
            0xFFE5E7EB,
          ),
        ),
      ),
      child: child,
    );
  }

  Widget _circleIcon(
    IconData icon,
    Color iconColor,
    Color backgroundColor,
  ) {
    return CircleAvatar(
      radius: 21,
      backgroundColor:
          backgroundColor,
      child: Icon(
        icon,
        color:
            iconColor,
      ),
    );
  }

  Widget _detailRow(
    String label,
    String value,
  ) {
    return Row(
      children: [
        SizedBox(
          width: 130,
          child: Text(
            label,
            style:
                const TextStyle(
              color:
                  Colors.grey,
            ),
          ),
        ),

        Expanded(
          child: Text(
            value,
            style:
                const TextStyle(
              fontWeight:
                  FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  void _showMessage(
    String message,
  ) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(
      SnackBar(
        content:
            Text(message),
      ),
    );
  }
}