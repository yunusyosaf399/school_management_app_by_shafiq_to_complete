import 'package:flutter/material.dart';
import '../../widgets/adaptive_row.dart';

import '../../database/app_database.dart';
import '../../services/attendance_service.dart';

class AttendanceHistoryPage extends StatefulWidget {
  const AttendanceHistoryPage({
    super.key,
  });

  @override
  State<AttendanceHistoryPage> createState() =>
      _AttendanceHistoryPageState();
}

class _AttendanceHistoryPageState
    extends State<AttendanceHistoryPage> {
  final _workspace = AppDatabase.instance;
  final _attendanceService = AttendanceService.instance;
  List<Map<String, Object?>> classes = [];
  List<Map<String, Object?>> sections = [];
  List<Map<String, Object?>> history = [];
  List<Map<String, Object?>> filteredHistory = [];

  int? selectedClassId;
  int selectedSectionId = 0;

  DateTime fromDate = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    1,
  );

  DateTime toDate = DateTime.now();

  String selectedStatus = 'all';

  final TextEditingController searchController =
      TextEditingController();

  bool loading = true;
  bool loadingHistory = false;

  @override
  void initState() {
    super.initState();

    _loadInitialData();

    searchController.addListener(
      _applyFilters,
    );
  }

  @override
  void dispose() {
    searchController.dispose();

    super.dispose();
  }

  // =====================================================
  // INITIAL DATA
  // =====================================================

  Future<void> _loadInitialData() async {
    try {
      final loadedClasses =
          await _workspace
              .getClasses();

      if (!mounted) return;

      setState(() {
        classes = loadedClasses;

        loading = false;
      });

      await _loadHistory();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loading = false;
      });

      _showMessage(
        'Could not load attendance history: $e',
      );
    }
  }

  // =====================================================
  // LOAD SECTIONS
  // =====================================================

  Future<void> _loadSections() async {
    final classId =
        selectedClassId;

    if (classId == null) {
      if (!mounted) return;

      setState(() {
        sections = [];
        selectedSectionId = 0;
      });

      return;
    }

    try {
      final loadedSections =
          await _workspace
              .getSectionsForClass(
        classId,
      );

      if (!mounted) return;

      setState(() {
        sections = loadedSections;
        selectedSectionId = 0;
      });
    } catch (e) {
      _showMessage(
        'Could not load sections: $e',
      );
    }
  }

  // =====================================================
  // LOAD HISTORY
  // =====================================================

  Future<void> _loadHistory() async {
    if (mounted) {
      setState(() {
        loadingHistory = true;
      });
    }

    try {
      final rows =
          await _attendanceService
              .getAttendanceHistory(
        fromDate: fromDate,
        toDate: toDate,
        classId: selectedClassId,
        sectionId:
            selectedSectionId > 0
                ? selectedSectionId
                : null,
      );

      if (!mounted) return;

      setState(() {
        history = rows;

        loadingHistory = false;
      });

      _applyFilters();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loadingHistory = false;
      });

      _showMessage(
        'Could not load history: $e',
      );
    }
  }

  // =====================================================
  // FILTERS
  // =====================================================

  void _applyFilters() {
    final search =
        searchController.text
            .trim()
            .toLowerCase();

    final filtered =
        history.where(
      (row) {
        final status =
            row['status']
                    ?.toString()
                    .toLowerCase() ??
                '';

        if (selectedStatus != 'all' &&
            status != selectedStatus) {
          return false;
        }

        if (search.isEmpty) {
          return true;
        }

        final studentName =
            _studentName(
          row,
        ).toLowerCase();

        final admissionNo =
            row['admission_no']
                    ?.toString()
                    .toLowerCase() ??
                '';

        final rollNo =
            row['roll_no']
                    ?.toString()
                    .toLowerCase() ??
                '';

        final fatherName =
            row['father_name']
                    ?.toString()
                    .toLowerCase() ??
                '';

        return studentName.contains(
              search,
            ) ||
            admissionNo.contains(
              search,
            ) ||
            rollNo.contains(
              search,
            ) ||
            fatherName.contains(
              search,
            );
      },
    ).toList();

    if (!mounted) return;

    setState(() {
      filteredHistory = filtered;
    });
  }

  // =====================================================
  // CLASS
  // =====================================================

  Future<void> _onClassChanged(
    int? value,
  ) async {
    setState(() {
      selectedClassId = value;
      selectedSectionId = 0;
      sections = [];
    });

    await _loadSections();

    await _loadHistory();
  }

  // =====================================================
  // SECTION
  // =====================================================

  Future<void> _onSectionChanged(
    int? value,
  ) async {
    setState(() {
      selectedSectionId =
          value ?? 0;
    });

    await _loadHistory();
  }

  // =====================================================
  // STATUS
  // =====================================================

  void _onStatusChanged(
    String? value,
  ) {
    if (value == null) {
      return;
    }

    setState(() {
      selectedStatus = value;
    });

    _applyFilters();
  }

  // =====================================================
  // DATE PICKERS
  // =====================================================

  Future<void> _selectFromDate() async {
    final result =
        await showDatePicker(
      context: context,
      initialDate: fromDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

    if (result == null ||
        !mounted) {
      return;
    }

    if (result.isAfter(toDate)) {
      _showMessage(
        'From date cannot be after To date.',
      );

      return;
    }

    setState(() {
      fromDate = result;
    });

    await _loadHistory();
  }

  Future<void> _selectToDate() async {
    final result =
        await showDatePicker(
      context: context,
      initialDate: toDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

    if (result == null ||
        !mounted) {
      return;
    }

    if (result.isBefore(fromDate)) {
      _showMessage(
        'To date cannot be before From date.',
      );

      return;
    }

    setState(() {
      toDate = result;
    });

    await _loadHistory();
  }

  // =====================================================
  // RESET
  // =====================================================

  Future<void> _resetFilters() async {
    setState(() {
      selectedClassId = null;
      selectedSectionId = 0;
      sections = [];

      fromDate = DateTime(
        DateTime.now().year,
        DateTime.now().month,
        1,
      );

      toDate = DateTime.now();

      selectedStatus = 'all';

      searchController.clear();
    });

    await _loadHistory();
  }

  // =====================================================
  // SUMMARY COUNTS
  // =====================================================

  int _countStatus(
    String status,
  ) {
    return filteredHistory
        .where(
          (row) =>
              row['status']
                  ?.toString()
                  .toLowerCase() ==
              status,
        )
        .length;
  }

  int get totalRecords =>
      filteredHistory.length;

  double get attendancePercentage {
    final present =
        _countStatus(
      'present',
    );

    final late =
        _countStatus(
      'late',
    );

    final total =
        filteredHistory.length;

    if (total == 0) {
      return 0;
    }

    return ((present + late) /
            total) *
        100;
  }

  // =====================================================
  // UI
  // =====================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    if (MediaQuery.sizeOf(context).width < 900) {
      return ListView(padding: const EdgeInsets.all(12), children: [
        _buildHeader(), const SizedBox(height: 8),
        if (loading) const Center(child: CircularProgressIndicator())
        else ...[_buildFilters(), const SizedBox(height: 8), _buildSummary(), const SizedBox(height: 8), SizedBox(height: 520, child: _buildTable())],
      ]);
    }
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
                : _buildBody(),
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
      child: AdaptiveRow(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment
                      .start,
              children: [
                Text(
                  'Attendance History',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight:
                        FontWeight.bold,
                  ),
                ),

                SizedBox(
                  height: 4,
                ),

                Text(
                  'View and filter historical student attendance records.',
                  style: TextStyle(
                    color:
                        Colors.grey,
                  ),
                ),
              ],
            ),
          ),

          OutlinedButton.icon(
            onPressed:
                loadingHistory
                    ? null
                    : _loadHistory,
            icon:
                const Icon(
              Icons.refresh_rounded,
            ),
            label:
                const Text(
              'Refresh',
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // BODY
  // =====================================================

  Widget _buildBody() {
    return Padding(
      padding:
          const EdgeInsets.all(
        24,
      ),
      child: Column(
        children: [
          _buildFilters(),

          const SizedBox(
            height: 16,
          ),

          _buildSummary(),

          const SizedBox(
            height: 16,
          ),

          Expanded(
            child:
                _buildTable(),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // FILTER PANEL
  // =====================================================

  Widget _buildFilters() {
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
            Colors.white,
        borderRadius:
            BorderRadius.circular(
          14,
        ),
        border:
            Border.all(
          color:
              const Color(
            0xFFE5E7EB,
          ),
        ),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        crossAxisAlignment:
            WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 200,
            child:
                DropdownButtonFormField<int?>(
              initialValue:
                  selectedClassId,
              decoration:
                  const InputDecoration(
                labelText:
                    'Class',
                prefixIcon:
                    Icon(
                  Icons.class_outlined,
                ),
              ),
              items: [
                const DropdownMenuItem<
                    int?>(
                  value: null,
                  child:
                      Text(
                    'All Classes',
                  ),
                ),

                ...classes.map(
                  (item) {
                    return DropdownMenuItem<
                        int?>(
                      value:
                          _asInt(
                        item['id'],
                      ),
                      child:
                          Text(
                        item['class_name']
                                ?.toString() ??
                            '',
                      ),
                    );
                  },
                ),
              ],
              onChanged:
                  _onClassChanged,
            ),
          ),

          SizedBox(
            width: 190,
            child:
                DropdownButtonFormField<int>(
              initialValue:
                  selectedSectionId,
              decoration:
                  const InputDecoration(
                labelText:
                    'Section',
                prefixIcon:
                    Icon(
                  Icons
                      .account_tree_outlined,
                ),
              ),
              items: [
                const DropdownMenuItem<int>(
                  value: 0,
                  child:
                      Text(
                    'All Sections',
                  ),
                ),

                ...sections.map(
                  (item) {
                    return DropdownMenuItem<
                        int>(
                      value:
                          _asInt(
                        item['id'],
                      ),
                      child:
                          Text(
                        item['section_name']
                                ?.toString() ??
                            '',
                      ),
                    );
                  },
                ),
              ],
              onChanged:
                  selectedClassId == null
                      ? null
                      : _onSectionChanged,
            ),
          ),

          SizedBox(
            width: 170,
            child:
                DropdownButtonFormField<
                    String>(
              initialValue:
                  selectedStatus,
              decoration:
                  const InputDecoration(
                labelText:
                    'Status',
                prefixIcon:
                    Icon(
                  Icons
                      .fact_check_outlined,
                ),
              ),
              items:
                  const [
                DropdownMenuItem(
                  value:
                      'all',
                  child:
                      Text(
                    'All Status',
                  ),
                ),

                DropdownMenuItem(
                  value:
                      'present',
                  child:
                      Text(
                    'Present',
                  ),
                ),

                DropdownMenuItem(
                  value:
                      'absent',
                  child:
                      Text(
                    'Absent',
                  ),
                ),

                DropdownMenuItem(
                  value:
                      'late',
                  child:
                      Text(
                    'Late',
                  ),
                ),

                DropdownMenuItem(
                  value:
                      'leave',
                  child:
                      Text(
                    'Leave',
                  ),
                ),
              ],
              onChanged:
                  _onStatusChanged,
            ),
          ),

          SizedBox(
            width: 170,
            child:
                InkWell(
              onTap:
                  _selectFromDate,
              borderRadius:
                  BorderRadius.circular(
                8,
              ),
              child:
                  InputDecorator(
                decoration:
                    const InputDecoration(
                  labelText:
                      'From Date',
                  prefixIcon:
                      Icon(
                    Icons
                        .calendar_month_outlined,
                  ),
                ),
                child:
                    Text(
                  AttendanceService
                      .instance
                      .formatDate(
                    fromDate,
                  ),
                ),
              ),
            ),
          ),

          SizedBox(
            width: 170,
            child:
                InkWell(
              onTap:
                  _selectToDate,
              borderRadius:
                  BorderRadius.circular(
                8,
              ),
              child:
                  InputDecorator(
                decoration:
                    const InputDecoration(
                  labelText:
                      'To Date',
                  prefixIcon:
                      Icon(
                    Icons
                        .calendar_month_outlined,
                  ),
                ),
                child:
                    Text(
                  AttendanceService
                      .instance
                      .formatDate(
                    toDate,
                  ),
                ),
              ),
            ),
          ),

          SizedBox(
            width: 220,
            child:
                TextField(
              controller:
                  searchController,
              decoration:
                  const InputDecoration(
                labelText:
                    'Search Student',
                hintText:
                    'Name, roll or admission',
                prefixIcon:
                    Icon(
                  Icons.search_rounded,
                ),
              ),
            ),
          ),

          OutlinedButton.icon(
            onPressed:
                _resetFilters,
            icon:
                const Icon(
              Icons
                  .restart_alt_rounded,
            ),
            label:
                const Text(
              'Reset',
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // SUMMARY
  // =====================================================

  Widget _buildSummary() {
    return LayoutBuilder(
      builder: (
        context,
        constraints,
      ) {
        final width =
            constraints.maxWidth;

        final cardWidth =
            width > 1100
                ? (width - 60) / 6
                : width > 700
                    ? (width - 12) / 2
                    : width;

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _HistorySummaryCard(
              width:
                  cardWidth,
              title:
                  'Records',
              value:
                  '$totalRecords',
              icon:
                  Icons
                      .list_alt_outlined,
            ),

            _HistorySummaryCard(
              width:
                  cardWidth,
              title:
                  'Present',
              value:
                  '${_countStatus('present')}',
              icon:
                  Icons
                      .check_circle_outline,
            ),

            _HistorySummaryCard(
              width:
                  cardWidth,
              title:
                  'Absent',
              value:
                  '${_countStatus('absent')}',
              icon:
                  Icons
                      .cancel_outlined,
            ),

            _HistorySummaryCard(
              width:
                  cardWidth,
              title:
                  'Late',
              value:
                  '${_countStatus('late')}',
              icon:
                  Icons
                      .schedule_outlined,
            ),

            _HistorySummaryCard(
              width:
                  cardWidth,
              title:
                  'Leave',
              value:
                  '${_countStatus('leave')}',
              icon:
                  Icons
                      .event_busy_outlined,
            ),

            _HistorySummaryCard(
              width:
                  cardWidth,
              title:
                  'Attendance',
              value:
                  '${attendancePercentage.toStringAsFixed(1)}%',
              icon:
                  Icons
                      .percent_rounded,
            ),
          ],
        );
      },
    );
  }

  // =====================================================
  // TABLE
  // =====================================================

  Widget _buildTable() {
    if (loadingHistory) {
      return const Center(
        child:
            CircularProgressIndicator(),
      );
    }

    if (filteredHistory.isEmpty) {
      return Container(
        width:
            double.infinity,
        decoration:
            BoxDecoration(
          color:
              Colors.white,
          borderRadius:
              BorderRadius.circular(
            14,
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
            const Center(
          child:
              Column(
            mainAxisSize:
                MainAxisSize.min,
            children: [
              Icon(
                Icons
                    .history_toggle_off_outlined,
                size:
                    54,
                color:
                    Colors.grey,
              ),

              SizedBox(
                height:
                    12,
              ),

              Text(
                'No attendance records found.',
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

    return Container(
      width:
          double.infinity,
      decoration:
          BoxDecoration(
        color:
            Colors.white,
        borderRadius:
            BorderRadius.circular(
          14,
        ),
        border:
            Border.all(
          color:
              const Color(
            0xFFE5E7EB,
          ),
        ),
      ),
      child: Column(
        children: [
          _buildTableHeader(),

          Expanded(
            child:
                ListView.separated(
              itemCount:
                  filteredHistory.length,
              separatorBuilder:
                  (
                context,
                index,
              ) =>
                      const Divider(
                height:
                    1,
              ),
              itemBuilder:
                  (
                context,
                index,
              ) {
                return _buildHistoryRow(
                  filteredHistory[
                      index],
                  index,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTableHeader() {
    return Container(
      padding:
          const EdgeInsets.symmetric(
        horizontal:
            16,
        vertical:
            13,
      ),
      decoration:
          const BoxDecoration(
        border:
            Border(
          bottom:
              BorderSide(
            color:
                Color(
              0xFFE5E7EB,
            ),
          ),
        ),
      ),
      child:
          const Row(
        children: [
          SizedBox(
            width:
                45,
            child:
                Text(
              '#',
              style:
                  TextStyle(
                fontWeight:
                    FontWeight.bold,
              ),
            ),
          ),

          Expanded(
            flex:
                3,
            child:
                Text(
              'Student',
              style:
                  TextStyle(
                fontWeight:
                    FontWeight.bold,
              ),
            ),
          ),

          Expanded(
            flex:
                2,
            child:
                Text(
              'Class / Section',
              style:
                  TextStyle(
                fontWeight:
                    FontWeight.bold,
              ),
            ),
          ),

          Expanded(
            flex:
                2,
            child:
                Text(
              'Date',
              style:
                  TextStyle(
                fontWeight:
                    FontWeight.bold,
              ),
            ),
          ),

          Expanded(
            flex:
                2,
            child:
                Text(
              'Status',
              style:
                  TextStyle(
                fontWeight:
                    FontWeight.bold,
              ),
            ),
          ),

          Expanded(
            flex:
                3,
            child:
                Text(
              'Remarks',
              style:
                  TextStyle(
                fontWeight:
                    FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryRow(
    Map<String, Object?> row,
    int index,
  ) {
    final status =
        row['status']
                ?.toString()
                .toLowerCase() ??
            '';

    return Padding(
      padding:
          const EdgeInsets.symmetric(
        horizontal:
            16,
        vertical:
            11,
      ),
      child:
          Row(
        children: [
          SizedBox(
            width:
                45,
            child:
                Text(
              '${index + 1}',
            ),
          ),

          Expanded(
            flex:
                3,
            child:
                Column(
              crossAxisAlignment:
                  CrossAxisAlignment
                      .start,
              children: [
                Text(
                  _studentName(
                    row,
                  ),
                  style:
                      const TextStyle(
                    fontWeight:
                        FontWeight
                            .w600,
                  ),
                ),

                const SizedBox(
                  height:
                      2,
                ),

                Text(
                  _studentReference(
                    row,
                  ),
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

          Expanded(
            flex:
                2,
            child:
                Text(
              _classSection(
                row,
              ),
            ),
          ),

          Expanded(
            flex:
                2,
            child:
                Text(
              row['attendance_date']
                      ?.toString() ??
                  '-',
            ),
          ),

          Expanded(
            flex:
                2,
            child:
                Align(
              alignment:
                  Alignment.centerLeft,
              child:
                  _statusBadge(
                status,
              ),
            ),
          ),

          Expanded(
            flex:
                3,
            child:
                Text(
              row['remarks']
                      ?.toString()
                      .trim()
                      .isNotEmpty ==
                      true
                  ? row['remarks']
                      .toString()
                  : '-',
              maxLines:
                  2,
              overflow:
                  TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // STATUS BADGE
  // =====================================================

  Widget _statusBadge(
    String status,
  ) {
    String label;
    Color background;
    Color textColor;

    switch (status) {
      case 'present':
        label =
            'Present';

        background =
            const Color(
          0xFFE8F5E9,
        );

        textColor =
            const Color(
          0xFF2E7D32,
        );

        break;

      case 'absent':
        label =
            'Absent';

        background =
            const Color(
          0xFFFFEBEE,
        );

        textColor =
            const Color(
          0xFFC62828,
        );

        break;

      case 'late':
        label =
            'Late';

        background =
            const Color(
          0xFFFFF3E0,
        );

        textColor =
            const Color(
          0xFFEF6C00,
        );

        break;

      case 'leave':
        label =
            'Leave';

        background =
            const Color(
          0xFFE3F2FD,
        );

        textColor =
            const Color(
          0xFF1565C0,
        );

        break;

      default:
        label =
            status.isEmpty
                ? '-'
                : status;

        background =
            const Color(
          0xFFF3F4F6,
        );

        textColor =
            const Color(
          0xFF616161,
        );
    }

    return Container(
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
            background,
        borderRadius:
            BorderRadius.circular(
          20,
        ),
      ),
      child:
          Text(
        label,
        style:
            TextStyle(
          color:
              textColor,
          fontWeight:
              FontWeight.w600,
          fontSize:
              11,
        ),
      ),
    );
  }

  // =====================================================
  // HELPERS
  // =====================================================

  int? _asInt(
    Object? value,
  ) {
    if (value is int) {
      return value;
    }

    if (value is num) {
      return value.toInt();
    }

    return int.tryParse(
      value?.toString() ?? '',
    );
  }

  String _studentName(
    Map<String, Object?> row,
  ) {
    final full =
        row['student_name']
                ?.toString()
                .trim() ??
            '';

    if (full.isNotEmpty) {
      return full;
    }

    final first =
        row['student_first_name']
                ?.toString()
                .trim() ??
            '';

    final last =
        row['student_last_name']
                ?.toString()
                .trim() ??
            '';

    final value =
        [
      first,
      last,
    ].where(
      (item) => item.isNotEmpty,
    ).join(' ');

    return value.isEmpty
        ? 'Unknown Student'
        : value;
  }

  String _studentReference(
    Map<String, Object?> row,
  ) {
    final admission =
        row['admission_no']
                ?.toString()
                .trim() ??
            '';

    final roll =
        row['roll_no']
                ?.toString()
                .trim() ??
            '';

    if (admission.isNotEmpty &&
        roll.isNotEmpty) {
      return 'Admission: $admission · Roll: $roll';
    }

    if (admission.isNotEmpty) {
      return 'Admission: $admission';
    }

    if (roll.isNotEmpty) {
      return 'Roll: $roll';
    }

    return '';
  }

  String _classSection(
    Map<String, Object?> row,
  ) {
    final className =
        row['class_name']
                ?.toString()
                .trim() ??
            '';

    final section =
        row['section_name']
                ?.toString()
                .trim() ??
            '';

    if (section.isEmpty) {
      return className.isEmpty
          ? '-'
          : className;
    }

    return '$className - $section';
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
            Text(
          message,
        ),
      ),
    );
  }
}

// =====================================================
// SUMMARY CARD
// =====================================================

class _HistorySummaryCard
    extends StatelessWidget {
  final double width;
  final String title;
  final String value;
  final IconData icon;

  const _HistorySummaryCard({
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
      width:
          width,
      child:
          Container(
        padding:
            const EdgeInsets.all(
          15,
        ),
        decoration:
            BoxDecoration(
          color:
              Colors.white,
          borderRadius:
              BorderRadius.circular(
            14,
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
            Row(
          children: [
            CircleAvatar(
              backgroundColor:
                  const Color(
                0xFFEEF2FF,
              ),
              child:
                  Icon(
                icon,
                color:
                    const Color(
                  0xFF4F46E5,
                ),
              ),
            ),

            const SizedBox(
              width:
                  12,
            ),

            Expanded(
              child:
                  Column(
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
                          12,
                    ),
                  ),

                  const SizedBox(
                    height:
                        3,
                  ),

                  Text(
                    value,
                    style:
                        const TextStyle(
                      fontSize:
                          20,
                      fontWeight:
                          FontWeight
                              .bold,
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