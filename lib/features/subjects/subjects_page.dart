import 'package:flutter/material.dart';

import '../../database/app_database.dart';

class SubjectsPage extends StatefulWidget {
  const SubjectsPage({super.key});

  @override
  State<SubjectsPage> createState() => _SubjectsPageState();
}

class _SubjectsPageState extends State<SubjectsPage> {
  final searchController = TextEditingController();

  List<Map<String, Object?>> subjects = [];

  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    loadSubjects();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  Future<void> loadSubjects() async {
    setState(() {
      isLoading = true;
    });

    try {
      final result = await AppDatabase.instance.getSubjects(
        search: searchController.text,
      );

      if (!mounted) return;

      setState(() {
        subjects = result;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Failed to load subjects: $e',
          ),
        ),
      );
    }
  }

  Future<void> addSubject() async {
    final result = await showDialog<SubjectFormResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        return const SubjectFormDialog();
      },
    );

    if (result == null) return;

    try {
      await AppDatabase.instance.addSubject(
        subjectName: result.subjectName,
        subjectCode: result.subjectCode,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Subject added successfully.',
          ),
        ),
      );

      await loadSubjects();
    } catch (e) {
      if (!mounted) return;

      String message = 'Failed to add subject.';

      if (e.toString().contains(
            'UNIQUE constraint failed',
          )) {
        message = 'This subject already exists.';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
    }
  }

  Future<void> editSubject(
    Map<String, Object?> subject,
  ) async {
    final result = await showDialog<SubjectFormResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        return SubjectFormDialog(
          subject: subject,
        );
      },
    );

    if (result == null) return;

    try {
      await AppDatabase.instance.updateSubject(
        subjectId: subject['id'] as int,
        subjectName: result.subjectName,
        subjectCode: result.subjectCode,
        isActive: result.isActive,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Subject updated successfully.',
          ),
        ),
      );

      await loadSubjects();
    } catch (e) {
      if (!mounted) return;

      String message = 'Failed to update subject.';

      if (e.toString().contains(
            'UNIQUE constraint failed',
          )) {
        message =
            'Another subject already uses this name.';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
    }
  }

  Future<void> deleteSubject(
    Map<String, Object?> subject,
  ) async {
    final subjectName =
        subject['subject_name']?.toString() ?? '';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'Delete Subject',
          ),
          content: Text(
            'Are you sure you want to delete "$subjectName"?\n\n'
            'A subject cannot be deleted while it is assigned '
            'to a class or teacher.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  false,
                );
              },
              child: const Text(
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
              icon: const Icon(
                Icons.delete_outline,
              ),
              label: const Text(
                'Delete',
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    try {
      await AppDatabase.instance.deleteSubject(
        subject['id'] as int,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Subject deleted successfully.',
          ),
        ),
      );

      await loadSubjects();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst(
                  'Exception: ',
                  '',
                ),
          ),
        ),
      );
    }
  }

  Future<void> manageClasses(
    Map<String, Object?> subject,
  ) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        return SubjectClassAssignmentDialog(
          subjectId: subject['id'] as int,
          subjectName:
              subject['subject_name']?.toString() ?? '',
        );
      },
    );

    if (!mounted) return;

    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFF5F7FB),
      child: Column(
        children: [
          // =================================================
          // HEADER
          // =================================================

          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(
              28,
              24,
              28,
              18,
            ),
            child: Row(
              children: [
                const Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Subjects',
                      style: TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Manage subjects and assign them to classes',
                      style: TextStyle(
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),

                const Spacer(),

                FilledButton.icon(
                  onPressed: addSubject,
                  icon: const Icon(
                    Icons.add_rounded,
                  ),
                  label: const Text(
                    'Add Subject',
                  ),
                ),
              ],
            ),
          ),

          // =================================================
          // CONTENT
          // =================================================

          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius:
                      BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    Padding(
                      padding:
                          const EdgeInsets.all(20),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller:
                                  searchController,
                              onChanged: (_) {
                                loadSubjects();
                              },
                              decoration:
                                  InputDecoration(
                                hintText:
                                    'Search subject name or code...',
                                prefixIcon:
                                    const Icon(
                                  Icons.search_rounded,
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

                                              loadSubjects();
                                            },
                                            icon:
                                                const Icon(
                                              Icons.close,
                                            ),
                                          ),
                              ),
                            ),
                          ),

                          const SizedBox(width: 12),

                          IconButton(
                            tooltip: 'Refresh',
                            onPressed: loadSubjects,
                            icon: const Icon(
                              Icons.refresh_rounded,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const Divider(height: 1),

                    Expanded(
                      child: isLoading
                          ? const Center(
                              child:
                                  CircularProgressIndicator(),
                            )
                          : subjects.isEmpty
                              ? const _EmptySubjects()
                              : ListView.separated(
                                  padding:
                                      const EdgeInsets.all(
                                    20,
                                  ),
                                  itemCount:
                                      subjects.length,
                                  separatorBuilder:
                                      (_, _) =>
                                          const SizedBox(
                                    height: 12,
                                  ),
                                  itemBuilder:
                                      (context, index) {
                                    final subject =
                                        subjects[index];

                                    return _SubjectCard(
                                      subject:
                                          subject,
                                      onEdit: () {
                                        editSubject(
                                          subject,
                                        );
                                      },
                                      onDelete: () {
                                        deleteSubject(
                                          subject,
                                        );
                                      },
                                      onManageClasses:
                                          () {
                                        manageClasses(
                                          subject,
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
// SUBJECT CARD
// =====================================================

class _SubjectCard extends StatelessWidget {
  final Map<String, Object?> subject;

  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onManageClasses;

  const _SubjectCard({
    required this.subject,
    required this.onEdit,
    required this.onDelete,
    required this.onManageClasses,
  });

  @override
  Widget build(BuildContext context) {
    final subjectId =
        subject['id'] as int;

    final subjectName =
        subject['subject_name']?.toString() ?? '';

    final subjectCode =
        subject['subject_code']?.toString() ?? '';

    final isActive =
        (subject['is_active'] as int?) == 1;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        border: Border.all(
          color: const Color(0xFFE5E7EB),
        ),
        borderRadius:
            BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 25,
            backgroundColor:
                Color(0xFFE8E7FF),
            child: Icon(
              Icons.menu_book_rounded,
              color: Color(0xFF4F46E5),
            ),
          ),

          const SizedBox(width: 16),

          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  subjectName,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight:
                        FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  subjectCode.isEmpty
                      ? 'No subject code'
                      : 'Code: $subjectCode',
                  style: const TextStyle(
                    color: Colors.grey,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),

          Expanded(
            flex: 3,
            child: FutureBuilder<
                List<Map<String, Object?>>>(
              future: AppDatabase.instance
                  .getClassesForSubject(
                subjectId,
              ),
              builder: (context, snapshot) {
                if (snapshot.connectionState ==
                    ConnectionState.waiting) {
                  return const Text(
                    'Loading classes...',
                    style: TextStyle(
                      color: Colors.grey,
                    ),
                  );
                }

                final classes =
                    snapshot.data ?? [];

                if (classes.isEmpty) {
                  return const Text(
                    'Not assigned to any class',
                    style: TextStyle(
                      color: Colors.grey,
                    ),
                  );
                }

                return Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: classes.map(
                    (schoolClass) {
                      return Container(
                        padding:
                            const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration:
                            BoxDecoration(
                          color: const Color(
                            0xFFF3F4F6,
                          ),
                          borderRadius:
                              BorderRadius.circular(
                            20,
                          ),
                        ),
                        child: Text(
                          schoolClass[
                                      'class_name']
                                  ?.toString() ??
                              '',
                          style: const TextStyle(
                            fontSize: 11,
                          ),
                        ),
                      );
                    },
                  ).toList(),
                );
              },
            ),
          ),

          const SizedBox(width: 12),

          _SubjectStatusBadge(
            isActive: isActive,
          ),

          const SizedBox(width: 12),

          OutlinedButton.icon(
            onPressed: onManageClasses,
            icon: const Icon(
              Icons.class_outlined,
              size: 18,
            ),
            label: const Text(
              'Classes',
            ),
          ),

          const SizedBox(width: 6),

          IconButton(
            tooltip: 'Edit Subject',
            onPressed: onEdit,
            icon: const Icon(
              Icons.edit_outlined,
            ),
          ),

          IconButton(
            tooltip: 'Delete Subject',
            onPressed: onDelete,
            icon: const Icon(
              Icons.delete_outline,
            ),
          ),
        ],
      ),
    );
  }
}

// =====================================================
// SUBJECT FORM DIALOG
// =====================================================

class SubjectFormDialog extends StatefulWidget {
  final Map<String, Object?>? subject;

  const SubjectFormDialog({
    super.key,
    this.subject,
  });

  @override
  State<SubjectFormDialog> createState() =>
      _SubjectFormDialogState();
}

class _SubjectFormDialogState
    extends State<SubjectFormDialog> {
  final formKey =
      GlobalKey<FormState>();

  late final TextEditingController
      subjectNameController;

  late final TextEditingController
      subjectCodeController;

  bool isActive = true;

  bool get isEditing =>
      widget.subject != null;

  @override
  void initState() {
    super.initState();

    subjectNameController =
        TextEditingController(
      text: widget.subject?['subject_name']
              ?.toString() ??
          '',
    );

    subjectCodeController =
        TextEditingController(
      text: widget.subject?['subject_code']
              ?.toString() ??
          '',
    );

    if (widget.subject != null) {
      isActive =
          (widget.subject!['is_active']
                  as int?) ==
              1;
    }
  }

  @override
  void dispose() {
    subjectNameController.dispose();
    subjectCodeController.dispose();

    super.dispose();
  }

  void save() {
    if (!formKey.currentState!
        .validate()) {
      return;
    }

    Navigator.pop(
      context,
      SubjectFormResult(
        subjectName:
            subjectNameController.text.trim(),
        subjectCode:
            subjectCodeController.text.trim(),
        isActive: isActive,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        isEditing
            ? 'Edit Subject'
            : 'Add Subject',
      ),
      content: SizedBox(
        width: 520,
        child: Form(
          key: formKey,
          child: Column(
            mainAxisSize:
                MainAxisSize.min,
            children: [
              TextFormField(
                controller:
                    subjectNameController,
                decoration:
                    const InputDecoration(
                  labelText:
                      'Subject Name *',
                  hintText:
                      'Example: Mathematics',
                  prefixIcon: Icon(
                    Icons.menu_book_outlined,
                  ),
                ),
                validator: (value) {
                  if (value == null ||
                      value.trim().isEmpty) {
                    return 'Subject name is required';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 16),

              TextFormField(
                controller:
                    subjectCodeController,
                decoration:
                    const InputDecoration(
                  labelText:
                      'Subject Code',
                  hintText:
                      'Example: MATH-01',
                  prefixIcon: Icon(
                    Icons.tag_rounded,
                  ),
                ),
              ),

              if (isEditing) ...[
                const SizedBox(height: 16),

                SwitchListTile(
                  contentPadding:
                      EdgeInsets.zero,
                  title: const Text(
                    'Active Subject',
                  ),
                  subtitle: Text(
                    isActive
                        ? 'Subject is available for use'
                        : 'Subject is currently inactive',
                  ),
                  value: isActive,
                  onChanged: (value) {
                    setState(() {
                      isActive = value;
                    });
                  },
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(context);
          },
          child:
              const Text('Cancel'),
        ),

        FilledButton.icon(
          onPressed: save,
          icon: const Icon(
            Icons.save_outlined,
          ),
          label: Text(
            isEditing
                ? 'Update Subject'
                : 'Save Subject',
          ),
        ),
      ],
    );
  }
}

// =====================================================
// CLASS ASSIGNMENT DIALOG
// =====================================================

class SubjectClassAssignmentDialog
    extends StatefulWidget {
  final int subjectId;
  final String subjectName;

  const SubjectClassAssignmentDialog({
    super.key,
    required this.subjectId,
    required this.subjectName,
  });

  @override
  State<SubjectClassAssignmentDialog>
      createState() =>
          _SubjectClassAssignmentDialogState();
}

class _SubjectClassAssignmentDialogState
    extends State<
        SubjectClassAssignmentDialog> {
  List<Map<String, Object?>>
      classes = [];

  Set<int> originallyAssigned =
      <int>{};

  Set<int> selectedClasses =
      <int>{};

  bool isLoading = true;
  bool isSaving = false;

  @override
  void initState() {
    super.initState();

    loadData();
  }

  Future<void> loadData() async {
    try {
      final allClasses =
          await AppDatabase.instance
              .getClasses();

      final assignedClasses =
          await AppDatabase.instance
              .getClassesForSubject(
        widget.subjectId,
      );

      final assignedIds =
          assignedClasses
              .map(
                (item) =>
                    item['id'] as int,
              )
              .toSet();

      if (!mounted) return;

      setState(() {
        classes = allClasses;

        originallyAssigned =
            Set<int>.from(
          assignedIds,
        );

        selectedClasses =
            Set<int>.from(
          assignedIds,
        );

        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      ScaffoldMessenger.of(context)
          .showSnackBar(
        SnackBar(
          content: Text(
            'Failed to load classes: $e',
          ),
        ),
      );
    }
  }

  Future<void> saveAssignments() async {
    setState(() {
      isSaving = true;
    });

    try {
      final classesToAdd =
          selectedClasses.difference(
        originallyAssigned,
      );

      final classesToRemove =
          originallyAssigned.difference(
        selectedClasses,
      );

      for (final classId
          in classesToAdd) {
        await AppDatabase.instance
            .assignSubjectToClass(
          classId: classId,
          subjectId: widget.subjectId,
        );
      }

      for (final classId
          in classesToRemove) {
        await AppDatabase.instance
            .removeSubjectFromClass(
          classId: classId,
          subjectId: widget.subjectId,
        );
      }

      if (!mounted) return;

      Navigator.pop(context);

      ScaffoldMessenger.of(context)
          .showSnackBar(
        const SnackBar(
          content: Text(
            'Class assignments updated successfully.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isSaving = false;
      });

      ScaffoldMessenger.of(context)
          .showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst(
                  'Exception: ',
                  '',
                ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'Assign Classes — ${widget.subjectName}',
      ),
      content: SizedBox(
        width: 600,
        height: 460,
        child: isLoading
            ? const Center(
                child:
                    CircularProgressIndicator(),
              )
            : classes.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisSize:
                          MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.class_outlined,
                          size: 65,
                          color:
                              Color(
                            0xFFD1D5DB,
                          ),
                        ),
                        SizedBox(
                          height: 12,
                        ),
                        Text(
                          'No classes available',
                          style:
                              TextStyle(
                            fontSize: 17,
                            fontWeight:
                                FontWeight.w600,
                          ),
                        ),
                        SizedBox(
                          height: 5,
                        ),
                        Text(
                          'Create classes before assigning subjects.',
                          style:
                              TextStyle(
                            color:
                                Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  )
                : Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Select the classes that study this subject.',
                        style: TextStyle(
                          color:
                              Colors.grey,
                        ),
                      ),

                      const SizedBox(
                        height: 14,
                      ),

                      Container(
                        padding:
                            const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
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
                        child: Row(
                          children: [
                            const Icon(
                              Icons
                                  .info_outline,
                              size: 18,
                              color:
                                  Color(
                                0xFF4F46E5,
                              ),
                            ),
                            const SizedBox(
                              width: 8,
                            ),
                            Expanded(
                              child: Text(
                                '${selectedClasses.length} class(es) selected',
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(
                        height: 12,
                      ),

                      Expanded(
                        child:
                            ListView.separated(
                          itemCount:
                              classes.length,
                          separatorBuilder:
                              (_, _) =>
                                  const Divider(
                            height: 1,
                          ),
                          itemBuilder:
                              (context, index) {
                            final schoolClass =
                                classes[
                                    index];

                            final classId =
                                schoolClass[
                                        'id']
                                    as int;

                            final className =
                                schoolClass[
                                            'class_name']
                                        ?.toString() ??
                                    '';

                            final selected =
                                selectedClasses
                                    .contains(
                              classId,
                            );

                            return CheckboxListTile(
                              value:
                                  selected,
                              controlAffinity:
                                  ListTileControlAffinity
                                      .leading,
                              title:
                                  Text(
                                className,
                                style:
                                    const TextStyle(
                                  fontWeight:
                                      FontWeight.w500,
                                ),
                              ),
                              subtitle:
                                  selected
                                      ? const Text(
                                          'Subject assigned',
                                        )
                                      : const Text(
                                          'Not assigned',
                                        ),
                              onChanged:
                                  (value) {
                                setState(
                                  () {
                                    if (value ==
                                        true) {
                                      selectedClasses
                                          .add(
                                        classId,
                                      );
                                    } else {
                                      selectedClasses
                                          .remove(
                                        classId,
                                      );
                                    }
                                  },
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
      ),
      actions: [
        TextButton(
          onPressed:
              isSaving
                  ? null
                  : () {
                      Navigator.pop(
                        context,
                      );
                    },
          child:
              const Text('Cancel'),
        ),

        FilledButton.icon(
          onPressed:
              isLoading ||
                      isSaving ||
                      classes.isEmpty
                  ? null
                  : saveAssignments,
          icon: isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child:
                      CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
              : const Icon(
                  Icons.save_outlined,
                ),
          label: Text(
            isSaving
                ? 'Saving...'
                : 'Save Assignments',
          ),
        ),
      ],
    );
  }
}

// =====================================================
// FORM RESULT
// =====================================================

class SubjectFormResult {
  final String subjectName;
  final String subjectCode;
  final bool isActive;

  const SubjectFormResult({
    required this.subjectName,
    required this.subjectCode,
    required this.isActive,
  });
}

// =====================================================
// STATUS BADGE
// =====================================================

class _SubjectStatusBadge
    extends StatelessWidget {
  final bool isActive;

  const _SubjectStatusBadge({
    required this.isActive,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding:
          const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: isActive
            ? const Color(
                0xFFE8F5E9,
              )
            : const Color(
                0xFFFFEBEE,
              ),
        borderRadius:
            BorderRadius.circular(20),
      ),
      child: Text(
        isActive
            ? 'ACTIVE'
            : 'INACTIVE',
        style: TextStyle(
          fontSize: 10,
          fontWeight:
              FontWeight.bold,
          color: isActive
              ? const Color(
                  0xFF2E7D32,
                )
              : const Color(
                  0xFFC62828,
                ),
        ),
      ),
    );
  }
}

// =====================================================
// EMPTY STATE
// =====================================================

class _EmptySubjects
    extends StatelessWidget {
  const _EmptySubjects();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize:
            MainAxisSize.min,
        children: [
          Icon(
            Icons.menu_book_outlined,
            size: 70,
            color:
                Color(0xFFD1D5DB),
          ),
          SizedBox(height: 15),
          Text(
            'No subjects found',
            style: TextStyle(
              fontSize: 18,
              fontWeight:
                  FontWeight.w600,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Click Add Subject to create the first subject.',
            style: TextStyle(
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }
}