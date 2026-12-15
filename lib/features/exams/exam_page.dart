import 'package:flutter/material.dart';
import '../../widgets/adaptive_row.dart';

import '../../services/exam_service.dart';

import 'exam_award_list_page.dart';
import 'exam_marks_page.dart';
import 'exam_result_page.dart';
import 'exam_schedule_page.dart';

class ExamPage extends StatefulWidget {
  const ExamPage({
    super.key,
  });

  @override
  State<ExamPage> createState() =>
      _ExamPageState();
}

class _ExamPageState
    extends State<ExamPage> {
  bool loading = true;

  int selectedTab = 0;

  int? selectedAcademicYearId;

  List<Map<String, Object?>>
      academicYears = [];

  List<Map<String, Object?>> terms = [];

  // =====================================================
  // EXAM NAVIGATION
  // =====================================================

  final List<_ExamTab> tabs = const [
    _ExamTab(
      title: 'Exam Setup',
      icon: Icons.settings_outlined,
    ),
    _ExamTab(
      title: 'Exam Schedule',
      icon: Icons.calendar_month_outlined,
    ),
    _ExamTab(
      title: 'Marks Entry',
      icon: Icons.edit_note_outlined,
    ),
    _ExamTab(
      title: 'Term Results',
      icon: Icons.assessment_outlined,
    ),
    _ExamTab(
      title: 'Award List',
      icon: Icons.emoji_events_outlined,
    ),
    _ExamTab(
      title: 'Annual Result',
      icon: Icons.workspace_premium_outlined,
    ),
  ];

  @override
  void initState() {
    super.initState();

    _initialize();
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

      final years =
          await ExamService.instance
              .getAcademicYears();

      academicYears = years;

      final activeYear =
          await ExamService.instance
              .getActiveAcademicYear();

      selectedAcademicYearId =
          _toInt(
        activeYear?['id'],
      );

      if (selectedAcademicYearId == null &&
          academicYears.isNotEmpty) {
        selectedAcademicYearId =
            _toInt(
          academicYears.first['id'],
        );
      }

      if (selectedAcademicYearId != null) {
        await ExamService.instance
            .ensureThreeTerms(
          academicYearId:
              selectedAcademicYearId!,
        );

        await _loadTerms();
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
        'Could not load Exams: $e',
      );
    }
  }

  // =====================================================
  // LOAD TERMS
  // =====================================================

  Future<void> _loadTerms() async {
    final academicYearId =
        selectedAcademicYearId;

    if (academicYearId == null) {
      terms = [];
      return;
    }

    final result =
        await ExamService.instance
            .getTerms(
      academicYearId:
          academicYearId,
    );

    terms = result;

    if (mounted) {
      setState(() {});
    }
  }

  // =====================================================
  // ACADEMIC YEAR CHANGE
  // =====================================================

  Future<void> _onAcademicYearChanged(
    int? value,
  ) async {
    if (value == null) {
      return;
    }

    setState(() {
      selectedAcademicYearId = value;
      terms = [];
      loading = true;
    });

    try {
      await ExamService.instance
          .ensureThreeTerms(
        academicYearId:
            value,
      );

      await _loadTerms();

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
        'Could not change academic year: $e',
      );
    }
  }

  // =====================================================
  // BUILD
  // =====================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    return Container(
      color:
          const Color(
        0xFFF5F7FB,
      ),
      child:
          Column(
        children: [
          _buildHeader(),

          _buildNavigation(),

          Expanded(
            child:
                loading
                    ? const Center(
                        child:
                            CircularProgressIndicator(),
                      )
                    : _buildSelectedPage(),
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
        24,
        18,
        24,
        16,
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
      child: AdaptiveRow(
        children: [
          const Expanded(
            child:
                Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  'Examinations',
                  style:
                      TextStyle(
                    fontSize:
                        24,
                    fontWeight:
                        FontWeight.bold,
                  ),
                ),

                SizedBox(
                  height:
                      4,
                ),

                Text(
                  'Manage term exams, marks, results, award lists and annual performance.',
                  style:
                      TextStyle(
                    color:
                        Colors.grey,
                  ),
                ),
              ],
            ),
          ),

          if (academicYears.isNotEmpty)
            SizedBox(
              width:
                  230,
              child:
                  DropdownButtonFormField<
                      int>(
                key:
                    ValueKey(
                  'exam-academic-year-$selectedAcademicYearId',
                ),
                initialValue:
                    selectedAcademicYearId,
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
                items:
                    academicYears.map(
                  (
                    year,
                  ) {
                    return DropdownMenuItem<
                        int>(
                      value:
                          _toInt(
                        year['id'],
                      ),
                      child:
                          Text(
                        year['academic_year']
                                ?.toString() ??
                            '',
                      ),
                    );
                  },
                ).toList(),
                onChanged:
                    _onAcademicYearChanged,
              ),
            ),
        ],
      ),
    );
  }

  // =====================================================
  // INTERNAL NAVIGATION
  // =====================================================

  Widget _buildNavigation() {
    return Container(
      width:
          double.infinity,
      color:
          Colors.white,
      padding:
          const EdgeInsets.fromLTRB(
        20,
        8,
        20,
        8,
      ),
      child:
          SingleChildScrollView(
        scrollDirection:
            Axis.horizontal,
        child:
            Row(
          children:
              List.generate(
            tabs.length,
            (
              index,
            ) {
              final tab =
                  tabs[index];

              final selected =
                  selectedTab ==
                      index;

              return Padding(
                padding:
                    const EdgeInsets.only(
                  right:
                      8,
                ),
                child:
                    InkWell(
                  borderRadius:
                      BorderRadius.circular(
                    10,
                  ),
                  onTap:
                      () {
                    setState(() {
                      selectedTab =
                          index;
                    });
                  },
                  child:
                      Container(
                    padding:
                        const EdgeInsets.symmetric(
                      horizontal:
                          15,
                      vertical:
                          10,
                    ),
                    decoration:
                        BoxDecoration(
                      color:
                          selected
                              ? const Color(
                                  0xFFEEF2FF,
                                )
                              : Colors
                                  .transparent,
                      borderRadius:
                          BorderRadius.circular(
                        10,
                      ),
                    ),
                    child:
                        Row(
                      children: [
                        Icon(
                          tab.icon,
                          size:
                              19,
                          color:
                              selected
                                  ? const Color(
                                      0xFF4F46E5,
                                    )
                                  : Colors
                                      .grey,
                        ),

                        const SizedBox(
                          width:
                              7,
                        ),

                        Text(
                          tab.title,
                          style:
                              TextStyle(
                            fontWeight:
                                selected
                                    ? FontWeight
                                        .w600
                                    : FontWeight
                                        .normal,
                            color:
                                selected
                                    ? const Color(
                                        0xFF4F46E5,
                                      )
                                    : const Color(
                                        0xFF374151,
                                      ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  // =====================================================
  // SELECTED PAGE
  // =====================================================

  Widget _buildSelectedPage() {
    switch (selectedTab) {
      case 0:
        return _buildExamSetup();

      case 1:
        return ExamSchedulePage(
          academicYearId:
              selectedAcademicYearId,
        );

      case 2:
        return ExamMarksPage(
          academicYearId:
              selectedAcademicYearId,
        );

      case 3:
        return ExamResultPage(
          academicYearId:
              selectedAcademicYearId,
        );

      case 4:
        return ExamAwardListPage(
          academicYearId:
              selectedAcademicYearId,
        );

      case 5:
        return const _ComingSoonPage(
          title:
              'Annual Result',
          description:
              'Combine the 1st, 2nd and 3rd term results using the configured annual weights.',
          icon:
              Icons.workspace_premium_outlined,
        );

      default:
        return _buildExamSetup();
    }
  }

  // =====================================================
  // EXAM SETUP
  // =====================================================

  Widget _buildExamSetup() {
    if (selectedAcademicYearId == null) {
      return const Center(
        child:
            Text(
          'No academic year is available.',
        ),
      );
    }

    return SingleChildScrollView(
      padding:
          const EdgeInsets.all(
        22,
      ),
      child:
          Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          _buildAnnualWeightSummary(),

          const SizedBox(
            height:
                18,
          ),

          if (terms.isEmpty)
            _buildNoTerms()
          else
            ...terms.map(
              (
                term,
              ) {
                return Padding(
                  padding:
                      const EdgeInsets.only(
                    bottom:
                        14,
                  ),
                  child:
                      _buildTermCard(
                    term,
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  // =====================================================
  // ANNUAL WEIGHT SUMMARY
  // =====================================================

  Widget _buildAnnualWeightSummary() {
    double totalWeight = 0;

    for (final term in terms) {
      totalWeight +=
          _toDouble(
        term['annual_weight'],
      );
    }

    final valid =
        (totalWeight - 100).abs() <
            0.01;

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
      child:
          Row(
        children: [
          CircleAvatar(
            backgroundColor:
                valid
                    ? const Color(
                        0xFFF0FDF4,
                      )
                    : const Color(
                        0xFFFFF7ED,
                      ),
            child:
                Icon(
              valid
                  ? Icons
                      .check_circle_outline
                  : Icons
                      .warning_amber_outlined,
              color:
                  valid
                      ? const Color(
                          0xFF15803D,
                        )
                      : const Color(
                          0xFFC2410C,
                        ),
            ),
          ),

          const SizedBox(
            width:
                14,
          ),

          Expanded(
            child:
                Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                const Text(
                  'Annual Result Weighting',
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
                      3,
                ),

                Text(
                  valid
                      ? 'The three term weights total 100%. Annual result calculation is valid.'
                      : 'The three term weights must total exactly 100%.',
                  style:
                      TextStyle(
                    color:
                        valid
                            ? const Color(
                                0xFF15803D,
                              )
                            : const Color(
                                0xFFC2410C,
                              ),
                  ),
                ),
              ],
            ),
          ),

          Container(
            padding:
                const EdgeInsets.symmetric(
              horizontal:
                  14,
              vertical:
                  8,
            ),
            decoration:
                BoxDecoration(
              color:
                  const Color(
                0xFFF3F4F6,
              ),
              borderRadius:
                  BorderRadius.circular(
                10,
              ),
            ),
            child:
                Text(
              '${totalWeight.toStringAsFixed(2)}%',
              style:
                  const TextStyle(
                fontWeight:
                    FontWeight.bold,
                fontSize:
                    16,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // TERM CARD
  // =====================================================

  Widget _buildTermCard(
    Map<String, Object?> term,
  ) {
    final termId =
        _toInt(
      term['id'],
    );

    final termName =
        term['term_name']
                ?.toString() ??
            'Term';

    final startDate =
        term['start_date']
                ?.toString() ??
            '';

    final endDate =
        term['end_date']
                ?.toString() ??
            '';

    final weight =
        _toDouble(
      term['annual_weight'],
    );

    final marksLocked =
        _toInt(
              term['marks_locked'],
            ) ==
            1;

    final finalized =
        _toInt(
              term['result_finalized'],
            ) ==
            1;

    final status =
        term['status']
                ?.toString() ??
            'draft';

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
      child:
          Column(
        children: [
          AdaptiveRow(
            children: [
              Container(
                width:
                    48,
                height:
                    48,
                decoration:
                    BoxDecoration(
                  color:
                      const Color(
                    0xFFEEF2FF,
                  ),
                  borderRadius:
                      BorderRadius.circular(
                    12,
                  ),
                ),
                child:
                    const Icon(
                  Icons
                      .assignment_outlined,
                  color:
                      Color(
                    0xFF4F46E5,
                  ),
                ),
              ),

              const SizedBox(
                width:
                    14,
              ),

              Expanded(
                child:
                    Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    AdaptiveRow(
                      children: [
                        Text(
                          termName,
                          style:
                              const TextStyle(
                            fontSize:
                                18,
                            fontWeight:
                                FontWeight.bold,
                          ),
                        ),

                        const SizedBox(
                          width:
                              10,
                        ),

                        _TermStatusBadge(
                          status:
                              status,
                        ),
                      ],
                    ),

                    const SizedBox(
                      height:
                          4,
                    ),

                    Text(
                      startDate.isEmpty &&
                              endDate.isEmpty
                          ? 'Exam dates not configured'
                          : '${_displayDate(startDate)}  →  ${_displayDate(endDate)}',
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
                    termId ==
                            null
                        ? null
                        : () {
                            _editTerm(
                              term,
                            );
                          },
                icon:
                    const Icon(
                  Icons
                      .edit_outlined,
                ),
                label:
                    const Text(
                  'Edit',
                ),
              ),
            ],
          ),

          const SizedBox(
            height:
                18,
          ),

          const Divider(),

          const SizedBox(
            height:
                8,
          ),

          Wrap(
            spacing:
                12,
            runSpacing:
                12,
            children: [
              _InfoBox(
                title:
                    'Annual Weight',
                value:
                    '${weight.toStringAsFixed(2)}%',
                icon:
                    Icons
                        .percent_outlined,
              ),

              _InfoBox(
                title:
                    'Marks Entry',
                value:
                    marksLocked
                        ? 'Locked'
                        : 'Open',
                icon:
                    marksLocked
                        ? Icons
                            .lock_outline
                        : Icons
                            .lock_open_outlined,
              ),

              _InfoBox(
                title:
                    'Term Result',
                value:
                    finalized
                        ? 'Finalized'
                        : 'Open',
                icon:
                    finalized
                        ? Icons
                            .verified_outlined
                        : Icons
                            .pending_actions_outlined,
              ),
            ],
          ),

          const SizedBox(
            height:
                16,
          ),

          AdaptiveRow(
            children: [
              OutlinedButton.icon(
                onPressed:
                    termId ==
                            null
                        ? null
                        : () {
                            _toggleMarksLock(
                              termId:
                                  termId,
                              currentlyLocked:
                                  marksLocked,
                            );
                          },
                icon:
                    Icon(
                  marksLocked
                      ? Icons
                          .lock_open_outlined
                      : Icons
                          .lock_outline,
                ),
                label:
                    Text(
                  marksLocked
                      ? 'Unlock Marks'
                      : 'Lock Marks',
                ),
              ),

              const SizedBox(
                width:
                    10,
              ),

              FilledButton.icon(
                onPressed:
                    termId ==
                            null
                        ? null
                        : () {
                            _toggleFinalized(
                              termId:
                                  termId,
                              currentlyFinalized:
                                  finalized,
                            );
                          },
                icon:
                    Icon(
                  finalized
                      ? Icons
                          .restart_alt_outlined
                      : Icons
                          .verified_outlined,
                ),
                label:
                    Text(
                  finalized
                      ? 'Reopen Result'
                      : 'Finalize Result',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // =====================================================
  // EDIT TERM
  // =====================================================

  Future<void> _editTerm(
    Map<String, Object?> term,
  ) async {
    final termId =
        _toInt(
      term['id'],
    );

    if (termId == null) {
      return;
    }

    DateTime? startDate =
        _parseDate(
      term['start_date'],
    );

    DateTime? endDate =
        _parseDate(
      term['end_date'],
    );

    final weightController =
        TextEditingController(
      text:
          _toDouble(
        term['annual_weight'],
      ).toStringAsFixed(
        2,
      ),
    );

    String status =
        term['status']
                ?.toString() ??
            'draft';

    final result =
        await showDialog<
            _TermEditResult>(
      context:
          context,
      builder:
          (
            dialogContext,
          ) {
        return StatefulBuilder(
          builder:
              (
                context,
                setDialogState,
              ) {
            Future<void>
                pickStartDate() async {
              final picked =
                  await showDatePicker(
                context:
                    context,
                initialDate:
                    startDate ??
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

              if (picked !=
                  null) {
                setDialogState(
                  () {
                    startDate =
                        picked;
                  },
                );
              }
            }

            Future<void>
                pickEndDate() async {
              final picked =
                  await showDatePicker(
                context:
                    context,
                initialDate:
                    endDate ??
                        startDate ??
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

              if (picked !=
                  null) {
                setDialogState(
                  () {
                    endDate =
                        picked;
                  },
                );
              }
            }

            return AlertDialog(
              title:
                  Text(
                'Edit ${term['term_name'] ?? 'Term'}',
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
                    Row(
                      children: [
                        Expanded(
                          child:
                              InkWell(
                            onTap:
                                pickStartDate,
                            child:
                                InputDecorator(
                              decoration:
                                  const InputDecoration(
                                labelText:
                                    'Start Date',
                                prefixIcon:
                                    Icon(
                                  Icons
                                      .calendar_month_outlined,
                                ),
                              ),
                              child:
                                  Text(
                                startDate ==
                                        null
                                    ? 'Select Date'
                                    : _displayDate(
                                        startDate!
                                            .toIso8601String(),
                                      ),
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(
                          width:
                              12,
                        ),

                        Expanded(
                          child:
                              InkWell(
                            onTap:
                                pickEndDate,
                            child:
                                InputDecorator(
                              decoration:
                                  const InputDecoration(
                                labelText:
                                    'End Date',
                                prefixIcon:
                                    Icon(
                                  Icons
                                      .event_outlined,
                                ),
                              ),
                              child:
                                  Text(
                                endDate ==
                                        null
                                    ? 'Select Date'
                                    : _displayDate(
                                        endDate!
                                            .toIso8601String(),
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(
                      height:
                          14,
                    ),

                    TextField(
                      controller:
                          weightController,
                      keyboardType:
                          const TextInputType
                              .numberWithOptions(
                        decimal:
                            true,
                      ),
                      decoration:
                          const InputDecoration(
                        labelText:
                            'Annual Weight %',
                        prefixIcon:
                            Icon(
                          Icons
                              .percent_outlined,
                        ),
                      ),
                    ),

                    const SizedBox(
                      height:
                          14,
                    ),

                    DropdownButtonFormField<
                        String>(
                      initialValue:
                          status,
                      decoration:
                          const InputDecoration(
                        labelText:
                            'Term Status',
                      ),
                      items:
                          const [
                        DropdownMenuItem(
                          value:
                              'draft',
                          child:
                              Text(
                            'Draft',
                          ),
                        ),
                        DropdownMenuItem(
                          value:
                              'active',
                          child:
                              Text(
                            'Active',
                          ),
                        ),
                        DropdownMenuItem(
                          value:
                              'completed',
                          child:
                              Text(
                            'Completed',
                          ),
                        ),
                      ],
                      onChanged:
                          (
                            value,
                          ) {
                        if (value ==
                            null) {
                          return;
                        }

                        setDialogState(
                          () {
                            status =
                                value;
                          },
                        );
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed:
                      () {
                    Navigator.pop(
                      dialogContext,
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
                    final weight =
                        double.tryParse(
                      weightController
                          .text
                          .trim(),
                    );

                    if (weight ==
                            null ||
                        weight <
                            0 ||
                        weight >
                            100) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(
                        const SnackBar(
                          content:
                              Text(
                            'Enter a valid annual weight between 0 and 100.',
                          ),
                        ),
                      );

                      return;
                    }

                    if (startDate != null &&
                        endDate != null &&
                        endDate!.isBefore(
                          startDate!,
                        )) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(
                        const SnackBar(
                          content:
                              Text(
                            'End date cannot be before start date.',
                          ),
                        ),
                      );

                      return;
                    }

                    Navigator.pop(
                      dialogContext,
                      _TermEditResult(
                        startDate:
                            startDate,
                        endDate:
                            endDate,
                        annualWeight:
                            weight,
                        status:
                            status,
                      ),
                    );
                  },
                  child:
                      const Text(
                    'Save',
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    weightController.dispose();

    if (result == null) {
      return;
    }

    try {
      await ExamService.instance
          .updateTerm(
        termId:
            termId,
        startDate:
            result.startDate,
        endDate:
            result.endDate,
        status:
            result.status,
        annualWeight:
            result.annualWeight,
      );

      await _loadTerms();

      if (!mounted) {
        return;
      }

      _showMessage(
        'Term updated successfully.',
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      _showMessage(
        e.toString().replaceFirst(
              'Exception: ',
              '',
            ),
      );
    }
  }

  // =====================================================
  // LOCK / UNLOCK MARKS
  // =====================================================

  Future<void> _toggleMarksLock({
    required int termId,
    required bool currentlyLocked,
  }) async {
    final confirmed =
        await showDialog<bool>(
      context:
          context,
      builder:
          (
            dialogContext,
          ) {
        return AlertDialog(
          title:
              Text(
            currentlyLocked
                ? 'Unlock Marks'
                : 'Lock Marks',
          ),
          content:
              Text(
            currentlyLocked
                ? 'Allow marks to be edited again for this term?'
                : 'Lock marks entry for this term? Marks cannot be edited while locked.',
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
                  Text(
                currentlyLocked
                    ? 'Unlock'
                    : 'Lock',
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    try {
      await ExamService.instance
          .setMarksLocked(
        termId:
            termId,
        locked:
            !currentlyLocked,
      );

      await _loadTerms();

      if (!mounted) {
        return;
      }

      _showMessage(
        currentlyLocked
            ? 'Marks entry unlocked.'
            : 'Marks entry locked.',
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      _showMessage(
        'Could not update marks lock: $e',
      );
    }
  }

  // =====================================================
  // FINALIZE / REOPEN RESULT
  // =====================================================

  Future<void> _toggleFinalized({
    required int termId,
    required bool currentlyFinalized,
  }) async {
    final confirmed =
        await showDialog<bool>(
      context:
          context,
      builder:
          (
            dialogContext,
          ) {
        return AlertDialog(
          title:
              Text(
            currentlyFinalized
                ? 'Reopen Term Result'
                : 'Finalize Term Result',
          ),
          content:
              Text(
            currentlyFinalized
                ? 'Reopen this term result for changes?'
                : 'Finalize this term result? Marks entry should be complete before finalizing.',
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
                  Text(
                currentlyFinalized
                    ? 'Reopen'
                    : 'Finalize',
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    try {
      await ExamService.instance
          .setResultFinalized(
        termId:
            termId,
        finalized:
            !currentlyFinalized,
      );

      await _loadTerms();

      if (!mounted) {
        return;
      }

      _showMessage(
        currentlyFinalized
            ? 'Term result reopened.'
            : 'Term result finalized.',
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      _showMessage(
        'Could not update term result: $e',
      );
    }
  }

  // =====================================================
  // NO TERMS
  // =====================================================

  Widget _buildNoTerms() {
    return Container(
      width:
          double.infinity,
      padding:
          const EdgeInsets.all(
        40,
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
            Icons.assignment_outlined,
            size:
                52,
            color:
                Colors.grey,
          ),

          SizedBox(
            height:
                12,
          ),

          Text(
            'No exam terms available.',
            style:
                TextStyle(
              fontSize:
                  17,
              fontWeight:
                  FontWeight.bold,
            ),
          ),
        ],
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

  DateTime? _parseDate(
    Object? value,
  ) {
    final text =
        value?.toString().trim() ??
            '';

    if (text.isEmpty) {
      return null;
    }

    return DateTime.tryParse(
      text,
    );
  }

  String _displayDate(
    Object? value,
  ) {
    final text =
        value?.toString().trim() ??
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
// EXAM TAB MODEL
// =====================================================

class _ExamTab {
  final String title;
  final IconData icon;

  const _ExamTab({
    required this.title,
    required this.icon,
  });
}

// =====================================================
// TERM EDIT RESULT
// =====================================================

class _TermEditResult {
  final DateTime? startDate;
  final DateTime? endDate;

  final double annualWeight;

  final String status;

  const _TermEditResult({
    required this.startDate,
    required this.endDate,
    required this.annualWeight,
    required this.status,
  });
}

// =====================================================
// INFO BOX
// =====================================================

class _InfoBox
    extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;

  const _InfoBox({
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
          190,
      padding:
          const EdgeInsets.all(
        13,
      ),
      decoration:
          BoxDecoration(
        color:
            const Color(
          0xFFF9FAFB,
        ),
        borderRadius:
            BorderRadius.circular(
          10,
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
          Icon(
            icon,
            size:
                21,
            color:
                const Color(
              0xFF4F46E5,
            ),
          ),

          const SizedBox(
            width:
                10,
          ),

          Expanded(
            child:
                Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style:
                      const TextStyle(
                    fontSize:
                        11,
                    color:
                        Colors.grey,
                  ),
                ),

                const SizedBox(
                  height:
                      2,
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
            ),
          ),
        ],
      ),
    );
  }
}

// =====================================================
// TERM STATUS BADGE
// =====================================================

class _TermStatusBadge
    extends StatelessWidget {
  final String status;

  const _TermStatusBadge({
    required this.status,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    Color background;
    Color foreground;

    switch (status) {
      case 'active':
        background =
            const Color(
          0xFFF0FDF4,
        );

        foreground =
            const Color(
          0xFF15803D,
        );

        break;

      case 'completed':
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
        background =
            const Color(
          0xFFF3F4F6,
        );

        foreground =
            const Color(
          0xFF4B5563,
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
        status.isEmpty
            ? 'Draft'
            : '${status[0].toUpperCase()}'
                '${status.substring(1)}',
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
// COMING SOON PAGE
// =====================================================

class _ComingSoonPage
    extends StatelessWidget {
  final String title;
  final String description;
  final IconData icon;

  const _ComingSoonPage({
    required this.title,
    required this.description,
    required this.icon,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return Center(
      child:
          Container(
        width:
            520,
        padding:
            const EdgeInsets.all(
          36,
        ),
        margin:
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
            Column(
          mainAxisSize:
              MainAxisSize.min,
          children: [
            Container(
              width:
                  68,
              height:
                  68,
              decoration:
                  BoxDecoration(
                color:
                    const Color(
                  0xFFEEF2FF,
                ),
                borderRadius:
                    BorderRadius.circular(
                  18,
                ),
              ),
              child:
                  Icon(
                icon,
                size:
                    34,
                color:
                    const Color(
                  0xFF4F46E5,
                ),
              ),
            ),

            const SizedBox(
              height:
                  18,
            ),

            Text(
              title,
              style:
                  const TextStyle(
                fontSize:
                    21,
                fontWeight:
                    FontWeight.bold,
              ),
            ),

            const SizedBox(
              height:
                  8,
            ),

            Text(
              description,
              textAlign:
                  TextAlign.center,
              style:
                  const TextStyle(
                color:
                    Colors.grey,
                height:
                    1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}