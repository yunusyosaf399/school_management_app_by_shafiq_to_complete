import 'package:flutter/material.dart';

import '../../database/app_database.dart';
import '../../services/auto_sync_service.dart';

import '../attendance/attendance_page.dart';
import '../classes/classes_page.dart';
import '../exams/exam_page.dart';
import '../fees/fees_page.dart';
import '../settings/cloud_connection_page.dart';
import '../students/students_page.dart';
import '../subjects/subjects_page.dart';
import '../teachers/teachers_page.dart';
import '../transport/transport_page.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
  });

  @override
  State<DashboardPage> createState() =>
      _DashboardPageState();
}

class _DashboardPageState
    extends State<DashboardPage> {
  int selectedIndex = 0;

  int totalStudents = 0;
  int totalTeachers = 0;
  int totalClasses = 0;
  int totalSubjects = 0;

  bool loadingStats = true;

  final List<_MenuItem> menuItems = const [
    _MenuItem(
      title: 'Dashboard',
      icon: Icons.dashboard_outlined,
    ),
    _MenuItem(
      title: 'Students',
      icon: Icons.school_outlined,
    ),
    _MenuItem(
      title: 'Teachers',
      icon: Icons.people_outline,
    ),
    _MenuItem(
      title: 'Classes',
      icon: Icons.class_outlined,
    ),
    _MenuItem(
      title: 'Subjects',
      icon: Icons.menu_book_outlined,
    ),
    _MenuItem(
      title: 'Attendance',
      icon: Icons.fact_check_outlined,
    ),
    _MenuItem(
      title: 'Fees',
      icon: Icons.payments_outlined,
    ),
    _MenuItem(
      title: 'Transport',
      icon: Icons.directions_bus_outlined,
    ),
    _MenuItem(
      title: 'Exams',
      icon: Icons.assignment_outlined,
    ),
    _MenuItem(
      title: 'Reports',
      icon: Icons.bar_chart_outlined,
    ),
    _MenuItem(
      title: 'Cloud Connection',
      icon: Icons.cloud_sync_outlined,
    ),
    _MenuItem(
      title: 'Settings',
      icon: Icons.settings_outlined,
    ),
  ];

  @override
  void initState() {
    super.initState();

    loadDashboardStats();

    AutoSyncService.instance
        .refreshPendingCount();
  }

  // =====================================================
  // DASHBOARD STATS
  // =====================================================

  Future<void> loadDashboardStats() async {
    if (mounted) {
      setState(() {
        loadingStats = true;
      });
    }

    try {
      final students =
          await AppDatabase.instance
              .getStudentCount();

      final teachers =
          await AppDatabase.instance
              .getTeacherCount();

      final classes =
          await AppDatabase.instance
              .getClassCount();

      final subjects =
          await AppDatabase.instance
              .getSubjectCount();

      await AutoSyncService.instance
          .refreshPendingCount();

      if (!mounted) return;

      setState(() {
        totalStudents = students;
        totalTeachers = teachers;
        totalClasses = classes;
        totalSubjects = subjects;

        loadingStats = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        loadingStats = false;
      });
    }
  }

  // =====================================================
  // MENU SELECTION
  // =====================================================

  void selectMenu(
    int index,
  ) {
    setState(() {
      selectedIndex = index;
    });

    AutoSyncService.instance
        .refreshPendingCount();

    if (index == 0) {
      loadDashboardStats();
    }
  }

  // =====================================================
  // SELECTED PAGE
  // =====================================================

  Widget buildSelectedPage() {
    switch (selectedIndex) {
      case 0:
        return buildDashboard();

      case 1:
        return const StudentsPage();

      case 2:
        return const TeachersPage();

      case 3:
        return const ClassesPage();

      case 4:
        return const SubjectsPage();

      case 5:
        return const AttendancePage();

      case 6:
        return const FeesPage();

      case 7:
        return const TransportPage();

      case 8:
        return const ExamPage();

      case 9:
        return const _ComingSoonPage(
          title: 'Reports',
          icon:
              Icons.bar_chart_outlined,
        );

      case 10:
        return const CloudConnectionPage();

      case 11:
        return const _ComingSoonPage(
          title: 'Settings',
          icon:
              Icons.settings_outlined,
        );

      default:
        return buildDashboard();
    }
  }

  // =====================================================
  // MAIN BUILD
  // =====================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    return Scaffold(
      backgroundColor:
          const Color(
        0xFFF5F7FB,
      ),
      appBar: MediaQuery.sizeOf(context).width < 700 ? AppBar(title: Text(menuItems[selectedIndex].title)) : null,
      drawer: MediaQuery.sizeOf(context).width < 700 ? Drawer(child: SafeArea(child: buildSidebar())) : null,
      body: Row(children: [
        if (MediaQuery.sizeOf(context).width >= 700) buildSidebar(),
        Expanded(child: buildSelectedPage()),
      ]),
    );
  }

  // =====================================================
  // SIDEBAR
  // =====================================================

  Widget buildSidebar() {
    return Container(
      width: 230,
      decoration:
          const BoxDecoration(
        color: Color(
          0xFF111827,
        ),
      ),
      child: Column(
        children: [
          // ===============================================
          // APP TITLE
          // ===============================================

          Container(
            height: 92,
            padding:
                const EdgeInsets.symmetric(
              horizontal: 20,
            ),
            alignment:
                Alignment.centerLeft,
            child: const Row(
              children: [
                CircleAvatar(
                  radius: 21,
                  backgroundColor:
                      Color(
                    0xFF4F46E5,
                  ),
                  child: Icon(
                    Icons.school_rounded,
                    color:
                        Colors.white,
                  ),
                ),

                SizedBox(
                  width: 12,
                ),

                Expanded(
                  child: Text(
                    'School Admin',
                    style:
                        TextStyle(
                      color:
                          Colors.white,
                      fontSize: 18,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const Divider(
            height: 1,
            color:
                Color(
              0xFF374151,
            ),
          ),

          // ===============================================
          // MENU ITEMS
          // ===============================================

          Expanded(
            child:
                ListView.builder(
              padding:
                  const EdgeInsets.symmetric(
                vertical: 14,
                horizontal: 10,
              ),
              itemCount:
                  menuItems.length,
              itemBuilder: (
                context,
                index,
              ) {
                final item =
                    menuItems[index];

                final selected =
                    selectedIndex ==
                        index;

                return Padding(
                  padding:
                      const EdgeInsets.only(
                    bottom: 4,
                  ),
                  child: Material(
                    color:
                        selected
                            ? const Color(
                                0xFF4F46E5,
                              )
                            : Colors
                                .transparent,
                    borderRadius:
                        BorderRadius.circular(
                      10,
                    ),
                    child: InkWell(
                      borderRadius:
                          BorderRadius.circular(
                        10,
                      ),
                      onTap: () {
                        selectMenu(index);
                        if (MediaQuery.sizeOf(context).width < 700) Navigator.of(context).pop();
                      },
                      child: Padding(
                        padding:
                            const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              item.icon,
                              size: 21,
                              color:
                                  selected
                                      ? Colors.white
                                      : const Color(
                                          0xFFD1D5DB,
                                        ),
                            ),

                            const SizedBox(
                              width: 12,
                            ),

                            Expanded(
                              child: Text(
                                item.title,
                                style:
                                    TextStyle(
                                  fontSize: 14,
                                  fontWeight:
                                      selected
                                          ? FontWeight
                                              .w600
                                          : FontWeight
                                              .w500,
                                  color:
                                      selected
                                          ? Colors.white
                                          : const Color(
                                              0xFFD1D5DB,
                                            ),
                                ),
                              ),
                            ),

                            if (item.title ==
                                'Cloud Connection')
                              ValueListenableBuilder<
                                  int>(
                                valueListenable:
                                    AutoSyncService
                                        .instance
                                        .pendingCount,
                                builder: (
                                  context,
                                  pending,
                                  child,
                                ) {
                                  if (pending ==
                                      0) {
                                    return const SizedBox
                                        .shrink();
                                  }

                                  return Container(
                                    padding:
                                        const EdgeInsets
                                            .symmetric(
                                      horizontal:
                                          7,
                                      vertical:
                                          3,
                                    ),
                                    decoration:
                                        BoxDecoration(
                                      color:
                                          Colors.orange,
                                      borderRadius:
                                          BorderRadius
                                              .circular(
                                        20,
                                      ),
                                    ),
                                    child: Text(
                                      pending >
                                              99
                                          ? '99+'
                                          : '$pending',
                                      style:
                                          const TextStyle(
                                        color:
                                            Colors.white,
                                        fontSize:
                                            10,
                                        fontWeight:
                                            FontWeight
                                                .bold,
                                      ),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          const Divider(
            height: 1,
            color:
                Color(
              0xFF374151,
            ),
          ),

          // ===============================================
          // LIVE CLOUD STATUS
          // ===============================================

          Padding(
            padding:
                const EdgeInsets.all(
              14,
            ),
            child:
                ValueListenableBuilder<
                    CloudSyncState>(
              valueListenable:
                  AutoSyncService
                      .instance
                      .status,
              builder: (
                context,
                status,
                child,
              ) {
                return ValueListenableBuilder<
                    int>(
                  valueListenable:
                      AutoSyncService
                          .instance
                          .pendingCount,
                  builder: (
                    context,
                    pending,
                    child,
                  ) {
                    final info =
                        _getSyncInfo(
                      status,
                      pending,
                    );

                    return Container(
                      width:
                          double.infinity,
                      padding:
                          const EdgeInsets.all(
                        11,
                      ),
                      decoration:
                          BoxDecoration(
                        color:
                            const Color(
                          0xFF1F2937,
                        ),
                        borderRadius:
                            BorderRadius.circular(
                          10,
                        ),
                      ),
                      child: Row(
                        children: [
                          if (status ==
                              CloudSyncState
                                  .syncing)
                            SizedBox(
                              width: 18,
                              height: 18,
                              child:
                                  CircularProgressIndicator(
                                strokeWidth:
                                    2,
                                color:
                                    info.color,
                              ),
                            )
                          else
                            Icon(
                              info.icon,
                              color:
                                  info.color,
                              size: 18,
                            ),

                          const SizedBox(
                            width: 8,
                          ),

                          Expanded(
                            child: Text(
                              info.text,
                              style:
                                  TextStyle(
                                color:
                                    info.color,
                                fontSize: 11,
                                fontWeight:
                                    FontWeight
                                        .w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // DASHBOARD HOME
  // =====================================================

  Widget buildDashboard() {
    return RefreshIndicator(
      onRefresh:
          loadDashboardStats,
      child:
          SingleChildScrollView(
        physics:
            const AlwaysScrollableScrollPhysics(),
        padding:
            const EdgeInsets.all(
          28,
        ),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            // =============================================
            // HEADER
            // =============================================

            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment
                            .start,
                    children: [
                      Text(
                        'Dashboard',
                        style:
                            TextStyle(
                          fontSize: 28,
                          fontWeight:
                              FontWeight.bold,
                        ),
                      ),

                      SizedBox(
                        height: 5,
                      ),

                      Text(
                        'School management overview',
                        style:
                            TextStyle(
                          color:
                              Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),

                ValueListenableBuilder<
                    CloudSyncState>(
                  valueListenable:
                      AutoSyncService
                          .instance
                          .status,
                  builder: (
                    context,
                    status,
                    child,
                  ) {
                    return ValueListenableBuilder<
                        int>(
                      valueListenable:
                          AutoSyncService
                              .instance
                              .pendingCount,
                      builder: (
                        context,
                        pending,
                        child,
                      ) {
                        return _CloudStatusBadge(
                          status:
                              status,
                          pendingCount:
                              pending,
                        );
                      },
                    );
                  },
                ),

                const SizedBox(
                  width: 12,
                ),

                OutlinedButton.icon(
                  onPressed:
                      loadDashboardStats,
                  icon:
                      const Icon(
                    Icons
                        .refresh_rounded,
                  ),
                  label:
                      const Text(
                    'Refresh',
                  ),
                ),
              ],
            ),

            const SizedBox(
              height: 28,
            ),

            // =============================================
            // STATS
            // =============================================

            if (loadingStats)
              const Center(
                child: Padding(
                  padding:
                      EdgeInsets.all(
                    40,
                  ),
                  child:
                      CircularProgressIndicator(),
                ),
              )
            else ...[
              LayoutBuilder(
                builder: (
                  context,
                  constraints,
                ) {
                  final width =
                      constraints
                          .maxWidth;

                  final cardWidth =
                      width >
                              1200
                          ? (width -
                                  54) /
                              4
                          : width >
                                  800
                              ? (width -
                                      18) /
                                  2
                              : width;

                  return Wrap(
                    spacing: 18,
                    runSpacing: 18,
                    children: [
                      _StatCard(
                        width:
                            cardWidth,
                        title:
                            'Total Students',
                        value:
                            '$totalStudents',
                        icon:
                            Icons
                                .school_outlined,
                      ),

                      _StatCard(
                        width:
                            cardWidth,
                        title:
                            'Total Teachers',
                        value:
                            '$totalTeachers',
                        icon:
                            Icons
                                .people_outline,
                      ),

                      _StatCard(
                        width:
                            cardWidth,
                        title:
                            'Total Classes',
                        value:
                            '$totalClasses',
                        icon:
                            Icons
                                .class_outlined,
                      ),

                      _StatCard(
                        width:
                            cardWidth,
                        title:
                            'Total Subjects',
                        value:
                            '$totalSubjects',
                        icon:
                            Icons
                                .menu_book_outlined,
                      ),
                    ],
                  );
                },
              ),

              const SizedBox(
                height: 22,
              ),

              _buildSynchronizationCard(),

              const SizedBox(
                height: 22,
              ),

              // ===========================================
              // SYSTEM STATUS
              // ===========================================

              Container(
                width:
                    double.infinity,
                padding:
                    const EdgeInsets.all(
                  24,
                ),
                decoration:
                    BoxDecoration(
                  color:
                      Colors.white,
                  borderRadius:
                      BorderRadius.circular(
                    16,
                  ),
                  border:
                      Border.all(
                    color:
                        const Color(
                      0xFFE5E7EB,
                    ),
                  ),
                ),
                child:
                    const Column(
                  crossAxisAlignment:
                      CrossAxisAlignment
                          .start,
                  children: [
                    Text(
                      'System Status',
                      style:
                          TextStyle(
                        fontSize: 18,
                        fontWeight:
                            FontWeight.bold,
                      ),
                    ),

                    SizedBox(
                      height: 18,
                    ),

                    _StatusRow(
                      icon:
                          Icons
                              .storage_outlined,
                      title:
                          'Local SQLite Database',
                      description:
                          'Primary database for offline school operations.',
                      status:
                          'Ready',
                    ),

                    SizedBox(
                      height: 14,
                    ),

                    _StatusRow(
                      icon:
                          Icons
                              .sync_outlined,
                      title:
                          'Automatic Synchronization',
                      description:
                          'Local changes are queued and synchronized automatically.',
                      status:
                          'Active',
                    ),

                    SizedBox(
                      height: 14,
                    ),

                    _StatusRow(
                      icon:
                          Icons
                              .security_outlined,
                      title:
                          'Supabase Security',
                      description:
                          'Cloud access is protected with authentication and RLS.',
                      status:
                          'Protected',
                    ),

                    SizedBox(
                      height: 14,
                    ),

                    _StatusRow(
                      icon:
                          Icons
                              .fact_check_outlined,
                      title:
                          'Student Attendance',
                      description:
                          'Attendance is stored offline and synchronized with Supabase.',
                      status:
                          'Ready',
                    ),

                    SizedBox(
                      height: 14,
                    ),

                    _StatusRow(
                      icon:
                          Icons
                              .payments_outlined,
                      title:
                          'Student Fees',
                      description:
                          'Fee structures, discounts, payments and receipts are available.',
                      status:
                          'Ready',
                    ),

                    SizedBox(
                      height: 14,
                    ),

                    _StatusRow(
                      icon:
                          Icons
                              .assignment_outlined,
                      title:
                          'Examinations',
                      description:
                          'Three-term examination setup is available.',
                      status:
                          'Ready',
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // =====================================================
  // SYNCHRONIZATION CARD
  // =====================================================

  Widget _buildSynchronizationCard() {
    return ValueListenableBuilder<
        CloudSyncState>(
      valueListenable:
          AutoSyncService
              .instance
              .status,
      builder: (
        context,
        status,
        child,
      ) {
        return ValueListenableBuilder<
            int>(
          valueListenable:
              AutoSyncService
                  .instance
                  .pendingCount,
          builder: (
            context,
            pending,
            child,
          ) {
            final info =
                _getSyncInfo(
              status,
              pending,
            );

            String description;

            switch (status) {
              case CloudSyncState.synced:
                description =
                    'Local SQLite and Supabase are synchronized.';
                break;

              case CloudSyncState.syncing:
                description =
                    'Uploading and downloading school data...';
                break;

              case CloudSyncState.pending:
                description =
                    '$pending local record(s) are waiting for synchronization.';
                break;

              case CloudSyncState.unavailable:
                description =
                    pending > 0
                        ? 'Cloud is unavailable. $pending change(s) are safely stored locally.'
                        : 'Cloud is currently unavailable. Offline mode remains active.';
                break;

              case CloudSyncState.signedOut:
                description =
                    pending > 0
                        ? 'Cloud account is signed out. $pending local change(s) are waiting.'
                        : 'Cloud account is signed out. Local SQLite remains available.';
                break;
            }

            return Container(
              width:
                  double.infinity,
              padding:
                  const EdgeInsets.all(
                22,
              ),
              decoration:
                  BoxDecoration(
                color:
                    Colors.white,
                borderRadius:
                    BorderRadius.circular(
                  16,
                ),
                border:
                    Border.all(
                  color:
                      const Color(
                    0xFFE5E7EB,
                  ),
                ),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 25,
                    backgroundColor:
                        info.backgroundColor,
                    child:
                        status ==
                                CloudSyncState
                                    .syncing
                            ? SizedBox(
                                width: 21,
                                height: 21,
                                child:
                                    CircularProgressIndicator(
                                  strokeWidth:
                                      2,
                                  color:
                                      info.color,
                                ),
                              )
                            : Icon(
                                info.icon,
                                color:
                                    info.color,
                              ),
                  ),

                  const SizedBox(
                    width: 16,
                  ),

                  Expanded(
                    child: Column(
                      crossAxisAlignment:
                          CrossAxisAlignment
                              .start,
                      children: [
                        Text(
                          info.text,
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
                          description,
                          style:
                              const TextStyle(
                            color:
                                Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),

                  FilledButton.icon(
                    onPressed: () {
                      selectMenu(
                        10,
                      );
                    },
                    icon:
                        const Icon(
                      Icons
                          .cloud_sync_outlined,
                    ),
                    label:
                        const Text(
                      'Cloud Connection',
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

// =====================================================
// CLOUD STATUS BADGE
// =====================================================

class _CloudStatusBadge
    extends StatelessWidget {
  final CloudSyncState status;
  final int pendingCount;

  const _CloudStatusBadge({
    required this.status,
    required this.pendingCount,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    final info =
        _getSyncInfo(
      status,
      pendingCount,
    );

    return Container(
      padding:
          const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 8,
      ),
      decoration:
          BoxDecoration(
        color:
            info.backgroundColor,
        borderRadius:
            BorderRadius.circular(
          30,
        ),
      ),
      child: Row(
        mainAxisSize:
            MainAxisSize.min,
        children: [
          if (status ==
              CloudSyncState.syncing)
            SizedBox(
              width: 15,
              height: 15,
              child:
                  CircularProgressIndicator(
                strokeWidth:
                    2,
                color:
                    info.color,
              ),
            )
          else
            Icon(
              info.icon,
              size: 17,
              color:
                  info.color,
            ),

          const SizedBox(
            width: 7,
          ),

          Text(
            info.text,
            style:
                TextStyle(
              color:
                  info.color,
              fontWeight:
                  FontWeight.w600,
              fontSize:
                  12,
            ),
          ),
        ],
      ),
    );
  }
}

// =====================================================
// SYNC INFO
// =====================================================

class _SyncInfo {
  final String text;
  final IconData icon;
  final Color color;
  final Color backgroundColor;

  const _SyncInfo({
    required this.text,
    required this.icon,
    required this.color,
    required this.backgroundColor,
  });
}

_SyncInfo _getSyncInfo(
  CloudSyncState status,
  int pending,
) {
  switch (status) {
    case CloudSyncState.syncing:
      return const _SyncInfo(
        text:
            'Syncing...',
        icon:
            Icons.sync_rounded,
        color:
            Color(
          0xFF1565C0,
        ),
        backgroundColor:
            Color(
          0xFFE3F2FD,
        ),
      );

    case CloudSyncState.synced:
      return const _SyncInfo(
        text:
            'Synced',
        icon:
            Icons
                .cloud_done_outlined,
        color:
            Color(
          0xFF2E7D32,
        ),
        backgroundColor:
            Color(
          0xFFE8F5E9,
        ),
      );

    case CloudSyncState.pending:
      return _SyncInfo(
        text:
            '$pending Pending',
        icon:
            Icons
                .cloud_upload_outlined,
        color:
            const Color(
          0xFFEF6C00,
        ),
        backgroundColor:
            const Color(
          0xFFFFF3E0,
        ),
      );

    case CloudSyncState.unavailable:
      return _SyncInfo(
        text:
            pending > 0
                ? 'Offline · $pending Pending'
                : 'Cloud Unavailable',
        icon:
            Icons
                .cloud_off_outlined,
        color:
            const Color(
          0xFFC62828,
        ),
        backgroundColor:
            const Color(
          0xFFFFEBEE,
        ),
      );

    case CloudSyncState.signedOut:
      return _SyncInfo(
        text:
            pending > 0
                ? 'Signed Out · $pending Pending'
                : 'Cloud Signed Out',
        icon:
            Icons
                .cloud_off_outlined,
        color:
            const Color(
          0xFF616161,
        ),
        backgroundColor:
            const Color(
          0xFFF3F4F6,
        ),
      );
  }
}

// =====================================================
// MENU ITEM
// =====================================================

class _MenuItem {
  final String title;
  final IconData icon;

  const _MenuItem({
    required this.title,
    required this.icon,
  });
}

// =====================================================
// STAT CARD
// =====================================================

class _StatCard
    extends StatelessWidget {
  final double width;
  final String title;
  final String value;
  final IconData icon;

  const _StatCard({
    required this.width,
    required this.title,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return SizedBox(
      width: width,
      child: Container(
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
          border:
              Border.all(
            color:
                const Color(
              0xFFE5E7EB,
            ),
          ),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor:
                  const Color(
                0xFFEEF2FF,
              ),
              child: Icon(
                icon,
                color:
                    const Color(
                  0xFF4F46E5,
                ),
              ),
            ),

            const SizedBox(
              width: 15,
            ),

            Expanded(
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment
                        .start,
                children: [
                  Text(
                    title,
                    style:
                        const TextStyle(
                      color:
                          Colors.grey,
                      fontSize:
                          13,
                    ),
                  ),

                  const SizedBox(
                    height: 4,
                  ),

                  Text(
                    value,
                    style:
                        const TextStyle(
                      fontSize: 24,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =====================================================
// STATUS ROW
// =====================================================

class _StatusRow
    extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final String status;

  const _StatusRow({
    required this.icon,
    required this.title,
    required this.description,
    required this.status,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return Row(
      children: [
        Icon(
          icon,
          color:
              const Color(
            0xFF4F46E5,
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
                title,
                style:
                    const TextStyle(
                  fontWeight:
                      FontWeight.w600,
                ),
              ),

              const SizedBox(
                height: 2,
              ),

              Text(
                description,
                style:
                    const TextStyle(
                  color:
                      Colors.grey,
                  fontSize:
                      12,
                ),
              ),
            ],
          ),
        ),

        Container(
          padding:
              const EdgeInsets.symmetric(
            horizontal:
                10,
            vertical:
                5,
          ),
          decoration:
              BoxDecoration(
            color:
                const Color(
              0xFFE8F5E9,
            ),
            borderRadius:
                BorderRadius.circular(
              20,
            ),
          ),
          child: Text(
            status,
            style:
                const TextStyle(
              color:
                  Color(
                0xFF2E7D32,
              ),
              fontSize:
                  11,
              fontWeight:
                  FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}

// =====================================================
// COMING SOON PAGE
// =====================================================

class _ComingSoonPage
    extends StatelessWidget {
  final String title;
  final IconData icon;

  const _ComingSoonPage({
    required this.title,
    required this.icon,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return Container(
      color:
          const Color(
        0xFFF5F7FB,
      ),
      child: Center(
        child: Column(
          mainAxisSize:
              MainAxisSize.min,
          children: [
            Icon(
              icon,
              size:
                  58,
              color:
                  const Color(
                0xFF9CA3AF,
              ),
            ),

            const SizedBox(
              height: 14,
            ),

            Text(
              title,
              style:
                  const TextStyle(
                fontSize:
                    25,
                fontWeight:
                    FontWeight.bold,
              ),
            ),

            const SizedBox(
              height: 6,
            ),

            const Text(
              'This module will be added in the next development steps.',
              style:
                  TextStyle(
                color:
                    Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}