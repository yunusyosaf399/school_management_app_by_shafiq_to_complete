import 'package:flutter/material.dart';
import '../../widgets/adaptive_row.dart';

import '../../database/app_database.dart';
import '../../services/class_student_pdf_service.dart';

class ClassesPage extends StatefulWidget {
  const ClassesPage({
    super.key,
  });

  @override
  State<ClassesPage> createState() =>
      _ClassesPageState();
}

class _ClassesPageState extends State<ClassesPage> {
  final _workspace = AppDatabase.instance;
  final searchController =
      TextEditingController();

  List<Map<String, Object?>> classes = [];

  bool isLoading = true;
  bool creatingStudentSheet = false;

  @override
  void initState() {
    super.initState();

    loadClasses();
  }

  @override
  void dispose() {
    searchController.dispose();

    super.dispose();
  }

  // =====================================================
  // LOAD CLASSES
  // =====================================================

  Future<void> loadClasses() async {
    if (mounted) {
      setState(() {
        isLoading = true;
      });
    }

    try {
      final result =
          await _workspace
              .getClasses(
        search:
            searchController.text,
      );

      if (!mounted) return;

      setState(() {
        classes = result;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      _showMessage(
        'Failed to load classes: $e',
      );
    }
  }

  // =====================================================
  // GET SECTION NAMES
  // =====================================================

  Future<List<String>> getSectionNames(
    int classId,
  ) async {
    final sections =
        await _workspace
            .getSectionsForClass(
      classId,
    );

    return sections
        .map(
          (item) =>
              item['section_name']
                  ?.toString() ??
              '',
        )
        .where(
          (name) =>
              name.isNotEmpty,
        )
        .toList();
  }

  // =====================================================
  // ADD CLASS
  // =====================================================

  Future<void> addClass() async {
    final result =
        await showDialog<
            _ClassFormResult>(
      context: context,
      barrierDismissible: false,
      builder: (
        context,
      ) {
        return const ClassFormDialog();
      },
    );

    if (result == null) {
      return;
    }

    try {
      await _workspace
          .addClass(
        className:
            result.className,
        sections:
            result.sections,
      );

      if (!mounted) return;

      _showMessage(
        'Class added successfully.',
      );

      await loadClasses();
    } catch (e) {
      if (!mounted) return;

      String message =
          'Failed to add class.';

      if (e
          .toString()
          .contains(
            'UNIQUE constraint failed',
          )) {
        message =
            'This class already exists.';
      }

      _showMessage(
        message,
      );
    }
  }

  // =====================================================
  // EDIT CLASS
  // =====================================================

  Future<void> editClass(
    Map<String, Object?> schoolClass,
  ) async {
    final classId =
        schoolClass['id'] as int;

    final oldClassName =
        schoolClass['class_name']
                ?.toString() ??
            '';

    final currentSections =
        await getSectionNames(
      classId,
    );

    if (!mounted) return;

    final result =
        await showDialog<
            _ClassFormResult>(
      context: context,
      barrierDismissible: false,
      builder: (
        context,
      ) {
        return ClassFormDialog(
          initialClassName:
              oldClassName,
          initialSections:
              currentSections,
        );
      },
    );

    if (result == null) {
      return;
    }

    try {
      await _workspace
          .updateClass(
        classId:
            classId,
        oldClassName:
            oldClassName,
        className:
            result.className,
        sections:
            result.sections,
      );

      if (!mounted) return;

      _showMessage(
        'Class updated successfully.',
      );

      await loadClasses();
    } catch (e) {
      if (!mounted) return;

      String message =
          'Failed to update class.';

      if (e
          .toString()
          .contains(
            'UNIQUE constraint failed',
          )) {
        message =
            'Another class already uses this name.';
      }

      _showMessage(
        message,
      );
    }
  }

  // =====================================================
  // DELETE CLASS
  // =====================================================

  Future<void> deleteClass(
    Map<String, Object?> schoolClass,
  ) async {
    final classId =
        schoolClass['id'] as int;

    final className =
        schoolClass['class_name']
                ?.toString() ??
            '';

    final confirmed =
        await showDialog<bool>(
      context: context,
      builder: (
        dialogContext,
      ) {
        return AlertDialog(
          title:
              const Text(
            'Delete Class',
          ),
          content:
              Text(
            'Are you sure you want to delete "$className"?\n\n'
            'A class cannot be deleted while students are assigned to it.',
          ),
          actions: [
            TextButton(
              onPressed: () {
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
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  true,
                );
              },
              icon:
                  const Icon(
                Icons.delete_outline,
              ),
              label:
                  const Text(
                'Delete',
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
      await _workspace
          .deleteClass(
        classId:
            classId,
        className:
            className,
      );

      if (!mounted) return;

      _showMessage(
        'Class deleted successfully.',
      );

      await loadClasses();
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        e
            .toString()
            .replaceFirst(
              'Exception: ',
              '',
            ),
      );
    }
  }

  // =====================================================
  // STUDENT SHEET
  // =====================================================

  Future<void> openStudentSheet(
    Map<String, Object?> schoolClass,
  ) async {
    final classId =
        schoolClass['id'] as int;

    final className =
        schoolClass['class_name']
                ?.toString() ??
            'Class';

    try {
      final sections =
          await _workspace
              .getSectionsForClass(
        classId,
      );

      if (!mounted) return;

      final request =
          await showDialog<
              _StudentSheetRequest>(
        context: context,
        barrierDismissible: false,
        builder: (
          context,
        ) {
          return _StudentSheetDialog(
            className:
                className,
            sections:
                sections,
          );
        },
      );

      if (request == null ||
          !mounted) {
        return;
      }

      setState(() {
        creatingStudentSheet =
            true;
      });

      try {
        if (request.action ==
            _StudentSheetAction
                .download) {
          final path =
              await ClassStudentPdfService
                  .instance
                  .saveClassStudentPdf(
            classId:
                classId,
            sectionId:
                request.sectionId,
          );

          if (!mounted) return;

          _showMessage(
            'Class student sheet saved successfully.\n$path',
          );
        } else {
          await ClassStudentPdfService
              .instance
              .printClassStudentPdf(
            classId:
                classId,
            sectionId:
                request.sectionId,
          );
        }
      } finally {
        if (mounted) {
          setState(() {
            creatingStudentSheet =
                false;
          });
        }
      }
    } catch (e) {
      if (!mounted) return;

      if (mounted) {
        setState(() {
          creatingStudentSheet =
              false;
        });
      }

      _showMessage(
        'Could not create student sheet: $e',
      );
    }
  }

  // =====================================================
  // MESSAGE
  // =====================================================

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

  // =====================================================
  // PAGE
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
      child: Column(
        children: [
          // =================================================
          // HEADER
          // =================================================

          Container(
            color:
                Colors.white,
            padding:
                const EdgeInsets
                    .fromLTRB(
              28,
              24,
              28,
              18,
            ),
            child: AdaptiveRow(
              children: [
                const Expanded(
                  child:
                      Column(
                    crossAxisAlignment:
                        CrossAxisAlignment
                            .start,
                    children: [
                      Text(
                        'Classes',
                        style:
                            TextStyle(
                          fontSize:
                              25,
                          fontWeight:
                              FontWeight
                                  .bold,
                        ),
                      ),
                      SizedBox(
                        height:
                            4,
                      ),
                      Text(
                        'Manage school classes, sections and student sheets',
                        style:
                            TextStyle(
                          color:
                              Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),

                if (creatingStudentSheet) ...[
                  const SizedBox(
                    width:
                        18,
                    height:
                        18,
                    child:
                        CircularProgressIndicator(
                      strokeWidth:
                          2,
                    ),
                  ),

                  const SizedBox(
                    width:
                        8,
                  ),

                  const Text(
                    'Creating PDF...',
                    style:
                        TextStyle(
                      color:
                          Colors.grey,
                    ),
                  ),

                  const SizedBox(
                    width:
                        16,
                  ),
                ],

                FilledButton.icon(
                  onPressed:
                      addClass,
                  icon:
                      const Icon(
                    Icons.add_rounded,
                  ),
                  label:
                      const Text(
                    'Add Class',
                  ),
                ),
              ],
            ),
          ),

          // =================================================
          // BODY
          // =================================================

          Expanded(
            child:
                Padding(
              padding:
                  const EdgeInsets.all(
                28,
              ),
              child:
                  Container(
                decoration:
                    BoxDecoration(
                  color:
                      Colors.white,
                  borderRadius:
                      BorderRadius.circular(
                    18,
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
                    // =========================================
                    // SEARCH
                    // =========================================

                    Padding(
                      padding:
                          const EdgeInsets.all(
                        20,
                      ),
                      child:
                          Row(
                        children: [
                          Expanded(
                            child:
                                TextField(
                              controller:
                                  searchController,
                              onChanged:
                                  (
                                value,
                              ) {
                                loadClasses();
                              },
                              decoration:
                                  InputDecoration(
                                hintText:
                                    'Search class...',
                                prefixIcon:
                                    const Icon(
                                  Icons
                                      .search_rounded,
                                ),
                                suffixIcon:
                                    searchController
                                            .text
                                            .isEmpty
                                        ? null
                                        : IconButton(
                                            onPressed:
                                                () {
                                              searchController
                                                  .clear();

                                              loadClasses();
                                            },
                                            icon:
                                                const Icon(
                                              Icons.close,
                                            ),
                                          ),
                              ),
                            ),
                          ),

                          const SizedBox(
                            width:
                                12,
                          ),

                          IconButton(
                            tooltip:
                                'Refresh',
                            onPressed:
                                loadClasses,
                            icon:
                                const Icon(
                              Icons
                                  .refresh_rounded,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const Divider(
                      height:
                          1,
                    ),

                    // =========================================
                    // CLASS LIST
                    // =========================================

                    Expanded(
                      child:
                          isLoading
                              ? const Center(
                                  child:
                                      CircularProgressIndicator(),
                                )
                              : classes
                                      .isEmpty
                                  ? const _EmptyClasses()
                                  : ListView.separated(
                                      padding:
                                          const EdgeInsets.all(
                                        20,
                                      ),
                                      itemCount:
                                          classes.length,
                                      separatorBuilder:
                                          (
                                        context,
                                        index,
                                      ) =>
                                              const SizedBox(
                                        height:
                                            12,
                                      ),
                                      itemBuilder:
                                          (
                                        context,
                                        index,
                                      ) {
                                        final schoolClass =
                                            classes[index];

                                        return _ClassCard(
                                          schoolClass:
                                              schoolClass,
                                          onStudentSheet:
                                              () {
                                            openStudentSheet(
                                              schoolClass,
                                            );
                                          },
                                          onEdit:
                                              () {
                                            editClass(
                                              schoolClass,
                                            );
                                          },
                                          onDelete:
                                              () {
                                            deleteClass(
                                              schoolClass,
                                            );
                                          },
                                        );
                                      },
                                    ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =====================================================
// CLASS CARD
// =====================================================

class _ClassCard
    extends StatefulWidget {
  final Map<String, Object?>
      schoolClass;

  final VoidCallback
      onStudentSheet;

  final VoidCallback
      onEdit;

  final VoidCallback
      onDelete;

  const _ClassCard({
    required this.schoolClass,
    required this.onStudentSheet,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<_ClassCard> createState() =>
      _ClassCardState();
}

class _ClassCardState
    extends State<_ClassCard> {
  final _workspace = AppDatabase.instance;
  List<String> sections = [];

  bool loadingSections = true;

  @override
  void initState() {
    super.initState();

    loadSections();
  }

  Future<void> loadSections() async {
    final classId =
        widget.schoolClass['id']
            as int;

    final result =
        await _workspace
            .getSectionsForClass(
      classId,
    );

    if (!mounted) return;

    setState(() {
      sections = result
          .map(
            (item) =>
                item['section_name']
                    ?.toString() ??
                '',
          )
          .where(
            (name) =>
                name.isNotEmpty,
          )
          .toList();

      loadingSections =
          false;
    });
  }

  @override
  Widget build(
    BuildContext context,
  ) {
    final className =
        widget.schoolClass[
                    'class_name']
                ?.toString() ??
            '';

    return Container(
      padding:
          const EdgeInsets.all(
        18,
      ),
      decoration:
          BoxDecoration(
        border:
            Border.all(
          color:
              const Color(
            0xFFE5E7EB,
          ),
        ),
        borderRadius:
            BorderRadius.circular(
          14,
        ),
      ),
      child: AdaptiveRow(breakpoint: 760,
        children: [
          const CircleAvatar(
            radius:
                24,
            backgroundColor:
                Color(
              0xFFE8E7FF,
            ),
            child:
                Icon(
              Icons.class_rounded,
              color:
                  Color(
                0xFF4F46E5,
              ),
            ),
          ),

          const SizedBox(
            width:
                16,
          ),

          // =================================================
          // CLASS + SECTIONS
          // =================================================

          Expanded(
            child:
                Column(
              crossAxisAlignment:
                  CrossAxisAlignment
                      .start,
              children: [
                Text(
                  className,
                  style:
                      const TextStyle(
                    fontSize:
                        17,
                    fontWeight:
                        FontWeight
                            .bold,
                  ),
                ),

                const SizedBox(
                  height:
                      9,
                ),

                loadingSections
                    ? const Text(
                        'Loading sections...',
                        style:
                            TextStyle(
                          color:
                              Colors.grey,
                        ),
                      )
                    : sections
                            .isEmpty
                        ? const Text(
                            'No sections',
                            style:
                                TextStyle(
                              color:
                                  Colors.grey,
                            ),
                          )
                        : Wrap(
                            spacing:
                                8,
                            runSpacing:
                                8,
                            children:
                                sections
                                    .map(
                              (
                                section,
                              ) {
                                return Container(
                                  padding:
                                      const EdgeInsets.symmetric(
                                    horizontal:
                                        11,
                                    vertical:
                                        5,
                                  ),
                                  decoration:
                                      BoxDecoration(
                                    color:
                                        const Color(
                                      0xFFF3F4F6,
                                    ),
                                    borderRadius:
                                        BorderRadius.circular(
                                      20,
                                    ),
                                  ),
                                  child:
                                      Text(
                                    'Section $section',
                                    style:
                                        const TextStyle(
                                      fontSize:
                                          12,
                                    ),
                                  ),
                                );
                              },
                            ).toList(),
                          ),
              ],
            ),
          ),

          const SizedBox(
            width:
                12,
          ),

          // =================================================
          // STUDENT SHEET BUTTON
          // =================================================

          OutlinedButton.icon(
            onPressed:
                widget.onStudentSheet,
            icon:
                const Icon(
              Icons
                  .picture_as_pdf_outlined,
              size:
                  19,
            ),
            label:
                const Text(
              'Student Sheet',
            ),
          ),

          const SizedBox(
            width:
                8,
          ),

          IconButton(
            tooltip:
                'Edit Class',
            onPressed:
                widget.onEdit,
            icon:
                const Icon(
              Icons.edit_outlined,
            ),
          ),

          IconButton(
            tooltip:
                'Delete Class',
            onPressed:
                widget.onDelete,
            icon:
                const Icon(
              Icons.delete_outline,
            ),
          ),
        ],
      ),
    );
  }
}

// =====================================================
// STUDENT SHEET DIALOG
// =====================================================

class _StudentSheetDialog
    extends StatefulWidget {
  final String className;

  final List<
          Map<String, Object?>>
      sections;

  const _StudentSheetDialog({
    required this.className,
    required this.sections,
  });

  @override
  State<_StudentSheetDialog>
      createState() =>
          _StudentSheetDialogState();
}

class _StudentSheetDialogState
    extends State<_StudentSheetDialog> {
  int selectedSectionId = 0;

  @override
  Widget build(
    BuildContext context,
  ) {
    return AlertDialog(
      title:
          const Row(
        children: [
          Icon(
            Icons
                .picture_as_pdf_outlined,
          ),

          SizedBox(
            width:
                10,
          ),

          Text(
            'Class Student Sheet',
          ),
        ],
      ),
      content:
          SizedBox(
        width:
            520,
        child:
            Column(
          mainAxisSize:
              MainAxisSize.min,
          crossAxisAlignment:
              CrossAxisAlignment
                  .start,
          children: [
            Text(
              'Class: ${widget.className}',
              style:
                  const TextStyle(
                fontSize:
                    16,
                fontWeight:
                    FontWeight.w600,
              ),
            ),

            const SizedBox(
              height:
                  6,
            ),

            const Text(
              'Select the section you want to include in the PDF.',
              style:
                  TextStyle(
                color:
                    Colors.grey,
              ),
            ),

            const SizedBox(
              height:
                  20,
            ),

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
                const DropdownMenuItem<
                    int>(
                  value:
                      0,
                  child:
                      Text(
                    'All Sections',
                  ),
                ),

                ...widget.sections.map(
                  (
                    section,
                  ) {
                    final id =
                        _toInt(
                      section['id'],
                    );

                    return DropdownMenuItem<
                        int>(
                      value:
                          id,
                      child:
                          Text(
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
              height:
                  18,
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
                  const Column(
                crossAxisAlignment:
                    CrossAxisAlignment
                        .start,
                children: [
                  Text(
                    'PDF will include:',
                    style:
                        TextStyle(
                      fontWeight:
                          FontWeight.w600,
                    ),
                  ),

                  SizedBox(
                    height:
                        8,
                  ),

                  Text(
                    '• Admission number\n'
                    '• Roll number\n'
                    '• Student name\n'
                    '• Father name\n'
                    '• Gender\n'
                    '• Contact number\n'
                    '• WhatsApp number\n'
                    '• Signature / remarks column',
                    style:
                        TextStyle(
                      color:
                          Colors.grey,
                      height:
                          1.5,
                    ),
                  ),
                ],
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
              _StudentSheetRequest(
                sectionId:
                    selectedSectionId >
                            0
                        ? selectedSectionId
                        : null,
                action:
                    _StudentSheetAction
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
              _StudentSheetRequest(
                sectionId:
                    selectedSectionId >
                            0
                        ? selectedSectionId
                        : null,
                action:
                    _StudentSheetAction
                        .download,
              ),
            );
          },
          icon:
              const Icon(
            Icons
                .download_rounded,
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
}

// =====================================================
// STUDENT SHEET REQUEST
// =====================================================

enum _StudentSheetAction {
  download,
  print,
}

class _StudentSheetRequest {
  final int? sectionId;

  final _StudentSheetAction action;

  const _StudentSheetRequest({
    required this.sectionId,
    required this.action,
  });
}

// =====================================================
// CLASS FORM
// =====================================================

class ClassFormDialog
    extends StatefulWidget {
  final String initialClassName;

  final List<String>
      initialSections;

  const ClassFormDialog({
    super.key,
    this.initialClassName = '',
    this.initialSections =
        const [],
  });

  @override
  State<ClassFormDialog>
      createState() =>
          _ClassFormDialogState();
}

class _ClassFormDialogState
    extends State<ClassFormDialog> {
  final formKey =
      GlobalKey<FormState>();

  late final TextEditingController
      classNameController;

  final sectionController =
      TextEditingController();

  late List<String> sections;

  bool get isEditing =>
      widget.initialClassName
          .isNotEmpty;

  @override
  void initState() {
    super.initState();

    classNameController =
        TextEditingController(
      text:
          widget.initialClassName,
    );

    sections =
        List<String>.from(
      widget.initialSections,
    );
  }

  @override
  void dispose() {
    classNameController.dispose();
    sectionController.dispose();

    super.dispose();
  }

  // =====================================================
  // ADD SECTION
  // =====================================================

  void addSection() {
    final value =
        sectionController.text
            .trim();

    if (value.isEmpty) {
      return;
    }

    final alreadyExists =
        sections.any(
      (item) =>
          item.toLowerCase() ==
          value.toLowerCase(),
    );

    if (alreadyExists) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(
        const SnackBar(
          content:
              Text(
            'This section already exists.',
          ),
        ),
      );

      return;
    }

    setState(() {
      sections.add(
        value,
      );

      sectionController.clear();
    });
  }

  // =====================================================
  // SAVE
  // =====================================================

  void save() {
    if (!formKey.currentState!
        .validate()) {
      return;
    }

    Navigator.pop(
      context,
      _ClassFormResult(
        className:
            classNameController
                .text
                .trim(),
        sections:
            sections,
      ),
    );
  }

  // =====================================================
  // DIALOG
  // =====================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    return AlertDialog(
      title:
          Text(
        isEditing
            ? 'Edit Class'
            : 'Add Class',
      ),
      content:
          SizedBox(
        width:
            560,
        child:
            Form(
          key:
              formKey,
          child:
              Column(
            mainAxisSize:
                MainAxisSize.min,
            children: [
              TextFormField(
                controller:
                    classNameController,
                decoration:
                    const InputDecoration(
                  labelText:
                      'Class Name *',
                  hintText:
                      'Example: Grade 5',
                  prefixIcon:
                      Icon(
                    Icons
                        .class_outlined,
                  ),
                ),
                validator: (
                  value,
                ) {
                  if (value == null ||
                      value
                          .trim()
                          .isEmpty) {
                    return 'Class name is required';
                  }

                  return null;
                },
              ),

              const SizedBox(
                height:
                    18,
              ),

              Row(
                children: [
                  Expanded(
                    child:
                        TextField(
                      controller:
                          sectionController,
                      onSubmitted:
                          (
                        value,
                      ) {
                        addSection();
                      },
                      decoration:
                          const InputDecoration(
                        labelText:
                            'Add Section',
                        hintText:
                            'A, B, C...',
                        prefixIcon:
                            Icon(
                          Icons
                              .segment_rounded,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(
                    width:
                        10,
                  ),

                  FilledButton.icon(
                    onPressed:
                        addSection,
                    icon:
                        const Icon(
                      Icons.add,
                    ),
                    label:
                        const Text(
                      'Add',
                    ),
                  ),
                ],
              ),

              const SizedBox(
                height:
                    18,
              ),

              Align(
                alignment:
                    Alignment.centerLeft,
                child:
                    Text(
                  'Sections (${sections.length})',
                  style:
                      const TextStyle(
                    fontWeight:
                        FontWeight.w600,
                  ),
                ),
              ),

              const SizedBox(
                height:
                    10,
              ),

              if (sections.isEmpty)
                const Align(
                  alignment:
                      Alignment.centerLeft,
                  child:
                      Text(
                    'No sections added yet.',
                    style:
                        TextStyle(
                      color:
                          Colors.grey,
                    ),
                  ),
                )
              else
                Align(
                  alignment:
                      Alignment.centerLeft,
                  child:
                      Wrap(
                    spacing:
                        8,
                    runSpacing:
                        8,
                    children:
                        sections.map(
                      (
                        section,
                      ) {
                        return InputChip(
                          label:
                              Text(
                            'Section $section',
                          ),
                          onDeleted:
                              () {
                            setState(() {
                              sections.remove(
                                section,
                              );
                            });
                          },
                        );
                      },
                    ).toList(),
                  ),
                ),
            ],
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
              save,
          icon:
              const Icon(
            Icons.save_outlined,
          ),
          label:
              Text(
            isEditing
                ? 'Update Class'
                : 'Save Class',
          ),
        ),
      ],
    );
  }
}

// =====================================================
// CLASS FORM RESULT
// =====================================================

class _ClassFormResult {
  final String className;

  final List<String> sections;

  const _ClassFormResult({
    required this.className,
    required this.sections,
  });
}

// =====================================================
// EMPTY CLASSES
// =====================================================

class _EmptyClasses
    extends StatelessWidget {
  const _EmptyClasses();

  @override
  Widget build(
    BuildContext context,
  ) {
    return const Center(
      child:
          Column(
        mainAxisSize:
            MainAxisSize.min,
        children: [
          Icon(
            Icons.class_outlined,
            size:
                70,
            color:
                Color(
              0xFFD1D5DB,
            ),
          ),

          SizedBox(
            height:
                15,
          ),

          Text(
            'No classes found',
            style:
                TextStyle(
              fontSize:
                  18,
              fontWeight:
                  FontWeight.w600,
            ),
          ),

          SizedBox(
            height:
                6,
          ),

          Text(
            'Click Add Class to create your first class.',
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
}