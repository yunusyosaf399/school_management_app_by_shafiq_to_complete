import 'package:flutter/material.dart';
import '../../widgets/adaptive_row.dart';

import '../../services/exam_schedule_pdf_service.dart';
import '../../services/exam_schedule_service.dart';
import '../../services/exam_service.dart';

class ExamSchedulePage extends StatefulWidget {
  final int? academicYearId;

  const ExamSchedulePage({
    super.key,
    this.academicYearId,
  });

  @override
  State<ExamSchedulePage> createState() =>
      _ExamSchedulePageState();
}

class _ExamSchedulePageState
    extends State<ExamSchedulePage> {
  final _examService = ExamService.instance;
  final _examScheduleService = ExamScheduleService.instance;
  bool loading = true;
  bool saving = false;
  bool exporting = false;

  int? selectedAcademicYearId;
  int? selectedTermId;
  int? selectedClassFilterId;

  String academicYearText = '';

  List<Map<String, Object?>> terms = [];
  List<Map<String, Object?>> classes = [];

  List<_ScheduleDraft> drafts = [];

  @override
  void initState() {
    super.initState();

    _initialize();
  }

  @override
  void didUpdateWidget(
    covariant ExamSchedulePage oldWidget,
  ) {
    super.didUpdateWidget(
      oldWidget,
    );

    if (oldWidget.academicYearId !=
        widget.academicYearId) {
      _initialize();
    }
  }

  // =====================================================
  // INITIALIZE
  // =====================================================

  Future<void> _initialize() async {
    if (mounted) {
      setState(() {
        loading = true;
      });
    }

    try {
      await _examService.initialize();

      await _examScheduleService
          .initialize();

      int? academicYearId =
          widget.academicYearId;

      if (academicYearId == null) {
        final activeYear =
            await _examService
                .getActiveAcademicYear();

        academicYearId =
            _toInt(
          activeYear?['id'],
        );
      }

      selectedAcademicYearId =
          academicYearId;

      await _loadAcademicYearText();

      final loadedClasses =
          await _examScheduleService
              .getClasses();

      List<Map<String, Object?>> loadedTerms =
          [];

      if (academicYearId != null) {
        loadedTerms =
            await _examService
                .getTerms(
          academicYearId:
              academicYearId,
        );
      }

      if (!mounted) return;

      classes = loadedClasses;
      terms = loadedTerms;

      if (selectedTermId == null &&
          terms.isNotEmpty) {
        selectedTermId =
            _toInt(
          terms.first['id'],
        );
      }

      if (selectedTermId != null &&
          !terms.any(
            (term) =>
                _toInt(
                  term['id'],
                ) ==
                selectedTermId,
          )) {
        selectedTermId =
            terms.isEmpty
                ? null
                : _toInt(
                    terms.first['id'],
                  );
      }

      await _loadWholeSchoolSchedule();

      if (!mounted) return;

      setState(() {
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loading = false;
      });

      _showMessage(
        'Could not load exam schedule: $e',
      );
    }
  }

  // =====================================================
  // ACADEMIC YEAR TEXT
  // =====================================================

  Future<void> _loadAcademicYearText() async {
    final yearId =
        selectedAcademicYearId;

    if (yearId == null) {
      academicYearText = '';
      return;
    }

    final years =
        await _examService
            .getAcademicYears();

    for (final year in years) {
      if (_toInt(
            year['id'],
          ) ==
          yearId) {
        academicYearText =
            year['academic_year']
                    ?.toString() ??
                '';

        return;
      }
    }

    academicYearText = '';
  }

  // =====================================================
  // LOAD WHOLE SCHOOL SCHEDULE
  // =====================================================

  Future<void> _loadWholeSchoolSchedule() async {
    final termId =
        selectedTermId;

    if (termId == null) {
      drafts = [];

      if (mounted) {
        setState(() {});
      }

      return;
    }

    final existingSchedules =
        await _examScheduleService
            .getSchedules(
      termId:
          termId,
    );

    final loadedDrafts =
        <_ScheduleDraft>[];

    for (final schoolClass in classes) {
      final classId =
          _toInt(
        schoolClass['id'],
      );

      if (classId == null) {
        continue;
      }

      final className =
          schoolClass['class_name']
                  ?.toString() ??
              '';

      final subjects =
          await _examScheduleService
              .getSubjectsForClass(
        classId,
      );

      for (final subject in subjects) {
        final subjectId =
            _toInt(
          subject['id'],
        );

        if (subjectId == null) {
          continue;
        }

        final existing =
            _findExistingSchedule(
          schedules:
              existingSchedules,
          classId:
              classId,
          subjectId:
              subjectId,
        );

        loadedDrafts.add(
          _ScheduleDraft(
            scheduleId:
                _toInt(
              existing?['id'],
            ),
            classId:
                classId,
            className:
                className,
            subjectId:
                subjectId,
            subjectName:
                subject['subject_name']
                        ?.toString() ??
                    '',
            subjectCode:
                subject['subject_code']
                        ?.toString() ??
                    '',
            examDate:
                _parseDate(
              existing?['exam_date'],
            ),
            startTime:
                _parseTime(
              existing?['start_time'],
            ),
            endTime:
                _parseTime(
              existing?['end_time'],
            ),
            totalMarks:
                _toDouble(
                  existing?[
                      'total_marks'],
                  fallback:
                      100,
                ),
            passMarks:
                _toDouble(
                  existing?[
                      'pass_marks'],
                  fallback:
                      40,
                ),
            room:
                existing?['room']
                        ?.toString() ??
                    '',
            instructions:
                existing?[
                            'instructions']
                        ?.toString() ??
                    '',
          ),
        );
      }
    }

    drafts = loadedDrafts;

    if (mounted) {
      setState(() {});
    }
  }

  // =====================================================
  // FIND EXISTING SCHEDULE
  // =====================================================

  Map<String, Object?>?
      _findExistingSchedule({
    required List<Map<String, Object?>>
        schedules,
    required int classId,
    required int subjectId,
  }) {
    for (final schedule in schedules) {
      if (_toInt(
                schedule['class_id'],
              ) ==
              classId &&
          _toInt(
                schedule['subject_id'],
              ) ==
              subjectId &&
          schedule['section_id'] == null) {
        return schedule;
      }
    }

    return null;
  }

  // =====================================================
  // TERM CHANGE
  // =====================================================

  Future<void> _onTermChanged(
    int? value,
  ) async {
    if (value == null) {
      return;
    }

    setState(() {
      selectedTermId =
          value;

      selectedClassFilterId =
          null;

      loading =
          true;
    });

    try {
      await _loadWholeSchoolSchedule();

      if (!mounted) return;

      setState(() {
        loading =
            false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loading =
            false;
      });

      _showMessage(
        'Could not load term schedule: $e',
      );
    }
  }

  // =====================================================
  // SAVE WHOLE SCHOOL SCHEDULE
  // =====================================================

  Future<void> _saveWholeSchedule() async {
    final termId =
        selectedTermId;

    if (termId == null) {
      _showMessage(
        'Select an exam term first.',
      );

      return;
    }

    if (drafts.isEmpty) {
      _showMessage(
        'No class subjects are available.',
      );

      return;
    }

    if (mounted) {
      setState(() {
        saving =
            true;
      });
    }

    try {
      for (final draft in drafts) {
        if (draft.passMarks >
            draft.totalMarks) {
          throw Exception(
            '${draft.className} - '
            '${draft.subjectName}: '
            'Pass marks cannot exceed total marks.',
          );
        }

        final savedId =
            await _examScheduleService
                .saveSchedule(
          scheduleId:
              draft.scheduleId,
          termId:
              termId,
          classId:
              draft.classId,

          // NULL means this schedule applies
          // to the whole class / all sections.
          sectionId:
              null,

          subjectId:
              draft.subjectId,
          examDate:
              draft.examDate,
          startTime:
              _timeText(
            draft.startTime,
          ),
          endTime:
              _timeText(
            draft.endTime,
          ),
          totalMarks:
              draft.totalMarks,
          passMarks:
              draft.passMarks,
          room:
              draft.room,
          instructions:
              draft.instructions,
        );

        draft.scheduleId =
            savedId;
      }

      if (!mounted) return;

      setState(() {
        saving =
            false;
      });

      _showMessage(
        'Whole school exam schedule saved successfully.',
      );

      await _loadWholeSchoolSchedule();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        saving =
            false;
      });

      _showMessage(
        e.toString().replaceFirst(
              'Exception: ',
              '',
            ),
      );
    }
  }

  // =====================================================
  // DOWNLOAD WHOLE SCHOOL PDF
  // =====================================================

  Future<void> _downloadWholeSchoolPdf() async {
    final termId =
        selectedTermId;

    if (termId == null) {
      _showMessage(
        'Select a term first.',
      );

      return;
    }

    final termName =
        _selectedTermName();

    if (mounted) {
      setState(() {
        exporting =
            true;
      });
    }

    try {
      await _saveWholeSchedule();

      final path =
          await ExamSchedulePdfService.instance
              .saveWholeSchoolSchedulePdf(
        termId:
            termId,
        academicYear:
            academicYearText,
        termName:
            termName,
      );

      if (!mounted) return;

      setState(() {
        exporting =
            false;
      });

      _showMessage(
        'Whole school exam schedule PDF saved.\n$path',
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        exporting =
            false;
      });

      _showMessage(
        'Could not create PDF: $e',
      );
    }
  }

  // =====================================================
  // PRINT WHOLE SCHOOL
  // =====================================================

  Future<void> _printWholeSchoolPdf() async {
    final termId =
        selectedTermId;

    if (termId == null) {
      _showMessage(
        'Select a term first.',
      );

      return;
    }

    try {
      await _saveWholeSchedule();

      await ExamSchedulePdfService.instance
          .printWholeSchoolSchedulePdf(
        termId:
            termId,
        academicYear:
            academicYearText,
        termName:
            _selectedTermName(),
      );
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Could not print schedule: $e',
      );
    }
  }

  // =====================================================
  // DOWNLOAD SELECTED CLASS
  // =====================================================

  Future<void> _downloadSelectedClass() async {
    final termId =
        selectedTermId;

    final classId =
        selectedClassFilterId;

    if (termId == null) {
      _showMessage(
        'Select a term first.',
      );

      return;
    }

    if (classId == null) {
      _showMessage(
        'Select one class first.',
      );

      return;
    }

    final className =
        _className(
      classId,
    );

    try {
      await _saveWholeSchedule();

      final path =
          await ExamSchedulePdfService.instance
              .saveClassSchedulePdf(
        termId:
            termId,
        classId:
            classId,
        academicYear:
            academicYearText,
        termName:
            _selectedTermName(),
        className:
            className,
      );

      if (!mounted) return;

      _showMessage(
        '$className schedule PDF saved.\n$path',
      );
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Could not create class PDF: $e',
      );
    }
  }

  // =====================================================
  // PRINT SELECTED CLASS
  // =====================================================

  Future<void> _printSelectedClass() async {
    final termId =
        selectedTermId;

    final classId =
        selectedClassFilterId;

    if (termId == null ||
        classId == null) {
      _showMessage(
        'Select one class first.',
      );

      return;
    }

    try {
      await _saveWholeSchedule();

      await ExamSchedulePdfService.instance
          .printClassSchedulePdf(
        termId:
            termId,
        classId:
            classId,
        academicYear:
            academicYearText,
        termName:
            _selectedTermName(),
        className:
            _className(
          classId,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Could not print class schedule: $e',
      );
    }
  }

  // =====================================================
  // EDIT SUBJECT ROW
  // =====================================================

  Future<void> _editDraft(
    _ScheduleDraft draft,
  ) async {
    final result =
        await showDialog<_ScheduleEditResult>(
      context:
          context,
      barrierDismissible:
          false,
      builder:
          (context) {
        return _ScheduleEditDialog(
          draft:
              draft,
        );
      },
    );

    if (result == null) {
      return;
    }

    setState(() {
      draft.examDate =
          result.examDate;

      draft.startTime =
          result.startTime;

      draft.endTime =
          result.endTime;

      draft.totalMarks =
          result.totalMarks;

      draft.passMarks =
          result.passMarks;

      draft.room =
          result.room;

      draft.instructions =
          result.instructions;
    });
  }

  // =====================================================
  // APPLY SAME DATE TO CLASS
  // =====================================================

  Future<void> _applyDefaultsToClass(
    int classId,
  ) async {
    final classDrafts =
        drafts
            .where(
              (item) =>
                  item.classId ==
                  classId,
            )
            .toList();

    if (classDrafts.isEmpty) {
      return;
    }

    final result =
        await showDialog<_ClassDefaultsResult>(
      context:
          context,
      builder:
          (context) {
        return const _ClassDefaultsDialog();
      },
    );

    if (result == null) {
      return;
    }

    setState(() {
      for (final draft in classDrafts) {
        if (result.startTime != null) {
          draft.startTime =
              result.startTime;
        }

        if (result.endTime != null) {
          draft.endTime =
              result.endTime;
        }

        if (result.totalMarks != null) {
          draft.totalMarks =
              result.totalMarks!;
        }

        if (result.passMarks != null) {
          draft.passMarks =
              result.passMarks!;
        }

        if (result.room.isNotEmpty) {
          draft.room =
              result.room;
        }
      }
    });
  }

  // =====================================================
  // BUILD
  // =====================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    if (loading) {
      return const Center(
        child:
            CircularProgressIndicator(),
      );
    }

    if (MediaQuery.sizeOf(context).width < 900) return _buildContent();
    return Container(
      color:
          const Color(
        0xFFF5F7FB,
      ),
      child:
          Column(
        children: [
          _buildHeader(),

          Expanded(
            child:
                _buildContent(),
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
      padding:
          const EdgeInsets.fromLTRB(
        22,
        18,
        22,
        18,
      ),
      decoration:
          const BoxDecoration(
        color:
            Colors.white,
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
          AdaptiveRow(breakpoint: 950,
        children: [
          const Expanded(
            child:
                Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  'Whole School Exam Schedule',
                  style:
                      TextStyle(
                    fontSize:
                        21,
                    fontWeight:
                        FontWeight.bold,
                  ),
                ),

                SizedBox(
                  height:
                      3,
                ),

                Text(
                  'Create and manage one examination timetable for all school classes.',
                  style:
                      TextStyle(
                    color:
                        Colors.grey,
                  ),
                ),
              ],
            ),
          ),

          OutlinedButton.icon(
            onPressed:
                saving
                    ? null
                    : _printWholeSchoolPdf,
            icon:
                const Icon(
              Icons
                  .print_outlined,
            ),
            label:
                const Text(
              'Print',
            ),
          ),

          const SizedBox(
            width:
                10,
          ),

          OutlinedButton.icon(
            onPressed:
                exporting
                    ? null
                    : _downloadWholeSchoolPdf,
            icon:
                const Icon(
              Icons
                  .download_outlined,
            ),
            label:
                Text(
              exporting
                  ? 'Creating PDF...'
                  : 'Download PDF',
            ),
          ),

          const SizedBox(
            width:
                10,
          ),

          FilledButton.icon(
            onPressed:
                saving
                    ? null
                    : _saveWholeSchedule,
            icon:
                saving
                    ? const SizedBox(
                        width:
                            16,
                        height:
                            16,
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
            label:
                Text(
              saving
                  ? 'Saving...'
                  : 'Save Whole Schedule',
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // CONTENT
  // =====================================================

  Widget _buildContent() {
    return SingleChildScrollView(
      padding:
          const EdgeInsets.all(
        20,
      ),
      child:
          Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          if (MediaQuery.sizeOf(context).width < 900) _buildHeader(),
          _buildFilters(),

          const SizedBox(
            height:
                16,
          ),

          _buildSummary(),

          const SizedBox(
            height:
                18,
          ),

          if (drafts.isEmpty)
            _buildEmptyState()
          else
            _buildClasses(),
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
        16,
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
          AdaptiveRow(breakpoint: 950,
        children: [
          SizedBox(
            width:
                220,
            child:
                InputDecorator(
              decoration:
                  const InputDecoration(
                labelText:
                    'Academic Year',
                prefixIcon:
                    Icon(
                  Icons
                      .calendar_month_outlined,
                ),
              ),
              child:
                  Text(
                academicYearText.isEmpty
                    ? '-'
                    : academicYearText,
              ),
            ),
          ),

          const SizedBox(
            width:
                12,
          ),

          SizedBox(
            width:
                220,
            child:
                DropdownButtonFormField<int>(
              key:
                  ValueKey(
                'whole-school-term-$selectedTermId',
              ),
              initialValue:
                  selectedTermId,
              decoration:
                  const InputDecoration(
                labelText:
                    'Exam Term',
                prefixIcon:
                    Icon(
                  Icons
                      .assignment_outlined,
                ),
              ),
              items:
                  terms.map(
                (term) {
                  return DropdownMenuItem<int>(
                    value:
                        _toInt(
                      term['id'],
                    ),
                    child:
                        Text(
                      term['term_name']
                              ?.toString() ??
                          '',
                    ),
                  );
                },
              ).toList(),
              onChanged:
                  _onTermChanged,
            ),
          ),

          const SizedBox(
            width:
                12,
          ),

          Expanded(
            child:
                DropdownButtonFormField<int?>(
              key:
                  ValueKey(
                'school-class-filter-$selectedClassFilterId',
              ),
              initialValue:
                  selectedClassFilterId,
              decoration:
                  const InputDecoration(
                labelText:
                    'View Class',
                prefixIcon:
                    Icon(
                  Icons
                      .class_outlined,
                ),
              ),
              items: [
                const DropdownMenuItem<int?>(
                  value:
                      null,
                  child:
                      Text(
                    'Whole School',
                  ),
                ),
                ...classes.map(
                  (schoolClass) {
                    return DropdownMenuItem<int?>(
                      value:
                          _toInt(
                        schoolClass['id'],
                      ),
                      child:
                          Text(
                        schoolClass['class_name']
                                ?.toString() ??
                            '',
                      ),
                    );
                  },
                ),
              ],
              onChanged:
                  (value) {
                setState(() {
                  selectedClassFilterId =
                      value;
                });
              },
            ),
          ),

          if (selectedClassFilterId != null) ...[
            const SizedBox(
              width:
                  10,
            ),

            OutlinedButton.icon(
              onPressed:
                  _downloadSelectedClass,
              icon:
                  const Icon(
                Icons
                    .download_outlined,
              ),
              label:
                  const Text(
                'Class PDF',
              ),
            ),

            const SizedBox(
              width:
                  8,
            ),

            OutlinedButton.icon(
              onPressed:
                  _printSelectedClass,
              icon:
                  const Icon(
                Icons
                    .print_outlined,
              ),
              label:
                  const Text(
                'Print Class',
              ),
            ),
          ],
        ],
      ),
    );
  }

  // =====================================================
  // SUMMARY
  // =====================================================

  Widget _buildSummary() {
    final visible =
        _visibleDrafts();

    final scheduled =
        visible.where(
      (draft) =>
          draft.examDate != null,
    ).length;

    final pending =
        visible.length -
            scheduled;

    final visibleClasses =
        visible
            .map(
              (draft) =>
                  draft.classId,
            )
            .toSet()
            .length;

    return AdaptiveRow(breakpoint: 950,
      children: [
        Expanded(
          child:
              _SummaryCard(
            title:
                'Classes',
            value:
                '$visibleClasses',
            icon:
                Icons
                    .class_outlined,
          ),
        ),

        const SizedBox(
          width:
              12,
        ),

        Expanded(
          child:
              _SummaryCard(
            title:
                'Subjects',
            value:
                '${visible.length}',
            icon:
                Icons
                    .menu_book_outlined,
          ),
        ),

        const SizedBox(
          width:
              12,
        ),

        Expanded(
          child:
              _SummaryCard(
            title:
                'Scheduled',
            value:
                '$scheduled',
            icon:
                Icons
                    .event_available_outlined,
          ),
        ),

        const SizedBox(
          width:
              12,
        ),

        Expanded(
          child:
              _SummaryCard(
            title:
                'Pending Date',
            value:
                '$pending',
            icon:
                Icons
                    .event_busy_outlined,
          ),
        ),
      ],
    );
  }

  // =====================================================
  // CLASSES
  // =====================================================

  Widget _buildClasses() {
    final visibleDrafts =
        _visibleDrafts();

    final classIds =
        visibleDrafts
            .map(
              (draft) =>
                  draft.classId,
            )
            .toSet()
            .toList();

    return Column(
      children:
          classIds.map(
        (classId) {
          final classDrafts =
              visibleDrafts
                  .where(
                    (draft) =>
                        draft.classId ==
                        classId,
                  )
                  .toList();

          if (classDrafts.isEmpty) {
            return const SizedBox();
          }

          return Padding(
            padding:
                const EdgeInsets.only(
              bottom:
                  16,
            ),
            child:
                _buildClassCard(
              classId,
              classDrafts,
            ),
          );
        },
      ).toList(),
    );
  }

  // =====================================================
  // CLASS CARD
  // =====================================================

  Widget _buildClassCard(
    int classId,
    List<_ScheduleDraft> classDrafts,
  ) {
    final className =
        classDrafts.first.className;

    final scheduled =
        classDrafts
            .where(
              (item) =>
                  item.examDate !=
                  null,
            )
            .length;

    return Container(
      width:
          double.infinity,
      decoration:
          BoxDecoration(
        color:
            Colors.white,
        borderRadius:
            BorderRadius.circular(
          15,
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
          Column(
        children: [
          Container(
            padding:
                const EdgeInsets.all(
              16,
            ),
            decoration:
                const BoxDecoration(
              color:
                  Color(
                0xFFF9FAFB,
              ),
              borderRadius:
                  BorderRadius.only(
                topLeft:
                    Radius.circular(
                  15,
                ),
                topRight:
                    Radius.circular(
                  15,
                ),
              ),
            ),
            child:
                Row(
              children: [
                const CircleAvatar(
                  backgroundColor:
                      Color(
                    0xFFEEF2FF,
                  ),
                  child:
                      Icon(
                    Icons
                        .class_outlined,
                    color:
                        Color(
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
                        CrossAxisAlignment.start,
                    children: [
                      Text(
                        className,
                        style:
                            const TextStyle(
                          fontSize:
                              17,
                          fontWeight:
                              FontWeight.bold,
                        ),
                      ),

                      Text(
                        '${classDrafts.length} subjects'
                        '  •  $scheduled scheduled',
                        style:
                            const TextStyle(
                          color:
                              Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),

                OutlinedButton.icon(
                  onPressed:
                      () {
                    _applyDefaultsToClass(
                      classId,
                    );
                  },
                  icon:
                      const Icon(
                    Icons
                        .tune_outlined,
                  ),
                  label:
                      const Text(
                    'Class Defaults',
                  ),
                ),
              ],
            ),
          ),

          const Divider(
            height:
                1,
          ),

          SingleChildScrollView(
            scrollDirection:
                Axis.horizontal,
            child:
                DataTable(
              columns:
                  const [
                DataColumn(
                  label:
                      Text(
                    '#',
                  ),
                ),
                DataColumn(
                  label:
                      Text(
                    'Subject',
                  ),
                ),
                DataColumn(
                  label:
                      Text(
                    'Date',
                  ),
                ),
                DataColumn(
                  label:
                      Text(
                    'Start',
                  ),
                ),
                DataColumn(
                  label:
                      Text(
                    'End',
                  ),
                ),
                DataColumn(
                  label:
                      Text(
                    'Total',
                  ),
                ),
                DataColumn(
                  label:
                      Text(
                    'Pass',
                  ),
                ),
                DataColumn(
                  label:
                      Text(
                    'Room',
                  ),
                ),
                DataColumn(
                  label:
                      Text(
                    'Status',
                  ),
                ),
                DataColumn(
                  label:
                      Text(
                    'Edit',
                  ),
                ),
              ],
              rows:
                  List.generate(
                classDrafts.length,
                (
                  index,
                ) {
                  final draft =
                      classDrafts[
                          index];

                  return DataRow(
                    cells: [
                      DataCell(
                        Text(
                          '${index + 1}',
                        ),
                      ),

                      DataCell(
                        SizedBox(
                          width:
                              180,
                          child:
                              Column(
                            mainAxisAlignment:
                                MainAxisAlignment.center,
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              Text(
                                draft.subjectName,
                                style:
                                    const TextStyle(
                                  fontWeight:
                                      FontWeight.w600,
                                ),
                              ),

                              if (draft
                                  .subjectCode
                                  .trim()
                                  .isNotEmpty)
                                Text(
                                  draft.subjectCode,
                                  style:
                                      const TextStyle(
                                    fontSize:
                                        11,
                                    color:
                                        Colors.grey,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),

                      DataCell(
                        Text(
                          draft.examDate ==
                                  null
                              ? 'Not Set'
                              : _dateText(
                                  draft.examDate!,
                                ),
                        ),
                      ),

                      DataCell(
                        Text(
                          draft.startTime ==
                                  null
                              ? '-'
                              : _timeText(
                                  draft.startTime,
                                ),
                        ),
                      ),

                      DataCell(
                        Text(
                          draft.endTime ==
                                  null
                              ? '-'
                              : _timeText(
                                  draft.endTime,
                                ),
                        ),
                      ),

                      DataCell(
                        Text(
                          _numberText(
                            draft.totalMarks,
                          ),
                        ),
                      ),

                      DataCell(
                        Text(
                          _numberText(
                            draft.passMarks,
                          ),
                        ),
                      ),

                      DataCell(
                        Text(
                          draft.room
                                  .trim()
                                  .isEmpty
                              ? '-'
                              : draft.room,
                        ),
                      ),

                      DataCell(
                        _ScheduleStatusBadge(
                          scheduled:
                              draft.examDate !=
                                  null,
                        ),
                      ),

                      DataCell(
                        IconButton(
                          tooltip:
                              'Edit Subject Schedule',
                          onPressed:
                              () {
                            _editDraft(
                              draft,
                            );
                          },
                          icon:
                              const Icon(
                            Icons
                                .edit_outlined,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // EMPTY
  // =====================================================

  Widget _buildEmptyState() {
    return Container(
      width:
          double.infinity,
      padding:
          const EdgeInsets.all(
        50,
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
          const Column(
        children: [
          Icon(
            Icons
                .event_note_outlined,
            size:
                55,
            color:
                Colors.grey,
          ),

          SizedBox(
            height:
                12,
          ),

          Text(
            'No class subjects available.',
            style:
                TextStyle(
              fontSize:
                  17,
              fontWeight:
                  FontWeight.bold,
            ),
          ),

          SizedBox(
            height:
                4,
          ),

          Text(
            'Assign subjects to classes first, then return to Exam Schedule.',
            style:
                TextStyle(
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

  List<_ScheduleDraft> _visibleDrafts() {
    final classId =
        selectedClassFilterId;

    if (classId == null) {
      return drafts;
    }

    return drafts
        .where(
          (draft) =>
              draft.classId ==
              classId,
        )
        .toList();
  }

  String _selectedTermName() {
    final id =
        selectedTermId;

    if (id == null) {
      return 'Exam';
    }

    for (final term in terms) {
      if (_toInt(
            term['id'],
          ) ==
          id) {
        return term['term_name']
                ?.toString() ??
            'Exam';
      }
    }

    return 'Exam';
  }

  String _className(
    int classId,
  ) {
    for (final item in classes) {
      if (_toInt(
            item['id'],
          ) ==
          classId) {
        return item['class_name']
                ?.toString() ??
            'Class';
      }
    }

    return 'Class';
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
      value?.toString() ??
          '',
    );
  }

  double _toDouble(
    Object? value, {
    double fallback = 0,
  }) {
    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(
          value?.toString() ??
              '',
        ) ??
        fallback;
  }

  DateTime? _parseDate(
    Object? value,
  ) {
    final text =
        value
                ?.toString()
                .trim() ??
            '';

    if (text.isEmpty) {
      return null;
    }

    return DateTime.tryParse(
      text,
    );
  }

  TimeOfDay? _parseTime(
    Object? value,
  ) {
    final text =
        value
                ?.toString()
                .trim() ??
            '';

    if (text.isEmpty) {
      return null;
    }

    final parts =
        text.split(
      ':',
    );

    if (parts.length <
        2) {
      return null;
    }

    final hour =
        int.tryParse(
      parts[0],
    );

    final minute =
        int.tryParse(
      parts[1],
    );

    if (hour == null ||
        minute == null) {
      return null;
    }

    return TimeOfDay(
      hour:
          hour,
      minute:
          minute,
    );
  }

  String _timeText(
    TimeOfDay? time,
  ) {
    if (time == null) {
      return '';
    }

    return '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}';
  }

  String _dateText(
    DateTime date,
  ) {
    return '${date.day.toString().padLeft(2, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.year}';
  }

  String _numberText(
    double value,
  ) {
    if (value ==
        value.roundToDouble()) {
      return value
          .toInt()
          .toString();
    }

    return value.toStringAsFixed(
      2,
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
            Text(
          message,
        ),
      ),
    );
  }
}

// =====================================================
// SCHEDULE DRAFT
// =====================================================

class _ScheduleDraft {
  int? scheduleId;

  final int classId;
  final String className;

  final int subjectId;
  final String subjectName;
  final String subjectCode;

  DateTime? examDate;

  TimeOfDay? startTime;
  TimeOfDay? endTime;

  double totalMarks;
  double passMarks;

  String room;
  String instructions;

  _ScheduleDraft({
    required this.scheduleId,
    required this.classId,
    required this.className,
    required this.subjectId,
    required this.subjectName,
    required this.subjectCode,
    required this.examDate,
    required this.startTime,
    required this.endTime,
    required this.totalMarks,
    required this.passMarks,
    required this.room,
    required this.instructions,
  });
}

// =====================================================
// EDIT RESULT
// =====================================================

class _ScheduleEditResult {
  final DateTime? examDate;

  final TimeOfDay? startTime;
  final TimeOfDay? endTime;

  final double totalMarks;
  final double passMarks;

  final String room;
  final String instructions;

  const _ScheduleEditResult({
    required this.examDate,
    required this.startTime,
    required this.endTime,
    required this.totalMarks,
    required this.passMarks,
    required this.room,
    required this.instructions,
  });
}

// =====================================================
// EDIT DIALOG
// =====================================================

class _ScheduleEditDialog
    extends StatefulWidget {
  final _ScheduleDraft draft;

  const _ScheduleEditDialog({
    required this.draft,
  });

  @override
  State<_ScheduleEditDialog>
      createState() =>
          _ScheduleEditDialogState();
}

class _ScheduleEditDialogState
    extends State<
        _ScheduleEditDialog> {
  final formKey =
      GlobalKey<FormState>();

  DateTime? examDate;

  TimeOfDay? startTime;
  TimeOfDay? endTime;

  late final TextEditingController
      totalController;

  late final TextEditingController
      passController;

  late final TextEditingController
      roomController;

  late final TextEditingController
      instructionsController;

  @override
  void initState() {
    super.initState();

    examDate =
        widget.draft.examDate;

    startTime =
        widget.draft.startTime;

    endTime =
        widget.draft.endTime;

    totalController =
        TextEditingController(
      text:
          _numberText(
        widget.draft.totalMarks,
      ),
    );

    passController =
        TextEditingController(
      text:
          _numberText(
        widget.draft.passMarks,
      ),
    );

    roomController =
        TextEditingController(
      text:
          widget.draft.room,
    );

    instructionsController =
        TextEditingController(
      text:
          widget.draft.instructions,
    );
  }

  @override
  void dispose() {
    totalController.dispose();
    passController.dispose();
    roomController.dispose();
    instructionsController.dispose();

    super.dispose();
  }

  Future<void> _pickDate() async {
    final result =
        await showDatePicker(
      context:
          context,
      initialDate:
          examDate ??
              DateTime.now(),
      firstDate:
          DateTime(
        2000,
      ),
      lastDate:
          DateTime(
        2100,
      ),
    );

    if (result == null) {
      return;
    }

    setState(() {
      examDate =
          result;
    });
  }

  Future<void> _pickStartTime() async {
    final result =
        await showTimePicker(
      context:
          context,
      initialTime:
          startTime ??
              const TimeOfDay(
                hour: 8,
                minute: 0,
              ),
    );

    if (result == null) {
      return;
    }

    setState(() {
      startTime =
          result;
    });
  }

  Future<void> _pickEndTime() async {
    final result =
        await showTimePicker(
      context:
          context,
      initialTime:
          endTime ??
              const TimeOfDay(
                hour: 10,
                minute: 0,
              ),
    );

    if (result == null) {
      return;
    }

    setState(() {
      endTime =
          result;
    });
  }

  @override
  Widget build(
    BuildContext context,
  ) {
    return AlertDialog(
      title:
          Text(
        '${widget.draft.className} - '
        '${widget.draft.subjectName}',
      ),
      content:
          SizedBox(
        width:
            650,
        child:
            Form(
          key:
              formKey,
          child:
              SingleChildScrollView(
            child:
                Column(
              mainAxisSize:
                  MainAxisSize.min,
              children: [
                AdaptiveRow(
                  children: [
                    Expanded(
                      child:
                          _PickerField(
                        label:
                            'Exam Date',
                        value:
                            examDate ==
                                    null
                                ? 'Select Date'
                                : _dateText(
                                    examDate!,
                                  ),
                        icon:
                            Icons
                                .calendar_month_outlined,
                        onTap:
                            _pickDate,
                      ),
                    ),

                    const SizedBox(
                      width:
                          12,
                    ),

                    Expanded(
                      child:
                          _PickerField(
                        label:
                            'Start Time',
                        value:
                            startTime ==
                                    null
                                ? 'Select Time'
                                : _timeText(
                                    startTime,
                                  ),
                        icon:
                            Icons
                                .schedule_outlined,
                        onTap:
                            _pickStartTime,
                      ),
                    ),

                    const SizedBox(
                      width:
                          12,
                    ),

                    Expanded(
                      child:
                          _PickerField(
                        label:
                            'End Time',
                        value:
                            endTime ==
                                    null
                                ? 'Select Time'
                                : _timeText(
                                    endTime,
                                  ),
                        icon:
                            Icons
                                .schedule_outlined,
                        onTap:
                            _pickEndTime,
                      ),
                    ),
                  ],
                ),

                const SizedBox(
                  height:
                      14,
                ),

                AdaptiveRow(
                  children: [
                    Expanded(
                      child:
                          TextFormField(
                        controller:
                            totalController,
                        keyboardType:
                            const TextInputType
                                .numberWithOptions(
                          decimal:
                              true,
                        ),
                        decoration:
                            const InputDecoration(
                          labelText:
                              'Total Marks',
                        ),
                        validator:
                            (value) {
                          final number =
                              double.tryParse(
                            value
                                    ?.trim() ??
                                '',
                          );

                          if (number ==
                                  null ||
                              number <=
                                  0) {
                            return 'Enter valid marks';
                          }

                          return null;
                        },
                      ),
                    ),

                    const SizedBox(
                      width:
                          12,
                    ),

                    Expanded(
                      child:
                          TextFormField(
                        controller:
                            passController,
                        keyboardType:
                            const TextInputType
                                .numberWithOptions(
                          decimal:
                              true,
                        ),
                        decoration:
                            const InputDecoration(
                          labelText:
                              'Pass Marks',
                        ),
                        validator:
                            (value) {
                          final number =
                              double.tryParse(
                            value
                                    ?.trim() ??
                                '',
                          );

                          if (number ==
                                  null ||
                              number <
                                  0) {
                            return 'Enter valid marks';
                          }

                          return null;
                        },
                      ),
                    ),

                    const SizedBox(
                      width:
                          12,
                    ),

                    Expanded(
                      child:
                          TextFormField(
                        controller:
                            roomController,
                        decoration:
                            const InputDecoration(
                          labelText:
                              'Room',
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(
                  height:
                      14,
                ),

                TextFormField(
                  controller:
                      instructionsController,
                  minLines:
                      2,
                  maxLines:
                      4,
                  decoration:
                      const InputDecoration(
                    labelText:
                        'Instructions',
                    alignLabelWithHint:
                        true,
                  ),
                ),
              ],
            ),
          ),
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

        FilledButton.icon(
          onPressed:
              () {
            if (!formKey
                .currentState!
                .validate()) {
              return;
            }

            final total =
                double.parse(
              totalController.text
                  .trim(),
            );

            final pass =
                double.parse(
              passController.text
                  .trim(),
            );

            if (pass >
                total) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(
                const SnackBar(
                  content:
                      Text(
                    'Pass marks cannot exceed total marks.',
                  ),
                ),
              );

              return;
            }

            Navigator.pop(
              context,
              _ScheduleEditResult(
                examDate:
                    examDate,
                startTime:
                    startTime,
                endTime:
                    endTime,
                totalMarks:
                    total,
                passMarks:
                    pass,
                room:
                    roomController.text.trim(),
                instructions:
                    instructionsController.text.trim(),
              ),
            );
          },
          icon:
              const Icon(
            Icons
                .check_outlined,
          ),
          label:
              const Text(
            'Apply',
          ),
        ),
      ],
    );
  }

  String _dateText(
    DateTime date,
  ) {
    return '${date.day.toString().padLeft(2, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.year}';
  }

  String _timeText(
    TimeOfDay? time,
  ) {
    if (time == null) {
      return '';
    }

    return '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}';
  }

  String _numberText(
    double value,
  ) {
    if (value ==
        value.roundToDouble()) {
      return value
          .toInt()
          .toString();
    }

    return value.toStringAsFixed(
      2,
    );
  }
}

// =====================================================
// CLASS DEFAULTS
// =====================================================

class _ClassDefaultsResult {
  final TimeOfDay? startTime;
  final TimeOfDay? endTime;

  final double? totalMarks;
  final double? passMarks;

  final String room;

  const _ClassDefaultsResult({
    required this.startTime,
    required this.endTime,
    required this.totalMarks,
    required this.passMarks,
    required this.room,
  });
}

class _ClassDefaultsDialog
    extends StatefulWidget {
  const _ClassDefaultsDialog();

  @override
  State<_ClassDefaultsDialog>
      createState() =>
          _ClassDefaultsDialogState();
}

class _ClassDefaultsDialogState
    extends State<
        _ClassDefaultsDialog> {
  TimeOfDay? startTime;
  TimeOfDay? endTime;

  final totalController =
      TextEditingController();

  final passController =
      TextEditingController();

  final roomController =
      TextEditingController();

  @override
  void dispose() {
    totalController.dispose();
    passController.dispose();
    roomController.dispose();

    super.dispose();
  }

  Future<void> _pickStart() async {
    final result =
        await showTimePicker(
      context:
          context,
      initialTime:
          startTime ??
              const TimeOfDay(
                hour: 8,
                minute: 0,
              ),
    );

    if (result != null) {
      setState(() {
        startTime =
            result;
      });
    }
  }

  Future<void> _pickEnd() async {
    final result =
        await showTimePicker(
      context:
          context,
      initialTime:
          endTime ??
              const TimeOfDay(
                hour: 10,
                minute: 0,
              ),
    );

    if (result != null) {
      setState(() {
        endTime =
            result;
      });
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) {
    return AlertDialog(
      title:
          const Text(
        'Apply Class Defaults',
      ),
      content:
          SizedBox(
        width:
            520,
        child:
            Column(
          mainAxisSize:
              MainAxisSize.min,
          children: [
            const Text(
              'Apply common values to all subjects of this class. '
              'Exam dates remain individual for each subject.',
              style:
                  TextStyle(
                color:
                    Colors.grey,
              ),
            ),

            const SizedBox(
              height:
                  18,
            ),

            AdaptiveRow(
              children: [
                Expanded(
                  child:
                      _PickerField(
                    label:
                        'Start Time',
                    value:
                        startTime ==
                                null
                            ? 'No Change'
                            : _timeText(
                                startTime,
                              ),
                    icon:
                        Icons
                            .schedule_outlined,
                    onTap:
                        _pickStart,
                  ),
                ),

                const SizedBox(
                  width:
                      12,
                ),

                Expanded(
                  child:
                      _PickerField(
                    label:
                        'End Time',
                    value:
                        endTime ==
                                null
                            ? 'No Change'
                            : _timeText(
                                endTime,
                              ),
                    icon:
                        Icons
                            .schedule_outlined,
                    onTap:
                        _pickEnd,
                  ),
                ),
              ],
            ),

            const SizedBox(
              height:
                  14,
            ),

            AdaptiveRow(
              children: [
                Expanded(
                  child:
                      TextField(
                    controller:
                        totalController,
                    keyboardType:
                        const TextInputType
                            .numberWithOptions(
                      decimal:
                          true,
                    ),
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Total Marks',
                      hintText:
                          'No Change',
                    ),
                  ),
                ),

                const SizedBox(
                  width:
                      12,
                ),

                Expanded(
                  child:
                      TextField(
                    controller:
                        passController,
                    keyboardType:
                        const TextInputType
                            .numberWithOptions(
                      decimal:
                          true,
                    ),
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Pass Marks',
                      hintText:
                          'No Change',
                    ),
                  ),
                ),

                const SizedBox(
                  width:
                      12,
                ),

                Expanded(
                  child:
                      TextField(
                    controller:
                        roomController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Room',
                      hintText:
                          'No Change',
                    ),
                  ),
                ),
              ],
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

        FilledButton(
          onPressed:
              () {
            Navigator.pop(
              context,
              _ClassDefaultsResult(
                startTime:
                    startTime,
                endTime:
                    endTime,
                totalMarks:
                    double.tryParse(
                  totalController.text
                      .trim(),
                ),
                passMarks:
                    double.tryParse(
                  passController.text
                      .trim(),
                ),
                room:
                    roomController.text
                        .trim(),
              ),
            );
          },
          child:
              const Text(
            'Apply to Class',
          ),
        ),
      ],
    );
  }

  String _timeText(
    TimeOfDay? time,
  ) {
    if (time == null) {
      return '';
    }

    return '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}';
  }
}

// =====================================================
// PICKER FIELD
// =====================================================

class _PickerField
    extends StatelessWidget {
  final String label;
  final String value;

  final IconData icon;

  final VoidCallback onTap;

  const _PickerField({
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return InkWell(
      onTap:
          onTap,
      borderRadius:
          BorderRadius.circular(
        10,
      ),
      child:
          InputDecorator(
        decoration:
            InputDecoration(
          labelText:
              label,
          prefixIcon:
              Icon(
            icon,
          ),
        ),
        child:
            Text(
          value,
        ),
      ),
    );
  }
}

// =====================================================
// SUMMARY CARD
// =====================================================

class _SummaryCard
    extends StatelessWidget {
  final String title;
  final String value;

  final IconData icon;

  const _SummaryCard({
    required this.title,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return Container(
      padding:
          const EdgeInsets.all(
        16,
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
          AdaptiveRow(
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
                  CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style:
                      const TextStyle(
                    fontSize:
                        21,
                    fontWeight:
                        FontWeight.bold,
                  ),
                ),

                Text(
                  title,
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
    );
  }
}

// =====================================================
// STATUS BADGE
// =====================================================

class _ScheduleStatusBadge
    extends StatelessWidget {
  final bool scheduled;

  const _ScheduleStatusBadge({
    required this.scheduled,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return Container(
      padding:
          const EdgeInsets.symmetric(
        horizontal:
            9,
        vertical:
            4,
      ),
      decoration:
          BoxDecoration(
        color:
            scheduled
                ? const Color(
                    0xFFF0FDF4,
                  )
                : const Color(
                    0xFFFFF7ED,
                  ),
        borderRadius:
            BorderRadius.circular(
          20,
        ),
      ),
      child:
          Text(
        scheduled
            ? 'Scheduled'
            : 'Pending',
        style:
            TextStyle(
          color:
              scheduled
                  ? const Color(
                      0xFF15803D,
                    )
                  : const Color(
                      0xFFC2410C,
                    ),
          fontSize:
              11,
          fontWeight:
              FontWeight.w600,
        ),
      ),
    );
  }
}