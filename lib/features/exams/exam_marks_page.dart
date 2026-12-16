import 'package:flutter/material.dart';
import '../../widgets/adaptive_row.dart';

import '../../services/exam_marks_service.dart';
import '../../services/exam_service.dart';

class ExamMarksPage extends StatefulWidget {
  final int? academicYearId;

  const ExamMarksPage({
    super.key,
    this.academicYearId,
  });

  @override
  State<ExamMarksPage> createState() =>
      _ExamMarksPageState();
}

class _ExamMarksPageState
    extends State<ExamMarksPage> {
  bool loading = true;
  bool loadingStudents = false;
  bool saving = false;

  int? selectedAcademicYearId;
  int? selectedTermId;
  int? selectedClassId;
  int? selectedSectionId;
  int? selectedSubjectId;

  String academicYearText = '';

  List<Map<String, Object?>> terms = [];
  List<Map<String, Object?>> classes = [];
  List<Map<String, Object?>> sections = [];
  List<Map<String, Object?>> subjects = [];

  List<_StudentMarkRow> studentRows = [];

  Map<String, Object?>? selectedSchedule;

  String submissionStatus = 'draft';

  double totalMarks = 0;
  double passMarks = 0;

  bool termMarksLocked = false;
  bool termFinalized = false;

  @override
  void initState() {
    super.initState();

    _initialize();
  }

  @override
  void didUpdateWidget(
    covariant ExamMarksPage oldWidget,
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
      await ExamService.instance.initialize();
      await ExamMarksService.instance.initialize();

      int? academicYearId =
          widget.academicYearId;

      if (academicYearId == null) {
        final activeYear =
            await ExamService.instance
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
          await ExamMarksService.instance
              .getClasses();

      List<Map<String, Object?>> loadedTerms =
          [];

      if (academicYearId != null) {
        loadedTerms =
            await ExamService.instance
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

      if (selectedClassId == null &&
          classes.isNotEmpty) {
        selectedClassId =
            _toInt(
          classes.first['id'],
        );
      }

      if (selectedClassId != null) {
        await _loadSections();
      }

      if (selectedTermId != null &&
          selectedClassId != null) {
        await _loadSubjects();
      }

      await _refreshTermState();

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
        'Could not load Marks Entry: $e',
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
        await ExamService.instance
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
  // LOAD SECTIONS
  // =====================================================

  Future<void> _loadSections() async {
    final classId =
        selectedClassId;

    if (classId == null) {
      sections = [];
      selectedSectionId = null;
      return;
    }

    final result =
        await ExamMarksService.instance
            .getSectionsForClass(
      classId,
    );

    sections = result;

    if (selectedSectionId != null &&
        !sections.any(
          (section) =>
              _toInt(
                section['id'],
              ) ==
              selectedSectionId,
        )) {
      selectedSectionId = null;
    }

    if (mounted) {
      setState(() {});
    }
  }

  // =====================================================
  // LOAD SUBJECTS
  // =====================================================

  Future<void> _loadSubjects() async {
    final termId =
        selectedTermId;

    final classId =
        selectedClassId;

    if (termId == null ||
        classId == null) {
      subjects = [];
      selectedSubjectId = null;
      return;
    }

    final result =
        await ExamMarksService.instance
            .getScheduledSubjects(
      termId:
          termId,
      classId:
          classId,
    );

    subjects = result;

    if (selectedSubjectId != null &&
        !subjects.any(
          (subject) =>
              _toInt(
                subject['subject_id'],
              ) ==
              selectedSubjectId,
        )) {
      selectedSubjectId = null;
    }

    if (selectedSubjectId == null &&
        subjects.isNotEmpty) {
      selectedSubjectId =
          _toInt(
        subjects.first['subject_id'],
      );
    }

    if (mounted) {
      setState(() {});
    }
  }

  // =====================================================
  // REFRESH TERM STATE
  // =====================================================

  Future<void> _refreshTermState() async {
    final termId =
        selectedTermId;

    if (termId == null) {
      termMarksLocked = false;
      termFinalized = false;
      return;
    }

    termMarksLocked =
        await ExamMarksService.instance
            .isTermMarksLocked(
      termId,
    );

    termFinalized =
        await ExamMarksService.instance
            .isTermFinalized(
      termId,
    );

    if (mounted) {
      setState(() {});
    }
  }

  // =====================================================
  // LOAD STUDENTS
  // =====================================================

  Future<void> _loadStudents() async {
    final termId =
        selectedTermId;

    final classId =
        selectedClassId;

    final subjectId =
        selectedSubjectId;

    if (termId == null ||
        classId == null ||
        subjectId == null) {
      _showMessage(
        'Select term, class and subject first.',
      );

      return;
    }

    if (mounted) {
      setState(() {
        loadingStudents = true;
      });
    }

    try {
      selectedSchedule =
          await ExamMarksService.instance
              .getExamSchedule(
        termId:
            termId,
        classId:
            classId,
        subjectId:
            subjectId,
      );

      if (selectedSchedule == null) {
        throw Exception(
          'Create the exam schedule for this subject first.',
        );
      }

      totalMarks =
          _toDouble(
        selectedSchedule?['total_marks'],
      );

      passMarks =
          _toDouble(
        selectedSchedule?['pass_marks'],
      );

      final rows =
          await ExamMarksService.instance
              .getMarksEntrySheet(
        termId:
            termId,
        classId:
            classId,
        subjectId:
            subjectId,
        sectionId:
            selectedSectionId,
      );

      submissionStatus =
          await ExamMarksService.instance
              .getSubjectSubmissionStatus(
        termId:
            termId,
        classId:
            classId,
        subjectId:
            subjectId,
      );

      studentRows =
          rows.map(
        (row) {
          return _StudentMarkRow(
            studentId:
                _toInt(
                      row['id'],
                    ) ??
                    0,

            rollNo:
                row['roll_no']
                        ?.toString() ??
                    '',

            admissionNo:
                row['admission_no']
                        ?.toString() ??
                    '',

            studentName:
                row['student_name']
                        ?.toString() ??
                    '',

            fatherName:
                row['father_name']
                        ?.toString() ??
                    '',

            status:
                row['student_status']
                        ?.toString() ??
                    'present',

            obtainedMarks:
                row['obtained_marks'] ==
                        null
                    ? null
                    : _toDouble(
                        row['obtained_marks'],
                      ),

            remarks:
                row['mark_remarks']
                        ?.toString() ??
                    '',
          );
        },
      ).toList();

      await _refreshTermState();

      if (!mounted) return;

      setState(() {
        loadingStudents = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loadingStudents = false;
        studentRows = [];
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
  // TERM CHANGE
  // =====================================================

  Future<void> _onTermChanged(
    int? value,
  ) async {
    if (value == null) {
      return;
    }

    setState(() {
      selectedTermId = value;
      selectedSubjectId = null;
      subjects = [];
      studentRows = [];
      selectedSchedule = null;
    });

    await _loadSubjects();
    await _refreshTermState();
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
      selectedSectionId = null;
      selectedSubjectId = null;
      sections = [];
      subjects = [];
      studentRows = [];
      selectedSchedule = null;
    });

    await _loadSections();
    await _loadSubjects();
  }

  // =====================================================
  // SECTION CHANGE
  // =====================================================

  void _onSectionChanged(
    int? value,
  ) {
    setState(() {
      selectedSectionId = value;
      studentRows = [];
    });
  }

  // =====================================================
  // SUBJECT CHANGE
  // =====================================================

  void _onSubjectChanged(
    int? value,
  ) {
    setState(() {
      selectedSubjectId = value;
      studentRows = [];
      selectedSchedule = null;
    });
  }

  // =====================================================
  // SAVE DRAFT
  // =====================================================

  Future<void> _saveDraft() async {
    await _saveMarks(
      submit:
          false,
    );
  }

  // =====================================================
  // SUBMIT MARKS
  // =====================================================

  Future<void> _submitMarks() async {
    final confirmed =
        await showDialog<bool>(
      context:
          context,
      builder:
          (dialogContext) {
        return AlertDialog(
          title:
              const Text(
            'Submit Marks',
          ),
          content:
              const Text(
            'Submit these marks for review?\n\n'
            'You can still reopen them later unless the term is locked.',
          ),
          actions: [
            TextButton(
              onPressed:
                  () {
                Navigator.pop(
                  dialogContext,
                  false,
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
                  dialogContext,
                  true,
                );
              },
              child:
                  const Text(
                'Submit',
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    await _saveMarks(
      submit:
          true,
    );
  }

  // =====================================================
  // SAVE MARKS CORE
  // =====================================================

  Future<void> _saveMarks({
    required bool submit,
  }) async {
    final termId =
        selectedTermId;

    final classId =
        selectedClassId;

    final subjectId =
        selectedSubjectId;

    if (termId == null ||
        classId == null ||
        subjectId == null) {
      _showMessage(
        'Select term, class and subject first.',
      );

      return;
    }

    if (studentRows.isEmpty) {
      _showMessage(
        'Load students first.',
      );

      return;
    }

    if (termMarksLocked) {
      _showMessage(
        'Marks entry is locked for this term.',
      );

      return;
    }

    if (termFinalized) {
      _showMessage(
        'This term result has already been finalized.',
      );

      return;
    }

    final entries =
        <ExamMarkEntry>[];

    for (final row in studentRows) {
      if (row.status ==
          'present') {
        if (row.obtainedMarks == null) {
          _showMessage(
            'Enter marks for ${row.studentName}.',
          );

          return;
        }

        if (row.obtainedMarks! < 0 ||
            row.obtainedMarks! >
                totalMarks) {
          _showMessage(
            '${row.studentName}: marks must be between 0 and '
            '${_numberText(totalMarks)}.',
          );

          return;
        }
      }

      entries.add(
        ExamMarkEntry(
          studentId:
              row.studentId,
          studentStatus:
              row.status,
          obtainedMarks:
              row.status ==
                      'present'
                  ? row.obtainedMarks
                  : null,
          remarks:
              row.remarks,
        ),
      );
    }

    if (mounted) {
      setState(() {
        saving = true;
      });
    }

    try {
      if (submit) {
        await ExamMarksService.instance
            .submitMarks(
          termId:
              termId,
          classId:
              classId,
          subjectId:
              subjectId,
          entries:
              entries,
          enteredByType:
              'admin',
        );
      } else {
        await ExamMarksService.instance
            .saveDraft(
          termId:
              termId,
          classId:
              classId,
          subjectId:
              subjectId,
          entries:
              entries,
          enteredByType:
              'admin',
        );
      }

      if (!mounted) return;

      setState(() {
        saving = false;
      });

      _showMessage(
        submit
            ? 'Marks submitted successfully.'
            : 'Marks saved as draft.',
      );

      await _loadStudents();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        saving = false;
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
  // MARKS CHANGED
  // =====================================================

  void _setMarks(
    int index,
    String value,
  ) {
    final marks =
        double.tryParse(
      value.trim(),
    );

    setState(() {
      studentRows[index].obtainedMarks =
          marks;
    });
  }

  // =====================================================
  // STATUS CHANGED
  // =====================================================

  void _setStatus(
    int index,
    String status,
  ) {
    setState(() {
      studentRows[index].status =
          status;

      if (status !=
          'present') {
        studentRows[index].obtainedMarks =
            null;
      }
    });
  }

  // =====================================================
  // REMARKS CHANGED
  // =====================================================

  void _setRemarks(
    int index,
    String value,
  ) {
    studentRows[index].remarks =
        value;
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

    if (MediaQuery.sizeOf(context).width < 900) {
      return ListView(padding: const EdgeInsets.all(12), children: [
        _buildHeader(), const SizedBox(height: 8), _buildFilters(), const SizedBox(height: 8),
        if (selectedSchedule != null) _buildExamSummary(), const SizedBox(height: 8),
        SizedBox(height: 520, child: loadingStudents ? const Center(child: CircularProgressIndicator()) : studentRows.isEmpty ? _buildEmptyState() : _buildMarksTable()),
      ]);
    }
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
                _buildBody(),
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
                  'Marks Entry',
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
                  'Enter student marks separately for each term, class and subject.',
                  style:
                      TextStyle(
                    color:
                        Colors.grey,
                  ),
                ),
              ],
            ),
          ),

          if (studentRows.isNotEmpty) ...[
            OutlinedButton.icon(
              onPressed:
                  saving ||
                          termMarksLocked ||
                          termFinalized
                      ? null
                      : _saveDraft,
              icon:
                  const Icon(
                Icons
                    .save_outlined,
              ),
              label:
                  const Text(
                'Save Draft',
              ),
            ),

            const SizedBox(
              width:
                  10,
            ),

            FilledButton.icon(
              onPressed:
                  saving ||
                          termMarksLocked ||
                          termFinalized
                      ? null
                      : _submitMarks,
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
                              .send_outlined,
                        ),
              label:
                  Text(
                saving
                    ? 'Saving...'
                    : 'Submit Marks',
              ),
            ),
          ],
        ],
      ),
    );
  }

  // =====================================================
  // BODY
  // =====================================================

  Widget _buildBody() {
    return Column(
      children: [
        Padding(
          padding:
              const EdgeInsets.all(
            18,
          ),
          child:
              Column(
            children: [
              _buildFilters(),

              const SizedBox(
                height:
                    14,
              ),

              if (selectedSchedule !=
                  null)
                _buildExamSummary(),
            ],
          ),
        ),

        Expanded(
          child:
              loadingStudents
                  ? const Center(
                      child:
                          CircularProgressIndicator(),
                    )
                  : studentRows.isEmpty
                      ? _buildEmptyState()
                      : _buildMarksTable(),
        ),
      ],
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
          Wrap(
        spacing:
            12,
        runSpacing:
            12,
        crossAxisAlignment:
            WrapCrossAlignment.center,
        children: [
          SizedBox(
            width:
                190,
            child:
                InputDecorator(
              decoration:
                  const InputDecoration(
                labelText:
                    'Academic Year',
              ),
              child:
                  Text(
                academicYearText.isEmpty
                    ? '-'
                    : academicYearText,
              ),
            ),
          ),

          SizedBox(
            width:
                190,
            child:
                DropdownButtonFormField<int>(
              key:
                  ValueKey(
                'marks-term-$selectedTermId',
              ),
              initialValue:
                  selectedTermId,
              decoration:
                  const InputDecoration(
                labelText:
                    'Term',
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

          SizedBox(
            width:
                190,
            child:
                DropdownButtonFormField<int>(
              key:
                  ValueKey(
                'marks-class-$selectedClassId',
              ),
              initialValue:
                  selectedClassId,
              decoration:
                  const InputDecoration(
                labelText:
                    'Class',
              ),
              items:
                  classes.map(
                (schoolClass) {
                  return DropdownMenuItem<int>(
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
              ).toList(),
              onChanged:
                  _onClassChanged,
            ),
          ),

          SizedBox(
            width:
                180,
            child:
                DropdownButtonFormField<int?>(
              key:
                  ValueKey(
                'marks-section-$selectedSectionId-$selectedClassId',
              ),
              initialValue:
                  selectedSectionId,
              decoration:
                  const InputDecoration(
                labelText:
                    'Section',
              ),
              items: [
                const DropdownMenuItem<int?>(
                  value:
                      null,
                  child:
                      Text(
                    'All Sections',
                  ),
                ),
                ...sections.map(
                  (section) {
                    return DropdownMenuItem<int?>(
                      value:
                          _toInt(
                        section['id'],
                      ),
                      child:
                          Text(
                        section['section_name']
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
            width:
                230,
            child:
                DropdownButtonFormField<int>(
              key:
                  ValueKey(
                'marks-subject-$selectedSubjectId-$selectedClassId-$selectedTermId',
              ),
              initialValue:
                  selectedSubjectId,
              decoration:
                  const InputDecoration(
                labelText:
                    'Subject',
              ),
              items:
                  subjects.map(
                (subject) {
                  final name =
                      subject['subject_name']
                              ?.toString() ??
                          '';

                  final code =
                      subject['subject_code']
                              ?.toString()
                              .trim() ??
                          '';

                  return DropdownMenuItem<int>(
                    value:
                        _toInt(
                      subject['subject_id'],
                    ),
                    child:
                        Text(
                      code.isEmpty
                          ? name
                          : '$name ($code)',
                    ),
                  );
                },
              ).toList(),
              onChanged:
                  _onSubjectChanged,
            ),
          ),

          SizedBox(
            height:
                52,
            child:
                FilledButton.icon(
              onPressed:
                  selectedTermId ==
                              null ||
                          selectedClassId ==
                              null ||
                          selectedSubjectId ==
                              null
                      ? null
                      : _loadStudents,
              icon:
                  const Icon(
                Icons
                    .people_outline,
              ),
              label:
                  const Text(
                'Load Students',
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // EXAM SUMMARY
  // =====================================================

  Widget _buildExamSummary() {
    return Container(
      width:
          double.infinity,
      padding:
          const EdgeInsets.all(
        14,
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
          Wrap(
        spacing:
            24,
        runSpacing:
            8,
        children: [
          _SummaryText(
            label:
                'Subject',
            value:
                selectedSchedule?['subject_name']
                        ?.toString() ??
                    '-',
          ),

          _SummaryText(
            label:
                'Exam Date',
            value:
                _displayDate(
              selectedSchedule?['exam_date'],
            ),
          ),

          _SummaryText(
            label:
                'Total Marks',
            value:
                _numberText(
              totalMarks,
            ),
          ),

          _SummaryText(
            label:
                'Pass Marks',
            value:
                _numberText(
              passMarks,
            ),
          ),

          _SummaryText(
            label:
                'Status',
            value:
                _capitalise(
              submissionStatus,
            ),
          ),

          _SummaryText(
            label:
                'Marks Lock',
            value:
                termMarksLocked
                    ? 'Locked'
                    : 'Open',
          ),

          _SummaryText(
            label:
                'Term Result',
            value:
                termFinalized
                    ? 'Finalized'
                    : 'Open',
          ),
        ],
      ),
    );
  }

  // =====================================================
  // MARKS TABLE
  // =====================================================

  Widget _buildMarksTable() {
    return Container(
      margin:
          const EdgeInsets.fromLTRB(
        18,
        0,
        18,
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
      child:
          Column(
        children: [
          Container(
            width:
                double.infinity,
            padding:
                const EdgeInsets.all(
              14,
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
                  14,
                ),
                topRight:
                    Radius.circular(
                  14,
                ),
              ),
            ),
            child:
                Row(
              children: [
                Expanded(
                  child:
                      Text(
                    'Students: ${studentRows.length}',
                    style:
                        const TextStyle(
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),
                ),

                Text(
                  'Pass Marks: ${_numberText(passMarks)} / '
                  '${_numberText(totalMarks)}',
                  style:
                      const TextStyle(
                    fontWeight:
                        FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),

          const Divider(
            height:
                1,
          ),

          Expanded(
            child:
                SingleChildScrollView(
              scrollDirection:
                  Axis.horizontal,
              child:
                  SingleChildScrollView(
                child:
                    DataTable(
                  headingRowHeight:
                      52,
                  dataRowMinHeight:
                      68,
                  dataRowMaxHeight:
                      76,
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
                        'Roll No',
                      ),
                    ),
                    DataColumn(
                      label:
                          Text(
                        'Student',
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
                        'Obtained Marks',
                      ),
                    ),
                    DataColumn(
                      label:
                          Text(
                        'Result',
                      ),
                    ),
                    DataColumn(
                      label:
                          Text(
                        'Remarks',
                      ),
                    ),
                  ],
                  rows:
                      List.generate(
                    studentRows.length,
                    (
                      index,
                    ) {
                      return _buildStudentRow(
                        index,
                      );
                    },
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
  // STUDENT ROW
  // =====================================================

  DataRow _buildStudentRow(
    int index,
  ) {
    final row =
        studentRows[index];

    final editable =
        !termMarksLocked &&
            !termFinalized &&
            submissionStatus !=
                'locked';

    final passed =
        row.status ==
                'present' &&
            row.obtainedMarks !=
                null &&
            row.obtainedMarks! >=
                passMarks;

    return DataRow(
      cells: [
        DataCell(
          Text(
            '${index + 1}',
          ),
        ),

        DataCell(
          Text(
            row.rollNo.trim().isEmpty
                ? '-'
                : row.rollNo,
          ),
        ),

        DataCell(
          SizedBox(
            width:
                220,
            child:
                Column(
              mainAxisAlignment:
                  MainAxisAlignment.center,
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  row.studentName,
                  maxLines:
                      1,
                  overflow:
                      TextOverflow.ellipsis,
                  style:
                      const TextStyle(
                    fontWeight:
                        FontWeight.w600,
                  ),
                ),

                const SizedBox(
                  height:
                      3,
                ),

                Text(
                  'Father: ${row.fatherName.isEmpty ? '-' : row.fatherName}',
                  maxLines:
                      1,
                  overflow:
                      TextOverflow.ellipsis,
                  style:
                      const TextStyle(
                    fontSize:
                        11,
                    color:
                        Colors.grey,
                  ),
                ),

                Text(
                  'Adm: ${row.admissionNo.isEmpty ? '-' : row.admissionNo}',
                  style:
                      const TextStyle(
                    fontSize:
                        10,
                    color:
                        Colors.grey,
                  ),
                ),
              ],
            ),
          ),
        ),

        DataCell(
          SizedBox(
            width:
                130,
            child:
                DropdownButtonFormField<String>(
              key:
                  ValueKey(
                'status-${row.studentId}-${row.status}',
              ),
              initialValue:
                  row.status,
              isDense:
                  true,
              items:
                  const [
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
                      'exempt',
                  child:
                      Text(
                    'Exempt',
                  ),
                ),
              ],
              onChanged:
                  editable
                      ? (value) {
                          if (value ==
                              null) {
                            return;
                          }

                          _setStatus(
                            index,
                            value,
                          );
                        }
                      : null,
            ),
          ),
        ),

        DataCell(
          SizedBox(
            width:
                125,
            child:
                TextFormField(
              key:
                  ValueKey(
                'marks-${row.studentId}-${row.status}-${row.obtainedMarks}',
              ),
              initialValue:
                  row.obtainedMarks ==
                          null
                      ? ''
                      : _numberText(
                          row.obtainedMarks!,
                        ),
              enabled:
                  editable &&
                      row.status ==
                          'present',
              keyboardType:
                  const TextInputType
                      .numberWithOptions(
                decimal:
                    true,
              ),
              decoration:
                  InputDecoration(
                isDense:
                    true,
                hintText:
                    row.status ==
                            'present'
                        ? '0 - ${_numberText(totalMarks)}'
                        : row.status.toUpperCase(),
              ),
              onChanged:
                  (value) {
                _setMarks(
                  index,
                  value,
                );
              },
            ),
          ),
        ),

        DataCell(
          row.status ==
                  'absent'
              ? const _ResultBadge(
                  text:
                      'Absent',
                  passed:
                      false,
                )
              : row.status ==
                      'exempt'
                  ? const _ResultBadge(
                      text:
                          'Exempt',
                      passed:
                          true,
                    )
                  : row.obtainedMarks ==
                          null
                      ? const Text(
                          '-',
                        )
                      : _ResultBadge(
                          text:
                              passed
                                  ? 'Pass'
                                  : 'Fail',
                          passed:
                              passed,
                        ),
        ),

        DataCell(
          SizedBox(
            width:
                220,
            child:
                TextFormField(
              key:
                  ValueKey(
                'remarks-${row.studentId}',
              ),
              initialValue:
                  row.remarks,
              enabled:
                  editable,
              decoration:
                  const InputDecoration(
                isDense:
                    true,
                hintText:
                    'Optional',
              ),
              onChanged:
                  (value) {
                _setRemarks(
                  index,
                  value,
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  // =====================================================
  // EMPTY STATE
  // =====================================================

  Widget _buildEmptyState() {
    return Center(
      child:
          Container(
        width:
            500,
        padding:
            const EdgeInsets.all(
          35,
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
          mainAxisSize:
              MainAxisSize.min,
          children: [
            Icon(
              Icons
                  .edit_note_outlined,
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
              'Select Exam Details',
              style:
                  TextStyle(
                fontSize:
                    18,
                fontWeight:
                    FontWeight.bold,
              ),
            ),

            SizedBox(
              height:
                  5,
            ),

            Text(
              'Choose Term, Class, Section and Subject, then click Load Students.',
              textAlign:
                  TextAlign.center,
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

  // =====================================================
  // HELPERS
  // =====================================================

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
    Object? value,
  ) {
    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(
          value?.toString() ??
              '',
        ) ??
        0;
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

  String _displayDate(
    Object? value,
  ) {
    final text =
        value
                ?.toString()
                .trim() ??
            '';

    if (text.isEmpty) {
      return '-';
    }

    final date =
        DateTime.tryParse(
      text,
    );

    if (date == null) {
      return text;
    }

    return '${date.day.toString().padLeft(2, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.year}';
  }

  String _capitalise(
    String value,
  ) {
    if (value.isEmpty) {
      return value;
    }

    return '${value[0].toUpperCase()}'
        '${value.substring(1)}';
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
// STUDENT MARK ROW MODEL
// =====================================================

class _StudentMarkRow {
  final int studentId;

  final String rollNo;
  final String admissionNo;

  final String studentName;
  final String fatherName;

  String status;

  double? obtainedMarks;

  String remarks;

  _StudentMarkRow({
    required this.studentId,
    required this.rollNo,
    required this.admissionNo,
    required this.studentName,
    required this.fatherName,
    required this.status,
    required this.obtainedMarks,
    required this.remarks,
  });
}

// =====================================================
// SUMMARY TEXT
// =====================================================

class _SummaryText
    extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryText({
    required this.label,
    required this.value,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return Row(
      mainAxisSize:
          MainAxisSize.min,
      children: [
        Text(
          '$label: ',
          style:
              const TextStyle(
            color:
                Colors.grey,
          ),
        ),

        Text(
          value,
          style:
              const TextStyle(
            fontWeight:
                FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

// =====================================================
// RESULT BADGE
// =====================================================

class _ResultBadge
    extends StatelessWidget {
  final String text;
  final bool passed;

  const _ResultBadge({
    required this.text,
    required this.passed,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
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
            passed
                ? const Color(
                    0xFFF0FDF4,
                  )
                : const Color(
                    0xFFFEF2F2,
                  ),
        borderRadius:
            BorderRadius.circular(
          20,
        ),
      ),
      child:
          Text(
        text,
        style:
            TextStyle(
          color:
              passed
                  ? const Color(
                      0xFF15803D,
                    )
                  : const Color(
                      0xFFB91C1C,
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