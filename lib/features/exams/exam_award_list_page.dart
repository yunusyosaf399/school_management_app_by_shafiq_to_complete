import 'package:flutter/material.dart';
import '../../widgets/adaptive_row.dart';

import '../../services/exam_award_list_pdf_service.dart';
import '../../services/exam_result_service.dart';
import '../../services/exam_service.dart';

class ExamAwardListPage extends StatefulWidget {
  final int? academicYearId;

  const ExamAwardListPage({
    super.key,
    this.academicYearId,
  });

  @override
  State<ExamAwardListPage> createState() =>
      _ExamAwardListPageState();
}

class _ExamAwardListPageState
    extends State<ExamAwardListPage> {
  final _examService = ExamService.instance;
  final _examResultService = ExamResultService.instance;
  bool loading = true;
  bool loadingResults = false;
  bool savingPdf = false;
  bool printingPdf = false;

  int? selectedAcademicYearId;
  int? selectedTermId;
  int? selectedClassId;
  int? selectedSectionId;

  String academicYearText = '';

  List<Map<String, Object?>> terms = [];
  List<Map<String, Object?>> classes = [];
  List<Map<String, Object?>> sections = [];

  List<StudentTermResult> results = [];

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  @override
  void didUpdateWidget(
    covariant ExamAwardListPage oldWidget,
  ) {
    super.didUpdateWidget(oldWidget);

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
        'Could not load Award List: $e',
      );
    }
  }

  // =====================================================
  // ACADEMIC YEAR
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

    sections =
        await _examResultService
            .getSectionsForClass(
      classId,
    );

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
  // LOAD AWARD LIST
  // =====================================================

  Future<void> _loadAwardList() async {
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

    setState(() {
      loadingResults = true;
      results = [];
    });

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

      loadedResults.sort(
        (
          a,
          b,
        ) {
          final aPosition =
              a.position ?? 999999;

          final bPosition =
              b.position ?? 999999;

          final positionCompare =
              aPosition.compareTo(
            bPosition,
          );

          if (positionCompare != 0) {
            return positionCompare;
          }

          return b.percentage.compareTo(
            a.percentage,
          );
        },
      );

      if (!mounted) {
        return;
      }

      setState(() {
        results = loadedResults;
        loadingResults = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        loadingResults = false;
        results = [];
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
  // SAVE PDF
  // =====================================================

  Future<void> _savePdf() async {
    if (results.isEmpty) {
      _showMessage(
        'Generate the Award List first.',
      );
      return;
    }

    if (savingPdf) {
      return;
    }

    setState(() {
      savingPdf = true;
    });

    try {
      final path =
          await ExamAwardListPdfService
              .instance
              .saveAwardListPdf(
        academicYear:
            academicYearText,
        termName:
            _selectedTermName(),
        className:
            _selectedClassName(),
        sectionName:
            _selectedSectionName(),
        results:
            results,
      );

      if (!mounted) {
        return;
      }

      _showMessage(
        'Award List PDF saved successfully.\n$path',
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      _showMessage(
        'Could not save Award List PDF: $e',
      );
    } finally {
      if (mounted) {
        setState(() {
          savingPdf = false;
        });
      }
    }
  }

  // =====================================================
  // PRINT PDF
  // =====================================================

  Future<void> _printPdf() async {
    if (results.isEmpty) {
      _showMessage(
        'Generate the Award List first.',
      );
      return;
    }

    if (printingPdf) {
      return;
    }

    setState(() {
      printingPdf = true;
    });

    try {
      await ExamAwardListPdfService
          .instance
          .printAwardListPdf(
        academicYear:
            academicYearText,
        termName:
            _selectedTermName(),
        className:
            _selectedClassName(),
        sectionName:
            _selectedSectionName(),
        results:
            results,
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      _showMessage(
        'Could not print Award List: $e',
      );
    } finally {
      if (mounted) {
        setState(() {
          printingPdf = false;
        });
      }
    }
  }

  // =====================================================
  // FILTER CHANGES
  // =====================================================

  void _onTermChanged(
    int? value,
  ) {
    setState(() {
      selectedTermId = value;
      results = [];
    });
  }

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
    });

    await _loadSections();
  }

  void _onSectionChanged(
    int? value,
  ) {
    setState(() {
      selectedSectionId = value;
      results = [];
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

    if (MediaQuery.sizeOf(context).width < 900) {
      return ListView(padding: const EdgeInsets.all(12), children: [
        _buildHeader(), const SizedBox(height: 8), _buildFilters(), const SizedBox(height: 8),
        if (results.isNotEmpty) _buildTopThree(), const SizedBox(height: 8),
        SizedBox(height: 520, child: loadingResults ? const Center(child: CircularProgressIndicator()) : results.isEmpty ? _buildEmptyState() : _buildAwardTable()),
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
                  'Award List',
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
                  'View student positions and class ranking separately for each term.',
                  style:
                      TextStyle(
                    color:
                        Colors.grey,
                  ),
                ),
              ],
            ),
          ),

          if (results.isNotEmpty) ...[
            OutlinedButton.icon(
              onPressed:
                  savingPdf
                      ? null
                      : _savePdf,
              icon:
                  savingPdf
                      ? const SizedBox(
                          width:
                              18,
                          height:
                              18,
                          child:
                              CircularProgressIndicator(
                            strokeWidth:
                                2,
                          ),
                        )
                      : const Icon(
                          Icons
                              .download_outlined,
                        ),
              label:
                  Text(
                savingPdf
                    ? 'Saving...'
                    : 'Save PDF',
              ),
            ),

            const SizedBox(
              width:
                  10,
            ),

            FilledButton.icon(
              onPressed:
                  printingPdf
                      ? null
                      : _printPdf,
              icon:
                  printingPdf
                      ? const SizedBox(
                          width:
                              18,
                          height:
                              18,
                          child:
                              CircularProgressIndicator(
                            strokeWidth:
                                2,
                          ),
                        )
                      : const Icon(
                          Icons.print_outlined,
                        ),
              label:
                  Text(
                printingPdf
                    ? 'Opening...'
                    : 'Print',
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

              if (results.isNotEmpty) ...[
                const SizedBox(
                  height:
                      14,
                ),
                _buildTopThree(),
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
                      : _buildAwardTable(),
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
                'award-term-$selectedTermId',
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
                'award-class-$selectedClassId',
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
                'award-section-$selectedClassId-$selectedSectionId',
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
                      : _loadAwardList,
              icon:
                  const Icon(
                Icons
                    .emoji_events_outlined,
              ),
              label:
                  const Text(
                'Generate Award List',
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // TOP THREE
  // =====================================================

  Widget _buildTopThree() {
    final topThree =
        results
            .where(
              (
                item,
              ) =>
                  item.position != null &&
                  item.position! <= 3,
            )
            .toList();

    if (topThree.isEmpty) {
      return const SizedBox.shrink();
    }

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
          Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          const Text(
            'Top Positions',
            style:
                TextStyle(
              fontSize:
                  16,
              fontWeight:
                  FontWeight.bold,
            ),
          ),

          const SizedBox(
            height:
                12,
          ),

          Wrap(
            spacing:
                12,
            runSpacing:
                12,
            children:
                topThree.map(
              (
                result,
              ) {
                return _PositionCard(
                  result:
                      result,
                  positionText:
                      _examResultService
                          .positionText(
                    result.position,
                  ),
                );
              },
            ).toList(),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // AWARD TABLE
  // =====================================================

  Widget _buildAwardTable() {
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
                      62,
                  dataRowMaxHeight:
                      74,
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
                      label:
                          Text(
                        'Father Name',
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
                  ],
                  rows:
                      results.map(
                    (
                      result,
                    ) {
                      return _buildAwardRow(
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
  // AWARD ROW
  // =====================================================

  DataRow _buildAwardRow(
    StudentTermResult result,
  ) {
    return DataRow(
      cells: [
        DataCell(
          Row(
            mainAxisSize:
                MainAxisSize.min,
            children: [
              if (result.position != null &&
                  result.position! <= 3)
                Padding(
                  padding:
                      const EdgeInsets.only(
                    right:
                        6,
                  ),
                  child:
                      Icon(
                    Icons
                        .emoji_events,
                    size:
                        18,
                    color:
                        _positionColor(
                      result.position!,
                    ),
                  ),
                ),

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
            ],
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
                180,
            child:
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
          ),
        ),

        DataCell(
          SizedBox(
            width:
                170,
            child:
                Text(
              result.fatherName.isEmpty
                  ? '-'
                  : result.fatherName,
              maxLines:
                  1,
              overflow:
                  TextOverflow.ellipsis,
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
                  .emoji_events_outlined,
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
              'Generate Award List',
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
              'Select a term, class and optional section, then click Generate Award List.',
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

  String _selectedSectionName() {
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
        return section['section_name']
                ?.toString() ??
            '';
      }
    }

    return '';
  }

  String _selectedSectionText() {
    final name =
        _selectedSectionName();

    if (name.trim().isEmpty) {
      return '';
    }

    return ' • Section $name';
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

  Color _positionColor(
    int position,
  ) {
    switch (position) {
      case 1:
        return const Color(
          0xFFD4A017,
        );

      case 2:
        return const Color(
          0xFF9CA3AF,
        );

      case 3:
        return const Color(
          0xFFB87333,
        );

      default:
        return Colors.grey;
    }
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
// POSITION CARD
// =====================================================

class _PositionCard
    extends StatelessWidget {
  final StudentTermResult result;
  final String positionText;

  const _PositionCard({
    required this.result,
    required this.positionText,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    final position =
        result.position ?? 0;

    Color accent;

    switch (position) {
      case 1:
        accent =
            const Color(
          0xFFD4A017,
        );
        break;

      case 2:
        accent =
            const Color(
          0xFF9CA3AF,
        );
        break;

      case 3:
        accent =
            const Color(
          0xFFB87333,
        );
        break;

      default:
        accent =
            const Color(
          0xFF4F46E5,
        );
    }

    return Container(
      width:
          250,
      padding:
          const EdgeInsets.all(
        14,
      ),
      decoration:
          BoxDecoration(
        borderRadius:
            BorderRadius.circular(
          12,
        ),
        border:
            Border.all(
          color:
              accent.withValues(
            alpha:
                0.5,
          ),
        ),
      ),
      child:
          Row(
        children: [
          CircleAvatar(
            backgroundColor:
                accent.withValues(
              alpha:
                  0.12,
            ),
            child:
                Icon(
              Icons
                  .emoji_events,
              color:
                  accent,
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
                  positionText,
                  style:
                      TextStyle(
                    color:
                        accent,
                    fontWeight:
                        FontWeight.bold,
                  ),
                ),

                const SizedBox(
                  height:
                      3,
                ),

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

                Text(
                  '${result.percentage.toStringAsFixed(2)}%',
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