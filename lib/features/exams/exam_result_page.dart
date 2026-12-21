import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../database/app_database.dart';
import '../../services/school_pdf_branding.dart';

import '../../services/exam_result_service.dart';
import '../../services/exam_service.dart';

class ExamResultPage extends StatefulWidget {
  final int? academicYearId;

  const ExamResultPage({
    super.key,
    this.academicYearId,
  });

  @override
  State<ExamResultPage> createState() =>
      _ExamResultPageState();
}

class _ExamResultPageState
    extends State<ExamResultPage> {
  final _examService = ExamService.instance;
  final _examResultService = ExamResultService.instance;
  final schoolDatabase = AppDatabase.instance;
  bool loading = true;
  bool loadingResults = false;

  int? selectedAcademicYearId;
  int? selectedTermId;
  int? selectedClassId;
  int? selectedSectionId;

  String academicYearText = '';

  List<Map<String, Object?>> terms = [];
  List<Map<String, Object?>> classes = [];
  List<Map<String, Object?>> sections = [];

  List<StudentTermResult> results = [];

  ClassTermSummary? summary;

  @override
  void initState() {
    super.initState();

    _initialize();
  }

  @override
  void didUpdateWidget(
    covariant ExamResultPage oldWidget,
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
          await _examResultService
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

      if (!mounted) {
        return;
      }

      setState(() {
        loading = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        loading = false;
      });

      _showMessage(
        'Could not load Term Results: $e',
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

    final loadedSections =
        await _examResultService
            .getSectionsForClass(
      classId,
    );

    sections = loadedSections;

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
  // LOAD RESULTS
  // =====================================================

  Future<void> _loadResults() async {
    final termId =
        selectedTermId;

    final classId =
        selectedClassId;

    if (termId == null ||
        classId == null) {
      _showMessage(
        'Select term and class first.',
      );

      return;
    }

    if (mounted) {
      setState(() {
        loadingResults = true;
        results = [];
        summary = null;
      });
    }

    try {
      final loadedResults =
          await _examResultService
              .getClassTermResults(
        termId:
            termId,
        classId:
            classId,
        sectionId:
            selectedSectionId,
      );

      final loadedSummary =
          await _examResultService
              .getClassTermSummary(
        termId:
            termId,
        classId:
            classId,
        sectionId:
            selectedSectionId,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        results = loadedResults;
        summary = loadedSummary;
        loadingResults = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        loadingResults = false;
        results = [];
        summary = null;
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

  void _onTermChanged(
    int? value,
  ) {
    setState(() {
      selectedTermId = value;
      results = [];
      summary = null;
    });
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
      sections = [];
      results = [];
      summary = null;
    });

    await _loadSections();
  }

  // =====================================================
  // SECTION CHANGE
  // =====================================================

  void _onSectionChanged(
    int? value,
  ) {
    setState(() {
      selectedSectionId = value;
      results = [];
      summary = null;
    });
  }

  // =====================================================
  // STUDENT DETAILS
  // =====================================================

  Future<void> _printDmc(StudentTermResult result) async {
    final termId = selectedTermId;
    final year = academicYearText;
    final term = terms.where((row) => row['id'] == termId).firstOrNull;
    final termName = term?['term_name']?.toString() ?? 'Term results';
    final finalized = term?['result_finalized'] == 1;
    try {
      final branding = await SchoolPdfBranding.load(database: schoolDatabase);
      if (!mounted) return;
      final doc = pw.Document();
      doc.addPage(pw.MultiPage(
        header: (_) => branding.header(),
        build: (_) => [
          pw.SizedBox(height: 14),
          pw.Text('Detailed Marks Certificate (DMC)',
              style: pw.TextStyle(fontSize: 19, fontWeight: pw.FontWeight.bold)),
          pw.Text('$termName | $year${finalized ? '' : ' | Provisional'}'),
          pw.SizedBox(height: 12),
          pw.Text('Student: ${result.studentName}'),
          pw.Text('Father / guardian: ${result.fatherName}'),
          pw.Text('Class: ${result.className}  Section: ${result.sectionName}'),
          pw.Text('Admission: ${result.admissionNo}  Roll no.: ${result.rollNo}'),
          pw.SizedBox(height: 10),
          pw.TableHelper.fromTextArray(
            headers: const ['Subject', 'Maximum', 'Pass', 'Obtained', 'Status', 'Grade'],
            data: [
              for (final subject in result.subjects)
                [subject.subjectName, _numberText(subject.totalMarks),
                  _numberText(subject.passMarks), _subjectObtainedText(subject),
                  subject.examStatus, subject.grade],
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Text('Marks: ${_numberText(result.obtainedMarks)} / ${_numberText(result.totalMarks)}'),
          if (result.resultStatus != 'incomplete')
            pw.Text('Percentage: ${result.percentage.toStringAsFixed(2)}%  Grade: ${result.grade}'),
          pw.Text('Result: ${result.resultStatus}'),
        ],
      ));
      final bytes = await doc.save();
      if (!mounted) return;
      await Printing.layoutPdf(name: 'detailed-marks-certificate.pdf', onLayout: (_) => bytes);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not print the DMC: $e')),
      );
    }
  }

  Future<void> _showStudentDetails(
    StudentTermResult result,
  ) async {
    await showDialog<void>(
      context:
          context,
      builder:
          (dialogContext) {
        return AlertDialog(
          title:
              Text(
            '${result.studentName} - Result Details',
          ),
          content:
              SizedBox(
            width:
                850,
            height:
                560,
            child:
                Column(
              children: [
                _buildStudentSummary(
                  result,
                ),

                const SizedBox(
                  height:
                      14,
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
                        columns:
                            const [
                          DataColumn(
                            label:
                                Text(
                              'Subject',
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
                              'Obtained',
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
                              'Percentage',
                            ),
                          ),
                          DataColumn(
                            label:
                                Text(
                              'Grade',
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
                            result.subjects
                                .map(
                          (
                            subject,
                          ) {
                            return DataRow(
                              cells: [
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
                                          subject.subjectName,
                                          style:
                                              const TextStyle(
                                            fontWeight:
                                                FontWeight.w600,
                                          ),
                                        ),
                                        if (subject.subjectCode
                                            .trim()
                                            .isNotEmpty)
                                          Text(
                                            subject.subjectCode,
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
                                    _numberText(
                                      subject.totalMarks,
                                    ),
                                  ),
                                ),

                                DataCell(
                                  Text(
                                    _numberText(
                                      subject.passMarks,
                                    ),
                                  ),
                                ),

                                DataCell(
                                  Text(
                                    _subjectObtainedText(
                                      subject,
                                    ),
                                  ),
                                ),

                                DataCell(
                                  _SubjectStatusBadge(
                                    status:
                                        subject.examStatus,
                                  ),
                                ),

                                DataCell(
                                  Text(
                                    subject.percentage ==
                                            null
                                        ? '-'
                                        : '${subject.percentage!.toStringAsFixed(2)}%',
                                  ),
                                ),

                                DataCell(
                                  Text(
                                    subject.grade,
                                    style:
                                        const TextStyle(
                                      fontWeight:
                                          FontWeight.w600,
                                    ),
                                  ),
                                ),

                                DataCell(
                                  SizedBox(
                                    width:
                                        180,
                                    child:
                                        Text(
                                      subject.remarks
                                              .trim()
                                              .isEmpty
                                          ? '-'
                                          : subject.remarks,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ).toList(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            FilledButton.tonalIcon(
              onPressed: () => _printDmc(result),
              icon: const Icon(Icons.print_outlined),
              label: const Text('Print / PDF DMC'),
            ),
            TextButton(
              onPressed:
                  () {
                Navigator.pop(
                  dialogContext,
                );
              },
              child:
                  const Text(
                'Close',
              ),
            ),
          ],
        );
      },
    );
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
        if (summary != null) _buildSummaryCards(), const SizedBox(height: 8),
        SizedBox(height: 520, child: loadingResults ? const Center(child: CircularProgressIndicator()) : results.isEmpty ? _buildEmptyState() : _buildResultsTable()),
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
          const Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          Text(
            'Term Results',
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
            'Calculate student performance, grade, position and attendance separately for each term.',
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

              if (summary != null) ...[
                const SizedBox(
                  height:
                      14,
                ),
                _buildSummaryCards(),
              ],
            ],
          ),
        ),

        Expanded(
          child:
              loadingResults
                  ? const Center(
                      child:
                          CircularProgressIndicator(),
                    )
                  : results.isEmpty
                      ? _buildEmptyState()
                      : _buildResultsTable(),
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
                prefixIcon:
                    Icon(
                  Icons
                      .school_outlined,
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

          SizedBox(
            width:
                190,
            child:
                DropdownButtonFormField<int>(
              key:
                  ValueKey(
                'result-term-$selectedTermId',
              ),
              initialValue:
                  selectedTermId,
              decoration:
                  const InputDecoration(
                labelText:
                    'Term',
                prefixIcon:
                    Icon(
                  Icons
                      .assignment_outlined,
                ),
              ),
              items:
                  terms.map(
                (
                  term,
                ) {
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
                'result-class-$selectedClassId',
              ),
              initialValue:
                  selectedClassId,
              decoration:
                  const InputDecoration(
                labelText:
                    'Class',
                prefixIcon:
                    Icon(
                  Icons
                      .class_outlined,
                ),
              ),
              items:
                  classes.map(
                (
                  schoolClass,
                ) {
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
                'result-section-$selectedClassId-$selectedSectionId',
              ),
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
                const DropdownMenuItem<int?>(
                  value:
                      null,
                  child:
                      Text(
                    'All Sections',
                  ),
                ),
                ...sections.map(
                  (
                    section,
                  ) {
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
            height:
                52,
            child:
                FilledButton.icon(
              onPressed:
                  selectedTermId ==
                              null ||
                          selectedClassId ==
                              null
                      ? null
                      : _loadResults,
              icon:
                  const Icon(
                Icons
                    .calculate_outlined,
              ),
              label:
                  const Text(
                'Calculate Results',
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // SUMMARY CARDS
  // =====================================================

  Widget _buildSummaryCards() {
    final data =
        summary!;

    return LayoutBuilder(
      builder:
          (
            context,
            constraints,
          ) {
        final width =
            constraints.maxWidth;

        final cardWidth =
            width > 1100
                ? (width - 48) / 5
                : width > 700
                    ? (width - 12) / 2
                    : width;

        return Wrap(
          spacing:
              12,
          runSpacing:
              12,
          children: [
            _SummaryCard(
              width:
                  cardWidth,
              title:
                  'Students',
              value:
                  '${data.totalStudents}',
              icon:
                  Icons.people_outline,
            ),

            _SummaryCard(
              width:
                  cardWidth,
              title:
                  'Passed',
              value:
                  '${data.passed}',
              icon:
                  Icons.check_circle_outline,
            ),

            _SummaryCard(
              width:
                  cardWidth,
              title:
                  'Failed',
              value:
                  '${data.failed}',
              icon:
                  Icons.cancel_outlined,
            ),

            _SummaryCard(
              width:
                  cardWidth,
              title:
                  'Class Average',
              value:
                  '${data.classAveragePercentage.toStringAsFixed(2)}%',
              icon:
                  Icons.analytics_outlined,
            ),

            _SummaryCard(
              width:
                  cardWidth,
              title:
                  'Pass Rate',
              value:
                  '${data.passPercentage.toStringAsFixed(2)}%',
              icon:
                  Icons.trending_up_outlined,
            ),
          ],
        );
      },
    );
  }

  // =====================================================
  // RESULTS TABLE
  // =====================================================

  Widget _buildResultsTable() {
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
                    '${_selectedTermName()} • '
                    '${_selectedClassName()}'
                    '${_selectedSectionText()}',
                    style:
                        const TextStyle(
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),
                ),

                Text(
                  '${results.length} student(s)',
                  style:
                      const TextStyle(
                    color:
                        Colors.grey,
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
                      64,
                  dataRowMaxHeight:
                      76,
                  columns:
                      const [
                    DataColumn(
                      label:
                          Text(
                        'Position',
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
                      numeric:
                          true,
                      label:
                          Text(
                        'Total',
                      ),
                    ),
                    DataColumn(
                      numeric:
                          true,
                      label:
                          Text(
                        'Obtained',
                      ),
                    ),
                    DataColumn(
                      numeric:
                          true,
                      label:
                          Text(
                        '%',
                      ),
                    ),
                    DataColumn(
                      label:
                          Text(
                        'Grade',
                      ),
                    ),
                    DataColumn(
                      label:
                          Text(
                        'Result',
                      ),
                    ),
                    DataColumn(
                      numeric:
                          true,
                      label:
                          Text(
                        'Attendance',
                      ),
                    ),
                    DataColumn(
                      label:
                          Text(
                        'Absent Subjects',
                      ),
                    ),
                    DataColumn(
                      label:
                          Text(
                        'Details',
                      ),
                    ),
                  ],
                  rows:
                      results.map(
                    (
                      result,
                    ) {
                      return _buildResultRow(
                        result,
                      );
                    },
                  ).toList(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // RESULT ROW
  // =====================================================

  DataRow _buildResultRow(
    StudentTermResult result,
  ) {
    return DataRow(
      cells: [
        DataCell(
          Text(
            _examResultService
                .positionText(
              result.position,
            ),
            style:
                TextStyle(
              fontWeight:
                  result.position != null &&
                          result.position! <=
                              3
                      ? FontWeight.bold
                      : FontWeight.normal,
            ),
          ),
        ),

        DataCell(
          Text(
            result.rollNo.trim().isEmpty
                ? '-'
                : result.rollNo,
          ),
        ),

        DataCell(
          SizedBox(
            width:
                210,
            child:
                Column(
              mainAxisAlignment:
                  MainAxisAlignment.center,
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  result.studentName,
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
                  'Father: ${result.fatherName.isEmpty ? '-' : result.fatherName}',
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
              ],
            ),
          ),
        ),

        DataCell(
          Text(
            _numberText(
              result.totalMarks,
            ),
          ),
        ),

        DataCell(
          Text(
            _numberText(
              result.obtainedMarks,
            ),
            style:
                const TextStyle(
              fontWeight:
                  FontWeight.w600,
            ),
          ),
        ),

        DataCell(
          Text(
            '${result.percentage.toStringAsFixed(2)}%',
          ),
        ),

        DataCell(
          Text(
            result.grade,
            style:
                const TextStyle(
              fontWeight:
                  FontWeight.w600,
            ),
          ),
        ),

        DataCell(
          _ResultBadge(
            status:
                result.resultStatus,
          ),
        ),

        DataCell(
          Text(
            result.attendance.totalMarkedDays ==
                    0
                ? '-'
                : '${result.attendance.attendancePercentage.toStringAsFixed(1)}%',
          ),
        ),

        DataCell(
          Text(
            '${result.absentSubjects}',
          ),
        ),

        DataCell(
          IconButton(
            tooltip:
                'View subject-wise result',
            onPressed:
                () {
              _showStudentDetails(
                result,
              );
            },
            icon:
                const Icon(
              Icons
                  .visibility_outlined,
            ),
          ),
        ),
      ],
    );
  }

  // =====================================================
  // STUDENT SUMMARY
  // =====================================================

  Widget _buildStudentSummary(
    StudentTermResult result,
  ) {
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
            const Color(
          0xFFF9FAFB,
        ),
        borderRadius:
            BorderRadius.circular(
          12,
        ),
      ),
      child:
          Wrap(
        spacing:
            22,
        runSpacing:
            10,
        children: [
          _DetailItem(
            label:
                'Student',
            value:
                result.studentName,
          ),

          _DetailItem(
            label:
                'Roll No',
            value:
                result.rollNo.isEmpty
                    ? '-'
                    : result.rollNo,
          ),

          _DetailItem(
            label:
                'Total',
            value:
                _numberText(
              result.totalMarks,
            ),
          ),

          _DetailItem(
            label:
                'Obtained',
            value:
                _numberText(
              result.obtainedMarks,
            ),
          ),

          _DetailItem(
            label:
                'Percentage',
            value:
                '${result.percentage.toStringAsFixed(2)}%',
          ),

          _DetailItem(
            label:
                'Grade',
            value:
                result.grade,
          ),

          _DetailItem(
            label:
                'Position',
            value:
                _examResultService
                    .positionText(
              result.position,
            ),
          ),

          _DetailItem(
            label:
                'Attendance',
            value:
                result.attendance.totalMarkedDays ==
                        0
                    ? '-'
                    : '${result.attendance.attendancePercentage.toStringAsFixed(1)}%',
          ),
        ],
      ),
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
            520,
        padding:
            const EdgeInsets.all(
          36,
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
                  .assessment_outlined,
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
              'Calculate Term Results',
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
              'Select a term, class and optional section, then click Calculate Results.',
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

  String _selectedTermName() {
    final id =
        selectedTermId;

    if (id == null) {
      return 'Term';
    }

    for (final term in terms) {
      if (_toInt(
            term['id'],
          ) ==
          id) {
        return term['term_name']
                ?.toString() ??
            'Term';
      }
    }

    return 'Term';
  }

  String _selectedClassName() {
    final id =
        selectedClassId;

    if (id == null) {
      return 'Class';
    }

    for (final item in classes) {
      if (_toInt(
            item['id'],
          ) ==
          id) {
        return item['class_name']
                ?.toString() ??
            'Class';
      }
    }

    return 'Class';
  }

  String _selectedSectionText() {
    final id =
        selectedSectionId;

    if (id == null) {
      return '';
    }

    for (final section in sections) {
      if (_toInt(
            section['id'],
          ) ==
          id) {
        final name =
            section['section_name']
                    ?.toString() ??
                '';

        if (name.isNotEmpty) {
          return ' • Section $name';
        }
      }
    }

    return '';
  }

  String _subjectObtainedText(
    StudentSubjectResult subject,
  ) {
    if (subject.examStatus ==
        'absent') {
      return 'Absent';
    }

    if (subject.examStatus ==
        'exempt') {
      return 'Exempt';
    }

    if (subject.obtainedMarks ==
        null) {
      return '-';
    }

    return _numberText(
      subject.obtainedMarks!,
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
      value?.toString() ??
          '',
    );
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
// SUMMARY CARD
// =====================================================

class _SummaryCard
    extends StatelessWidget {
  final double width;

  final String title;
  final String value;

  final IconData icon;

  const _SummaryCard({
    required this.width,
    required this.title,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return Container(
      width:
          width,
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
          13,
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
                11,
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
                        19,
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
// RESULT BADGE
// =====================================================

class _ResultBadge
    extends StatelessWidget {
  final String status;

  const _ResultBadge({
    required this.status,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    Color background;
    Color foreground;
    String text;

    switch (status) {
      case 'pass':
        background =
            const Color(
          0xFFF0FDF4,
        );

        foreground =
            const Color(
          0xFF15803D,
        );

        text =
            'Pass';

        break;

      case 'fail':
        background =
            const Color(
          0xFFFEF2F2,
        );

        foreground =
            const Color(
          0xFFB91C1C,
        );

        text =
            'Fail';

        break;

      default:
        background =
            const Color(
          0xFFFFF7ED,
        );

        foreground =
            const Color(
          0xFFC2410C,
        );

        text =
            'Incomplete';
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
        text,
        style:
            TextStyle(
          color:
              foreground,
          fontSize:
              11,
          fontWeight:
              FontWeight.w600,
        ),
      ),
    );
  }
}

// =====================================================
// SUBJECT STATUS BADGE
// =====================================================

class _SubjectStatusBadge
    extends StatelessWidget {
  final String status;

  const _SubjectStatusBadge({
    required this.status,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    String text;
    Color background;
    Color foreground;

    switch (status) {
      case 'present':
        text =
            'Present';

        background =
            const Color(
          0xFFF0FDF4,
        );

        foreground =
            const Color(
          0xFF15803D,
        );

        break;

      case 'absent':
        text =
            'Absent';

        background =
            const Color(
          0xFFFEF2F2,
        );

        foreground =
            const Color(
          0xFFB91C1C,
        );

        break;

      case 'exempt':
        text =
            'Exempt';

        background =
            const Color(
          0xFFEEF2FF,
        );

        foreground =
            const Color(
          0xFF4338CA,
        );

        break;

      default:
        text =
            'Missing';

        background =
            const Color(
          0xFFFFF7ED,
        );

        foreground =
            const Color(
          0xFFC2410C,
        );
    }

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
            background,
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
              foreground,
          fontSize:
              11,
          fontWeight:
              FontWeight.w600,
        ),
      ),
    );
  }
}

// =====================================================
// DETAIL ITEM
// =====================================================

class _DetailItem
    extends StatelessWidget {
  final String label;
  final String value;

  const _DetailItem({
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