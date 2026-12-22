import 'package:flutter/material.dart';
import '../../widgets/adaptive_row.dart';

import '../../database/app_database.dart';
import '../../services/attendance_pdf_service.dart';
import '../../services/attendance_service.dart';
import '../../services/auto_sync_service.dart';
import '../../services/monthly_attendance_pdf_service.dart';
import 'attendance_history_page.dart';

class AttendancePage extends StatefulWidget {
  const AttendancePage({
    super.key,
  });

  @override
  State<AttendancePage> createState() =>
      _AttendancePageState();
}

class _AttendancePageState extends State<AttendancePage> {
  final _workspace = AppDatabase.instance;
  final _attendanceService = AttendanceService.instance;
  List<Map<String, Object?>> classes = [];
  List<Map<String, Object?>> sections = [];
  List<Map<String, Object?>> students = [];

  int? selectedClassId;
  int selectedSectionId = 0;

  DateTime selectedDate = DateTime.now();

  final Map<int, String> statuses = {};
  final Map<int, TextEditingController> remarkControllers = {};

  bool loading = true;
  bool loadingStudents = false;
  bool saving = false;
  bool downloadingPdf = false;
  bool monthlyPdfBusy = false;

  @override
  void initState() {
    super.initState();
    _loadClasses();
  }

  @override
  void dispose() {
    _disposeRemarkControllers();
    super.dispose();
  }

  // =====================================================
  // LOAD CLASSES
  // =====================================================

  Future<void> _loadClasses() async {
    try {
      final result =
          await _workspace.getClasses();

      if (!mounted) return;

      setState(() {
        classes = result;

        if (classes.isNotEmpty) {
          selectedClassId =
              _asInt(
            classes.first['id'],
          );
        }

        loading = false;
      });

      if (selectedClassId != null) {
        await _loadSections();
        await _loadStudentsAndAttendance();
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loading = false;
      });

      _showMessage(
        'Could not load classes: $e',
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
      return;
    }

    try {
      final result =
          await _workspace
              .getSectionsForClass(
        classId,
      );

      if (!mounted) return;

      setState(() {
        sections = result;
        selectedSectionId = 0;
      });
    } catch (e) {
      _showMessage(
        'Could not load sections: $e',
      );
    }
  }

  // =====================================================
  // LOAD STUDENTS + ATTENDANCE
  // =====================================================

  Future<void> _loadStudentsAndAttendance() async {
    final classId =
        selectedClassId;

    if (classId == null) {
      return;
    }

    setState(() {
      loadingStudents = true;
    });

    try {
      final loadedStudents =
          await _attendanceService
              .getStudentsForAttendance(
        classId: classId,
        sectionId:
            selectedSectionId > 0
                ? selectedSectionId
                : null,
      );

      final existingAttendance =
          await _attendanceService
              .getAttendanceForDate(
        classId: classId,
        sectionId:
            selectedSectionId > 0
                ? selectedSectionId
                : null,
        date: selectedDate,
      );

      _disposeRemarkControllers();
      statuses.clear();

      for (final student in loadedStudents) {
        final studentId =
            _asInt(
          student['id'],
        );

        if (studentId == null) {
          continue;
        }

        final attendance =
            existingAttendance[
                studentId];

        statuses[studentId] =
            attendance?['status']
                    ?.toString()
                    .toLowerCase() ??
                'present';

        remarkControllers[
                studentId] =
            TextEditingController(
          text: attendance?['remarks']
                  ?.toString() ??
              '',
        );
      }

      if (!mounted) return;

      setState(() {
        students = loadedStudents;
        loadingStudents = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loadingStudents = false;
      });

      _showMessage(
        'Could not load attendance: $e',
      );
    }
  }

  // =====================================================
  // CLASS CHANGE
  // =====================================================

  Future<void> _onClassChanged(
    int? value,
  ) async {
    if (value == null) {
      return;
    }

    setState(() {
      selectedClassId = value;
      selectedSectionId = 0;
      sections = [];
      students = [];
    });

    await _loadSections();
    await _loadStudentsAndAttendance();
  }

  // =====================================================
  // SECTION CHANGE
  // =====================================================

  Future<void> _onSectionChanged(
    int? value,
  ) async {
    setState(() {
      selectedSectionId =
          value ?? 0;
    });

    await _loadStudentsAndAttendance();
  }

  // =====================================================
  // DATE
  // =====================================================

  Future<void> _selectDate() async {
    final result =
        await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

    if (result == null ||
        !mounted) {
      return;
    }

    setState(() {
      selectedDate = result;
    });

    await _loadStudentsAndAttendance();
  }

  // =====================================================
  // STATUS
  // =====================================================

  void _setStatus(
    int studentId,
    String status,
  ) {
    setState(() {
      statuses[studentId] =
          status;
    });
  }

  void _markAllPresent() {
    setState(() {
      for (final student in students) {
        final studentId =
            _asInt(
          student['id'],
        );

        if (studentId != null) {
          statuses[studentId] =
              'present';
        }
      }
    });
  }

  // =====================================================
  // SAVE ATTENDANCE
  // =====================================================

  Future<void> _saveAttendance() async {
    final classId =
        selectedClassId;

    if (classId == null) {
      _showMessage(
        'Please select a class.',
      );
      return;
    }

    if (students.isEmpty) {
      _showMessage(
        'No students are available.',
      );
      return;
    }

    setState(() {
      saving = true;
    });

    try {
      final remarks =
          <int, String>{};

      for (final entry
          in remarkControllers.entries) {
        remarks[entry.key] =
            entry.value.text.trim();
      }

      await _attendanceService
          .saveAttendance(
        classId: classId,
        sectionId:
            selectedSectionId > 0
                ? selectedSectionId
                : null,
        date: selectedDate,
        statuses: statuses,
        remarks: remarks,
      );

      await AutoSyncService.instance
          .refreshPendingCount();

      if (!mounted) return;

      setState(() {
        saving = false;
      });

      _showMessage(
        'Attendance saved successfully.',
      );

      await _loadStudentsAndAttendance();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        saving = false;
      });

      _showMessage(
        'Could not save attendance: $e',
      );
    }
  }

  // =====================================================
  // DOWNLOAD DAILY PDF
  // =====================================================

  Future<void> _downloadAttendancePdf() async {
    final classId =
        selectedClassId;

    if (classId == null) {
      _showMessage(
        'Please select a class first.',
      );
      return;
    }

    if (students.isEmpty) {
      _showMessage(
        'No students are available for this class or section.',
      );
      return;
    }

    setState(() {
      downloadingPdf = true;
    });

    try {
      final path =
          await AttendancePdfService.instance
              .saveDailyAttendancePdf(
        classId: classId,
        sectionId:
            selectedSectionId > 0
                ? selectedSectionId
                : null,
        date: selectedDate,
      );

      if (!mounted) return;

      setState(() {
        downloadingPdf = false;
      });

      _showMessage(
        'Attendance PDF saved successfully.\n$path',
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        downloadingPdf = false;
      });

      _showMessage(
        'Could not create attendance PDF: $e',
      );
    }
  }

  // =====================================================
  // PRINT DAILY PDF
  // =====================================================

  Future<void> _printAttendancePdf() async {
    final classId =
        selectedClassId;

    if (classId == null) {
      _showMessage(
        'Please select a class first.',
      );
      return;
    }

    try {
      await AttendancePdfService.instance
          .printDailyAttendancePdf(
        classId: classId,
        sectionId:
            selectedSectionId > 0
                ? selectedSectionId
                : null,
        date: selectedDate,
      );
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Could not print attendance PDF: $e',
      );
    }
  }

  // =====================================================
  // MONTHLY REGISTER
  // =====================================================

  Future<void> _openMonthlyRegister() async {
    final classId =
        selectedClassId;

    if (classId == null) {
      _showMessage(
        'Please select a class first.',
      );
      return;
    }

    final request =
        await showDialog<
            _MonthlyRegisterRequest>(
      context: context,
      barrierDismissible: false,
      builder: (
        context,
      ) {
        return _MonthlyRegisterDialog(
          className:
              _selectedClassName(),
          sections:
              sections,
          initialSectionId:
              selectedSectionId,
          initialMonth:
              selectedDate.month,
          initialYear:
              selectedDate.year,
        );
      },
    );

    if (request == null ||
        !mounted) {
      return;
    }

    setState(() {
      monthlyPdfBusy = true;
    });

    try {
      if (request.action ==
          _MonthlyRegisterAction
              .download) {
        final path =
            await MonthlyAttendancePdfService
                .instance
                .saveMonthlyAttendancePdf(
          classId: classId,
          sectionId:
              request.sectionId,
          year:
              request.year,
          month:
              request.month,
        );

        if (!mounted) return;

        _showMessage(
          'Monthly attendance register saved successfully.\n$path',
        );
      } else {
        await MonthlyAttendancePdfService
            .instance
            .printMonthlyAttendancePdf(
          classId: classId,
          sectionId:
              request.sectionId,
          year:
              request.year,
          month:
              request.month,
        );
      }
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Could not create monthly attendance register: $e',
      );
    } finally {
      if (mounted) {
        setState(() {
          monthlyPdfBusy = false;
        });
      }
    }
  }

  // =====================================================
  // HISTORY
  // =====================================================

  Future<void> _openAttendanceHistory() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (
          context,
        ) {
          return const Scaffold(
            body:
                AttendanceHistoryPage(),
          );
        },
      ),
    );
  }

  // =====================================================
  // SUMMARY
  // =====================================================

  int _countStatus(
    String status,
  ) {
    return statuses.values
        .where(
          (value) =>
              value == status,
        )
        .length;
  }

  // =====================================================
  // MAIN UI
  // =====================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    if (MediaQuery.sizeOf(context).width < 900) {
      return ListView(padding: const EdgeInsets.all(12), children: [
        _buildHeader(), const SizedBox(height: 12),
        if (loading) const Center(child: CircularProgressIndicator())
        else if (classes.isEmpty) _buildEmptyClasses()
        else ...[
          _buildFilters(), const SizedBox(height: 12), _buildSummary(),
          const SizedBox(height: 12),
          if (loadingStudents) const Center(child: CircularProgressIndicator())
          else if (students.isEmpty) const Text('No students found for this class or section.')
          else ...[
            for (var index = 0; index < students.length; index++)
              Card(child: _buildStudentRow(students[index], index)),
            FilledButton.icon(onPressed: saving ? null : _saveAttendance, icon: const Icon(Icons.save_outlined), label: const Text('Save Attendance')),
          ],
        ],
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
                : classes.isEmpty
                    ? _buildEmptyClasses()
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
      child: AdaptiveRow(breakpoint: 950,
        crossAxisAlignment:
            CrossAxisAlignment.center,
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  'Student Attendance',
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
                  'Mark daily attendance, print reports and generate monthly registers.',
                  style: TextStyle(
                    color: Colors.grey,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(
            width: 20,
          ),

          Flexible(
            flex: 2,
            child: Wrap(
              spacing: 9,
              runSpacing: 9,
              alignment:
                  WrapAlignment.end,
              crossAxisAlignment:
                  WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed:
                      downloadingPdf
                          ? null
                          : _downloadAttendancePdf,
                  icon:
                      downloadingPdf
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child:
                                  CircularProgressIndicator(
                                strokeWidth:
                                    2,
                              ),
                            )
                          : const Icon(
                              Icons
                                  .picture_as_pdf_outlined,
                            ),
                  label: Text(
                    downloadingPdf
                        ? 'Creating PDF...'
                        : 'Daily PDF',
                  ),
                ),

                OutlinedButton.icon(
                  onPressed:
                      _printAttendancePdf,
                  icon:
                      const Icon(
                    Icons.print_outlined,
                  ),
                  label:
                      const Text(
                    'Print',
                  ),
                ),

                FilledButton.tonalIcon(
                  onPressed:
                      monthlyPdfBusy
                          ? null
                          : _openMonthlyRegister,
                  icon:
                      monthlyPdfBusy
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child:
                                  CircularProgressIndicator(
                                strokeWidth:
                                    2,
                              ),
                            )
                          : const Icon(
                              Icons
                                  .calendar_view_month_outlined,
                            ),
                  label: Text(
                    monthlyPdfBusy
                        ? 'Creating...'
                        : 'Monthly Register',
                  ),
                ),

                OutlinedButton.icon(
                  onPressed:
                      _openAttendanceHistory,
                  icon:
                      const Icon(
                    Icons.history_rounded,
                  ),
                  label:
                      const Text(
                    'Attendance History',
                  ),
                ),

                ValueListenableBuilder<int>(
                  valueListenable:
                      AutoSyncService
                          .instance
                          .pendingCount,
                  builder: (
                    context,
                    pending,
                    child,
                  ) {
                    return Container(
                      padding:
                          const EdgeInsets
                              .symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration:
                          BoxDecoration(
                        color: pending == 0
                            ? const Color(
                                0xFFE8F5E9,
                              )
                            : const Color(
                                0xFFFFF3E0,
                              ),
                        borderRadius:
                            BorderRadius.circular(
                          20,
                        ),
                      ),
                      child: Row(
                        mainAxisSize:
                            MainAxisSize.min,
                        children: [
                          Icon(
                            pending == 0
                                ? Icons
                                    .cloud_done_outlined
                                : Icons
                                    .cloud_upload_outlined,
                            size: 16,
                            color: pending == 0
                                ? const Color(
                                    0xFF2E7D32,
                                  )
                                : const Color(
                                    0xFFEF6C00,
                                  ),
                          ),

                          const SizedBox(
                            width: 6,
                          ),

                          Text(
                            pending == 0
                                ? 'Synced'
                                : '$pending Pending',
                            style:
                                TextStyle(
                              fontWeight:
                                  FontWeight.w600,
                              fontSize:
                                  12,
                              color: pending == 0
                                  ? const Color(
                                      0xFF2E7D32,
                                    )
                                  : const Color(
                                      0xFFEF6C00,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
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
                _buildStudentsPanel(),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // FILTERS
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
        border: Border.all(
          color: const Color(
            0xFFE5E7EB,
          ),
        ),
      ),
      child: Wrap(
        spacing: 14,
        runSpacing: 14,
        crossAxisAlignment:
            WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 220,
            child:
                DropdownButtonFormField<int>(
              initialValue:
                  selectedClassId,
              decoration:
                  const InputDecoration(
                labelText: 'Class',
                prefixIcon: Icon(
                  Icons.class_outlined,
                ),
              ),
              items:
                  classes.map(
                (item) {
                  return DropdownMenuItem<
                      int>(
                    value:
                        _asInt(
                      item['id'],
                    ),
                    child: Text(
                      item['class_name']
                              ?.toString() ??
                          '',
                    ),
                  );
                },
              ).toList(),
              onChanged:
                  _onClassChanged,
            ),
          ),

          SizedBox(
            width: 220,
            child:
                DropdownButtonFormField<int>(
              initialValue:
                  selectedSectionId,
              decoration:
                  const InputDecoration(
                labelText: 'Section',
                prefixIcon: Icon(
                  Icons
                      .account_tree_outlined,
                ),
              ),
              items: [
                const DropdownMenuItem<
                    int>(
                  value: 0,
                  child: Text(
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
                      child: Text(
                        item['section_name']
                                ?.toString() ??
                            '',
                      ),
                    );
                  },
                ),
              ],
              onChanged:
                  _onSectionChanged,
            ),
          ),

          SizedBox(
            width: 220,
            child: InkWell(
              onTap:
                  _selectDate,
              borderRadius:
                  BorderRadius.circular(
                10,
              ),
              child: InputDecorator(
                decoration:
                    const InputDecoration(
                  labelText: 'Date',
                  prefixIcon: Icon(
                    Icons
                        .calendar_month_outlined,
                  ),
                ),
                child: Text(
                  AttendanceService
                      .instance
                      .formatDate(
                    selectedDate,
                  ),
                  style:
                      const TextStyle(
                    fontWeight:
                        FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),

          SizedBox(
            height: 52,
            child:
                OutlinedButton.icon(
              onPressed:
                  loadingStudents
                      ? null
                      : _markAllPresent,
              icon: const Icon(
                Icons.done_all_rounded,
              ),
              label: const Text(
                'Mark All Present',
              ),
            ),
          ),

          SizedBox(
            height: 52,
            child:
                OutlinedButton.icon(
              onPressed:
                  loadingStudents
                      ? null
                      : _loadStudentsAndAttendance,
              icon: const Icon(
                Icons.refresh_rounded,
              ),
              label: const Text(
                'Refresh',
              ),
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
            width > 1000
                ? (width - 48) / 5
                : width > 650
                    ? (width - 12) / 2
                    : width;

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _AttendanceSummaryCard(
              width: cardWidth,
              title: 'Students',
              value:
                  '${students.length}',
              icon:
                  Icons.people_outline,
            ),

            _AttendanceSummaryCard(
              width: cardWidth,
              title: 'Present',
              value:
                  '${_countStatus('present')}',
              icon: Icons
                  .check_circle_outline,
            ),

            _AttendanceSummaryCard(
              width: cardWidth,
              title: 'Absent',
              value:
                  '${_countStatus('absent')}',
              icon:
                  Icons.cancel_outlined,
            ),

            _AttendanceSummaryCard(
              width: cardWidth,
              title: 'Late',
              value:
                  '${_countStatus('late')}',
              icon:
                  Icons.schedule_outlined,
            ),

            _AttendanceSummaryCard(
              width: cardWidth,
              title: 'Leave',
              value:
                  '${_countStatus('leave')}',
              icon:
                  Icons.event_busy_outlined,
            ),
          ],
        );
      },
    );
  }

  // =====================================================
  // STUDENT PANEL
  // =====================================================

  Widget _buildStudentsPanel() {
    if (loadingStudents) {
      return const Center(
        child:
            CircularProgressIndicator(),
      );
    }

    if (students.isEmpty) {
      return Container(
        width:
            double.infinity,
        decoration:
            BoxDecoration(
          color: Colors.white,
          borderRadius:
              BorderRadius.circular(
            14,
          ),
          border: Border.all(
            color: const Color(
              0xFFE5E7EB,
            ),
          ),
        ),
        child: const Center(
          child: Column(
            mainAxisSize:
                MainAxisSize.min,
            children: [
              Icon(
                Icons
                    .person_search_outlined,
                size: 52,
                color: Colors.grey,
              ),
              SizedBox(
                height: 12,
              ),
              Text(
                'No students found for this class or section.',
                style: TextStyle(
                  color: Colors.grey,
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
        border: Border.all(
          color: const Color(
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
                  students.length,
              separatorBuilder: (
                context,
                index,
              ) =>
                  const Divider(
                height: 1,
              ),
              itemBuilder: (
                context,
                index,
              ) {
                return _buildStudentRow(
                  students[index],
                  index,
                );
              },
            ),
          ),

          Container(
            padding:
                const EdgeInsets.all(
              14,
            ),
            decoration:
                const BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: Color(
                    0xFFE5E7EB,
                  ),
                ),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${students.length} student(s)',
                    style:
                        const TextStyle(
                      color:
                          Colors.grey,
                    ),
                  ),
                ),

                SizedBox(
                  height: 46,
                  child:
                      FilledButton.icon(
                    onPressed:
                        saving
                            ? null
                            : _saveAttendance,
                    icon: saving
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
                                .save_outlined,
                          ),
                    label: Text(
                      saving
                          ? 'Saving...'
                          : 'Save Attendance',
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
  // TABLE HEADER
  // =====================================================

  Widget _buildTableHeader() {
    return Container(
      padding:
          const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 13,
      ),
      decoration:
          const BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: Color(
              0xFFE5E7EB,
            ),
          ),
        ),
      ),
      child: const Row(
        children: [
          SizedBox(
            width: 50,
            child: Text(
              '#',
              style: TextStyle(
                fontWeight:
                    FontWeight.bold,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              'Student',
              style: TextStyle(
                fontWeight:
                    FontWeight.bold,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              'Admission / Roll',
              style: TextStyle(
                fontWeight:
                    FontWeight.bold,
              ),
            ),
          ),
          Expanded(
            flex: 5,
            child: Text(
              'Attendance',
              style: TextStyle(
                fontWeight:
                    FontWeight.bold,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              'Remarks',
              style: TextStyle(
                fontWeight:
                    FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // STUDENT ROW
  // =====================================================

  Widget _buildStudentRow(
    Map<String, Object?> student,
    int index,
  ) {
    final studentId =
        _asInt(
      student['id'],
    );

    if (studentId == null) {
      return const SizedBox.shrink();
    }

    final status =
        statuses[studentId] ??
            'present';

    final studentName =
        _studentName(
      student,
    );

    final fatherName =
        _fatherName(
      student,
    );

    final admissionNo =
        student['admission_no']
                ?.toString()
                .trim() ??
            '';

    final rollNo =
        student['roll_no']
                ?.toString()
                .trim() ??
            '';

    return Padding(
      padding:
          const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 10,
      ),
      child: AdaptiveRow(breakpoint: 720,
        children: [
          SizedBox(
            width: 50,
            child: Text(
              '${index + 1}',
            ),
          ),

          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  studentName,
                  style:
                      const TextStyle(
                    fontWeight:
                        FontWeight.w600,
                  ),
                ),

                if (fatherName
                    .isNotEmpty) ...[
                  const SizedBox(
                    height: 2,
                  ),
                  Text(
                    fatherName,
                    style:
                        const TextStyle(
                      color:
                          Colors.grey,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),

          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  admissionNo.isEmpty
                      ? '-'
                      : admissionNo,
                ),
                Text(
                  rollNo.isEmpty
                      ? 'Roll: -'
                      : 'Roll: $rollNo',
                  style:
                      const TextStyle(
                    color: Colors.grey,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),

          Expanded(
            flex: 5,
            child: Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                _statusChip(
                  studentId,
                  'present',
                  'Present',
                  status,
                ),
                _statusChip(
                  studentId,
                  'absent',
                  'Absent',
                  status,
                ),
                _statusChip(
                  studentId,
                  'late',
                  'Late',
                  status,
                ),
                _statusChip(
                  studentId,
                  'leave',
                  'Leave',
                  status,
                ),
              ],
            ),
          ),

          Expanded(
            flex: 3,
            child: TextField(
              controller:
                  remarkControllers[
                      studentId],
              decoration:
                  const InputDecoration(
                hintText:
                    'Optional',
                isDense: true,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // STATUS CHIP
  // =====================================================

  Widget _statusChip(
    int studentId,
    String value,
    String label,
    String current,
  ) {
    return ChoiceChip(
      label:
          Text(label),
      selected:
          current == value,
      onSelected: (
        selected,
      ) {
        if (!selected) {
          return;
        }

        _setStatus(
          studentId,
          value,
        );
      },
    );
  }

  // =====================================================
  // EMPTY CLASSES
  // =====================================================

  Widget _buildEmptyClasses() {
    return const Center(
      child: Column(
        mainAxisSize:
            MainAxisSize.min,
        children: [
          Icon(
            Icons.class_outlined,
            size: 55,
            color: Colors.grey,
          ),
          SizedBox(
            height: 12,
          ),
          Text(
            'No classes found.',
            style: TextStyle(
              fontSize: 20,
              fontWeight:
                  FontWeight.bold,
            ),
          ),
          SizedBox(
            height: 5,
          ),
          Text(
            'Create a class before marking attendance.',
            style: TextStyle(
              color: Colors.grey,
            ),
          ),
        ],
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

  String _selectedClassName() {
    final classId =
        selectedClassId;

    if (classId == null) {
      return 'Class';
    }

    for (final item in classes) {
      if (_asInt(item['id']) ==
          classId) {
        final name =
            item['class_name']
                    ?.toString()
                    .trim() ??
                '';

        if (name.isNotEmpty) {
          return name;
        }
      }
    }

    return 'Class';
  }

  String _studentName(
    Map<String, Object?> student,
  ) {
    final fullName =
        student['student_name']
                ?.toString()
                .trim() ??
            '';

    if (fullName.isNotEmpty) {
      return fullName;
    }

    final firstName =
        student['student_first_name']
                ?.toString()
                .trim() ??
            '';

    final lastName =
        student['student_last_name']
                ?.toString()
                .trim() ??
            '';

    final name =
        [
      firstName,
      lastName,
    ].where(
      (value) =>
          value.isNotEmpty,
    ).join(' ');

    if (name.isEmpty) {
      return 'Unknown Student';
    }

    return name;
  }

  String _fatherName(
    Map<String, Object?> student,
  ) {
    final oldFatherName =
        student['father_name']
                ?.toString()
                .trim() ??
            '';

    if (oldFatherName.isNotEmpty) {
      return oldFatherName;
    }

    final firstName =
        student['father_first_name']
                ?.toString()
                .trim() ??
            '';

    final lastName =
        student['father_last_name']
                ?.toString()
                .trim() ??
            '';

    return [
      firstName,
      lastName,
    ].where(
      (value) =>
          value.isNotEmpty,
    ).join(' ');
  }

  void _disposeRemarkControllers() {
    for (final controller
        in remarkControllers.values) {
      controller.dispose();
    }

    remarkControllers.clear();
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

// =====================================================
// MONTHLY REGISTER DIALOG
// =====================================================

class _MonthlyRegisterDialog
    extends StatefulWidget {
  final String className;
  final List<Map<String, Object?>> sections;

  final int initialSectionId;
  final int initialMonth;
  final int initialYear;

  const _MonthlyRegisterDialog({
    required this.className,
    required this.sections,
    required this.initialSectionId,
    required this.initialMonth,
    required this.initialYear,
  });

  @override
  State<_MonthlyRegisterDialog>
      createState() =>
          _MonthlyRegisterDialogState();
}

class _MonthlyRegisterDialogState
    extends State<_MonthlyRegisterDialog> {
  late int selectedSectionId;
  late int selectedMonth;
  late int selectedYear;

  @override
  void initState() {
    super.initState();

    selectedSectionId =
        widget.initialSectionId;

    selectedMonth =
        widget.initialMonth;

    selectedYear =
        widget.initialYear;
  }

  @override
  Widget build(
    BuildContext context,
  ) {
    final currentYear =
        DateTime.now().year;

    final years =
        List<int>.generate(
      11,
      (index) =>
          currentYear - 5 + index,
    );

    return AlertDialog(
      title:
          const Row(
        children: [
          Icon(
            Icons
                .calendar_view_month_outlined,
          ),
          SizedBox(
            width: 10,
          ),
          Text(
            'Monthly Attendance Register',
          ),
        ],
      ),
      content:
          SizedBox(
        width: 560,
        child:
            Column(
          mainAxisSize:
              MainAxisSize.min,
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            Text(
              'Class: ${widget.className}',
              style:
                  const TextStyle(
                fontSize: 16,
                fontWeight:
                    FontWeight.w600,
              ),
            ),

            const SizedBox(
              height: 6,
            ),

            const Text(
              'Choose a section, month and year.',
              style:
                  TextStyle(
                color: Colors.grey,
              ),
            ),

            const SizedBox(
              height: 20,
            ),

            DropdownButtonFormField<int>(
              initialValue:
                  selectedSectionId,
              decoration:
                  const InputDecoration(
                labelText: 'Section',
                prefixIcon: Icon(
                  Icons
                      .account_tree_outlined,
                ),
              ),
              items: [
                const DropdownMenuItem<
                    int>(
                  value: 0,
                  child: Text(
                    'All Sections',
                  ),
                ),

                ...widget.sections.map(
                  (section) {
                    final id =
                        _toInt(
                      section['id'],
                    );

                    return DropdownMenuItem<
                        int>(
                      value: id,
                      child: Text(
                        'Section ${section['section_name']?.toString() ?? ''}',
                      ),
                    );
                  },
                ),
              ],
              onChanged: (
                value,
              ) {
                setState(() {
                  selectedSectionId =
                      value ?? 0;
                });
              },
            ),

            const SizedBox(
              height: 15,
            ),

            Row(
              children: [
                Expanded(
                  child:
                      DropdownButtonFormField<
                          int>(
                    initialValue:
                        selectedMonth,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Month',
                      prefixIcon:
                          Icon(
                        Icons
                            .calendar_month_outlined,
                      ),
                    ),
                    items:
                        List.generate(
                      12,
                      (index) {
                        final month =
                            index + 1;

                        return DropdownMenuItem<
                            int>(
                          value:
                              month,
                          child:
                              Text(
                            _monthName(
                              month,
                            ),
                          ),
                        );
                      },
                    ),
                    onChanged:
                        (
                      value,
                    ) {
                      if (value ==
                          null) {
                        return;
                      }

                      setState(() {
                        selectedMonth =
                            value;
                      });
                    },
                  ),
                ),

                const SizedBox(
                  width: 12,
                ),

                Expanded(
                  child:
                      DropdownButtonFormField<
                          int>(
                    initialValue:
                        years.contains(
                                selectedYear)
                            ? selectedYear
                            : currentYear,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Year',
                      prefixIcon:
                          Icon(
                        Icons.event_outlined,
                      ),
                    ),
                    items:
                        years.map(
                      (year) {
                        return DropdownMenuItem<
                            int>(
                          value:
                              year,
                          child:
                              Text(
                            '$year',
                          ),
                        );
                      },
                    ).toList(),
                    onChanged:
                        (
                      value,
                    ) {
                      if (value ==
                          null) {
                        return;
                      }

                      setState(() {
                        selectedYear =
                            value;
                      });
                    },
                  ),
                ),
              ],
            ),

            const SizedBox(
              height: 18,
            ),

            Container(
              width:
                  double.infinity,
              padding:
                  const EdgeInsets.all(
                14,
              ),
              decoration:
                  BoxDecoration(
                color:
                    const Color(
                  0xFFF5F7FB,
                ),
                borderRadius:
                    BorderRadius.circular(
                  10,
                ),
              ),
              child:
                  const Text(
                'The register contains one row for each student, day columns for the complete month, P = Present, A = Absent, L = Late, LV = Leave, totals and attendance percentage.',
                style:
                    TextStyle(
                  color: Colors.grey,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed:
              () {
            Navigator.pop(
              context,
            );
          },
          child:
              const Text(
            'Cancel',
          ),
        ),

        OutlinedButton.icon(
          onPressed:
              () {
            Navigator.pop(
              context,
              _MonthlyRegisterRequest(
                sectionId:
                    selectedSectionId > 0
                        ? selectedSectionId
                        : null,
                month:
                    selectedMonth,
                year:
                    selectedYear,
                action:
                    _MonthlyRegisterAction
                        .print,
              ),
            );
          },
          icon:
              const Icon(
            Icons.print_outlined,
          ),
          label:
              const Text(
            'Print',
          ),
        ),

        FilledButton.icon(
          onPressed:
              () {
            Navigator.pop(
              context,
              _MonthlyRegisterRequest(
                sectionId:
                    selectedSectionId > 0
                        ? selectedSectionId
                        : null,
                month:
                    selectedMonth,
                year:
                    selectedYear,
                action:
                    _MonthlyRegisterAction
                        .download,
              ),
            );
          },
          icon:
              const Icon(
            Icons.download_rounded,
          ),
          label:
              const Text(
            'Download PDF',
          ),
        ),
      ],
    );
  }

  int? _toInt(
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

  String _monthName(
    int month,
  ) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];

    return months[
        month - 1];
  }
}

// =====================================================
// MONTHLY REQUEST
// =====================================================

enum _MonthlyRegisterAction {
  download,
  print,
}

class _MonthlyRegisterRequest {
  final int? sectionId;
  final int month;
  final int year;
  final _MonthlyRegisterAction action;

  const _MonthlyRegisterRequest({
    required this.sectionId,
    required this.month,
    required this.year,
    required this.action,
  });
}

// =====================================================
// SUMMARY CARD
// =====================================================

class _AttendanceSummaryCard
    extends StatelessWidget {
  final double width;
  final String title;
  final String value;
  final IconData icon;

  const _AttendanceSummaryCard({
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
          15,
        ),
        decoration:
            BoxDecoration(
          color: Colors.white,
          borderRadius:
              BorderRadius.circular(
            14,
          ),
          border: Border.all(
            color: const Color(
              0xFFE5E7EB,
            ),
          ),
        ),
        child: Row(
          children: [
            CircleAvatar(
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
              width: 12,
            ),

            Expanded(
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style:
                        const TextStyle(
                      color:
                          Colors.grey,
                      fontSize: 12,
                    ),
                  ),

                  const SizedBox(
                    height: 3,
                  ),

                  Text(
                    value,
                    style:
                        const TextStyle(
                      fontSize: 20,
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