import 'package:flutter/material.dart';
import '../../widgets/adaptive_row.dart';

import '../../database/app_database.dart';

class TeachersPage extends StatefulWidget {
  const TeachersPage({super.key});

  @override
  State<TeachersPage> createState() => _TeachersPageState();
}

class _TeachersPageState extends State<TeachersPage> {
  final _workspace = AppDatabase.instance;
  final searchController = TextEditingController();

  List<Map<String, Object?>> teachers = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    loadTeachers();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  String fullName(
    Map<String, Object?> teacher,
  ) {
    final first =
        teacher['first_name']?.toString() ?? '';

    final last =
        teacher['last_name']?.toString() ?? '';

    return [
      first.trim(),
      last.trim(),
    ].where((value) => value.isNotEmpty).join(' ');
  }

  Future<void> loadTeachers() async {
    setState(() {
      isLoading = true;
    });

    try {
      final result =
          await _workspace.getTeachers(
        search: searchController.text,
      );

      if (!mounted) return;

      setState(() {
        teachers = result;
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
            'Failed to load teachers: $e',
          ),
        ),
      );
    }
  }

  Future<void> addTeacher() async {
    final result =
        await showDialog<TeacherFormResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        return const TeacherFormDialog();
      },
    );

    if (result == null) return;

    try {
      await _workspace.addTeacher(
        employeeNo: result.employeeNo,
        firstName: result.firstName,
        lastName: result.lastName,
        fatherFirstName:
            result.fatherFirstName,
        fatherLastName:
            result.fatherLastName,
        gender: result.gender,
        dateOfBirth: result.dateOfBirth,
        cnicId: result.cnicId,
        phone: result.phone,
        whatsappNumber:
            result.whatsappNumber,
        emergencyPhone:
            result.emergencyPhone,
        email: result.email,
        address: result.address,
        qualification:
            result.qualification,
        mainSubject:
            result.mainSubject,
        joiningDate:
            result.joiningDate,
        monthlySalary:
            result.monthlySalary,
        status: result.status,
        isClassTeacher:
            result.isClassTeacher,
        classTeacherClassId:
            result.classId,
        classTeacherSectionId:
            result.sectionId,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Teacher added successfully.',
          ),
        ),
      );

      await loadTeachers();
    } catch (e) {
      if (!mounted) return;

      String message =
          'Failed to add teacher.';

      final error = e.toString();

      if (error.contains(
        'UNIQUE constraint failed: teachers.school_id, teachers.employee_no',
      )) {
        message =
            'This employee number already exists.';
      } else if (error.contains(
        'UNIQUE constraint failed: class_teacher_assignments.class_id, class_teacher_assignments.section_id',
      )) {
        message =
            'This class/section already has a class teacher.';
      } else if (error.contains(
        'UNIQUE constraint failed',
      )) {
        message =
            'A duplicate teacher assignment already exists.';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
    }
  }

  Future<void> editTeacher(
    Map<String, Object?> teacher,
  ) async {
    final result =
        await showDialog<TeacherFormResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        return TeacherFormDialog(
          teacher: teacher,
        );
      },
    );

    if (result == null) return;

    try {
      await _workspace.updateTeacher(
        teacherId: teacher['id'] as int,
        employeeNo: result.employeeNo,
        firstName: result.firstName,
        lastName: result.lastName,
        fatherFirstName:
            result.fatherFirstName,
        fatherLastName:
            result.fatherLastName,
        gender: result.gender,
        dateOfBirth: result.dateOfBirth,
        cnicId: result.cnicId,
        phone: result.phone,
        whatsappNumber:
            result.whatsappNumber,
        emergencyPhone:
            result.emergencyPhone,
        email: result.email,
        address: result.address,
        qualification:
            result.qualification,
        mainSubject:
            result.mainSubject,
        joiningDate:
            result.joiningDate,
        monthlySalary:
            result.monthlySalary,
        status: result.status,
        isClassTeacher:
            result.isClassTeacher,
        classTeacherClassId:
            result.classId,
        classTeacherSectionId:
            result.sectionId,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Teacher updated successfully.',
          ),
        ),
      );

      await loadTeachers();
    } catch (e) {
      if (!mounted) return;

      String message =
          'Failed to update teacher.';

      final error = e.toString();

      if (error.contains(
        'UNIQUE constraint failed: teachers.school_id, teachers.employee_no',
      )) {
        message =
            'This employee number belongs to another teacher.';
      } else if (error.contains(
        'UNIQUE constraint failed: class_teacher_assignments.class_id, class_teacher_assignments.section_id',
      )) {
        message =
            'This class/section already has another class teacher.';
      } else if (error.contains(
        'UNIQUE constraint failed',
      )) {
        message =
            'A duplicate teacher assignment already exists.';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
    }
  }

  Future<void> deleteTeacher(
    Map<String, Object?> teacher,
  ) async {
    final name = fullName(teacher);

    final confirmed =
        await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'Delete Teacher',
          ),
          content: Text(
            'Are you sure you want to delete "$name"?\n\n'
            'Any class-teacher assignment for this teacher will also be removed.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  false,
                );
              },
              child: const Text('Cancel'),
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
      await _workspace.deleteTeacher(
        teacher['id'] as int,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Teacher deleted successfully.',
          ),
        ),
      );

      await loadTeachers();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Failed to delete teacher: $e',
          ),
        ),
      );
    }
  }

  String classAssignment(
    Map<String, Object?> teacher,
  ) {
    final className =
        teacher['assigned_class_name']
            ?.toString() ??
        '';

    final sectionName =
        teacher['assigned_section_name']
            ?.toString() ??
        '';

    if (className.isEmpty) {
      return '-';
    }

    if (sectionName.isEmpty) {
      return className;
    }

    return '$className - $sectionName';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFF5F7FB),
      child: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(
              28,
              24,
              28,
              18,
            ),
            child: AdaptiveRow(children: [
                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Teachers', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
                  SizedBox(height: 4), Text('Manage teacher records, salary and class assignments', style: TextStyle(color: Colors.grey)),
                ])),
                FilledButton.icon(onPressed: addTeacher, icon: const Icon(Icons.person_add_rounded), label: const Text('Add Teacher')),
              ]),
          ),

          Expanded(
            child: Padding(
              padding:
                  const EdgeInsets.all(28),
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
                                loadTeachers();
                              },
                              decoration:
                                  InputDecoration(
                                hintText:
                                    'Search teacher, employee no, CNIC, phone, subject or class...',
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

                                              loadTeachers();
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
                            width: 12,
                          ),
                          IconButton(
                            tooltip: 'Refresh',
                            onPressed:
                                loadTeachers,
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
                          : teachers.isEmpty
                              ? const _EmptyTeachers()
                              : MediaQuery.sizeOf(context).width < 700 ? ListView.builder(
    itemCount: teachers.length, itemBuilder: (context,index) {
      final teacher = teachers[index];
      return Card(margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 5), child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${teacher['first_name']} ${teacher['last_name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.bold)),
        Text('Employee: ${teacher['employee_no']} • ${teacher['main_subject'] ?? ''}'),
        Text('Salary: ${teacher['monthly_salary'] ?? 0} PKR'),
        Wrap(children: [
          TextButton.icon(onPressed: () => editTeacher(teacher), icon: const Icon(Icons.edit), label: const Text('Edit')),
          TextButton.icon(onPressed: () => deleteTeacher(teacher), icon: const Icon(Icons.delete_outline), label: const Text('Delete')),
        ]),
      ])));
    }) : SingleChildScrollView(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: DataTable(
                                      headingRowHeight:
                                          54,
                                      dataRowMinHeight:
                                          58,
                                      dataRowMaxHeight:
                                          66,
                                      columns: const [
                                        DataColumn(
                                          label: Text(
                                            'Employee No',
                                          ),
                                        ),
                                        DataColumn(
                                          label: Text(
                                            'Teacher Name',
                                          ),
                                        ),
                                        DataColumn(
                                          label: Text(
                                            'Phone',
                                          ),
                                        ),
                                        DataColumn(
                                          label: Text(
                                            'WhatsApp',
                                          ),
                                        ),
                                        DataColumn(
                                          label: Text(
                                            'Subject',
                                          ),
                                        ),
                                        DataColumn(
                                          label: Text(
                                            'Qualification',
                                          ),
                                        ),
                                        DataColumn(
                                          label: Text(
                                            'Class Teacher',
                                          ),
                                        ),
                                        DataColumn(
                                          label: Text(
                                            'Salary',
                                          ),
                                        ),
                                        DataColumn(
                                          label: Text(
                                            'Status',
                                          ),
                                        ),
                                        DataColumn(
                                          label: Text(
                                            'Actions',
                                          ),
                                        ),
                                      ],
                                      rows: teachers.map(
                                        (teacher) {
                                          final salary =
                                              double.tryParse(
                                                    teacher['monthly_salary']
                                                            ?.toString() ??
                                                        '0',
                                                  ) ??
                                                  0;

                                          return DataRow(
                                            cells: [
                                              DataCell(
                                                Text(
                                                  teacher['employee_no']
                                                          ?.toString() ??
                                                      '',
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  fullName(
                                                    teacher,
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
                                                  teacher['phone']
                                                          ?.toString() ??
                                                      '',
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  teacher['whatsapp_number']
                                                          ?.toString() ??
                                                      '',
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  teacher['main_subject']
                                                          ?.toString() ??
                                                      '',
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  teacher['qualification']
                                                          ?.toString() ??
                                                      '',
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  classAssignment(
                                                    teacher,
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  salary
                                                      .toStringAsFixed(
                                                    0,
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                _TeacherStatusBadge(
                                                  status:
                                                      teacher['status']
                                                              ?.toString() ??
                                                          'active',
                                                ),
                                              ),
                                              DataCell(
                                                Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    IconButton(
                                                      tooltip:
                                                          'Edit Teacher',
                                                      onPressed:
                                                          () {
                                                        editTeacher(
                                                          teacher,
                                                        );
                                                      },
                                                      icon:
                                                          const Icon(
                                                        Icons.edit_outlined,
                                                      ),
                                                    ),
                                                    IconButton(
                                                      tooltip:
                                                          'Delete Teacher',
                                                      onPressed:
                                                          () {
                                                        deleteTeacher(
                                                          teacher,
                                                        );
                                                      },
                                                      icon:
                                                          const Icon(
                                                        Icons.delete_outline,
                                                      ),
                                                    ),
                                                  ],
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
            ),
          ),
        ],
      ),
    );
  }
}

// =====================================================
// TEACHER FORM
// =====================================================

class TeacherFormDialog extends StatefulWidget {
  final Map<String, Object?>? teacher;

  const TeacherFormDialog({
    super.key,
    this.teacher,
  });

  @override
  State<TeacherFormDialog> createState() =>
      _TeacherFormDialogState();
}

class _TeacherFormDialogState
    extends State<TeacherFormDialog> {
  final _workspace = AppDatabase.instance;
  final formKey =
      GlobalKey<FormState>();

  late final TextEditingController
      employeeNoController;

  late final TextEditingController
      firstNameController;

  late final TextEditingController
      lastNameController;

  late final TextEditingController
      fatherFirstNameController;

  late final TextEditingController
      fatherLastNameController;

  late final TextEditingController
      dateOfBirthController;

  late final TextEditingController
      cnicController;

  late final TextEditingController
      phoneController;

  late final TextEditingController
      whatsappController;

  late final TextEditingController
      emergencyController;

  late final TextEditingController
      emailController;

  late final TextEditingController
      addressController;

  late final TextEditingController
      qualificationController;

  late final TextEditingController
      mainSubjectController;

  late final TextEditingController
      joiningDateController;

  late final TextEditingController
      salaryController;

  String gender = '';
  String status = 'active';

  bool isClassTeacher = false;

  List<_TeacherClassOption> classOptions = [];
  List<_TeacherSectionOption> sectionOptions = [];

  int? selectedClassId;
  int? selectedSectionId;

  bool loadingClasses = true;
  bool loadingSections = false;

  bool get isEditing =>
      widget.teacher != null;

  String valueOf(
    String key,
  ) {
    return widget.teacher?[key]
            ?.toString() ??
        '';
  }

  int? intValueOf(
    String key,
  ) {
    final value =
        widget.teacher?[key];

    if (value == null) {
      return null;
    }

    if (value is int) {
      return value;
    }

    return int.tryParse(
      value.toString(),
    );
  }

  @override
  void initState() {
    super.initState();

    employeeNoController =
        TextEditingController(
      text: valueOf('employee_no'),
    );

    firstNameController =
        TextEditingController(
      text: valueOf('first_name'),
    );

    lastNameController =
        TextEditingController(
      text: valueOf('last_name'),
    );

    fatherFirstNameController =
        TextEditingController(
      text: valueOf('father_first_name'),
    );

    fatherLastNameController =
        TextEditingController(
      text: valueOf('father_last_name'),
    );

    dateOfBirthController =
        TextEditingController(
      text: valueOf('date_of_birth'),
    );

    cnicController =
        TextEditingController(
      text: valueOf('cnic_id'),
    );

    phoneController =
        TextEditingController(
      text: valueOf('phone'),
    );

    whatsappController =
        TextEditingController(
      text: valueOf('whatsapp_number'),
    );

    emergencyController =
        TextEditingController(
      text: valueOf('emergency_phone'),
    );

    emailController =
        TextEditingController(
      text: valueOf('email'),
    );

    addressController =
        TextEditingController(
      text: valueOf('address'),
    );

    qualificationController =
        TextEditingController(
      text: valueOf('qualification'),
    );

    mainSubjectController =
        TextEditingController(
      text: valueOf('main_subject'),
    );

    joiningDateController =
        TextEditingController(
      text: valueOf('joining_date'),
    );

    salaryController =
        TextEditingController(
      text: valueOf('monthly_salary'),
    );

    gender = valueOf('gender');

    if (valueOf('status').isNotEmpty) {
      status =
          valueOf('status');
    }

    final assignment =
        intValueOf('is_class_teacher');

    isClassTeacher =
        assignment == 1;

    selectedClassId =
        intValueOf('assigned_class_id');

    final oldSectionId =
        intValueOf('assigned_section_id');

    if (oldSectionId != null &&
        oldSectionId > 0) {
      selectedSectionId =
          oldSectionId;
    }

    loadClasses();
  }

  @override
  void dispose() {
    employeeNoController.dispose();
    firstNameController.dispose();
    lastNameController.dispose();

    fatherFirstNameController.dispose();
    fatherLastNameController.dispose();

    dateOfBirthController.dispose();
    cnicController.dispose();

    phoneController.dispose();
    whatsappController.dispose();
    emergencyController.dispose();

    emailController.dispose();
    addressController.dispose();

    qualificationController.dispose();
    mainSubjectController.dispose();

    joiningDateController.dispose();
    salaryController.dispose();

    super.dispose();
  }

  Future<void> loadClasses() async {
    try {
      final result =
          await _workspace.getClasses();

      final options = result
          .map(
            (item) => _TeacherClassOption(
              id: item['id'] as int,
              name:
                  item['class_name']
                          ?.toString() ??
                      '',
            ),
          )
          .where(
            (item) =>
                item.name.isNotEmpty,
          )
          .toList();

      if (!mounted) return;

      setState(() {
        classOptions = options;
        loadingClasses = false;
      });

      if (selectedClassId != null) {
        await loadSections(
          selectedClassId!,
          keepCurrent: true,
        );
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loadingClasses = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Unable to load classes: $e',
          ),
        ),
      );
    }
  }

  Future<void> loadSections(
    int classId, {
    bool keepCurrent = false,
  }) async {
    setState(() {
      loadingSections = true;
    });

    final result =
        await _workspace
            .getSectionsForClass(
      classId,
    );

    final options = result
        .map(
          (item) => _TeacherSectionOption(
            id: item['id'] as int,
            name:
                item['section_name']
                        ?.toString() ??
                    '',
          ),
        )
        .where(
          (item) =>
              item.name.isNotEmpty,
        )
        .toList();

    if (!mounted) return;

    int? nextSectionId =
        selectedSectionId;

    if (!keepCurrent ||
        !options.any(
          (item) =>
              item.id ==
              nextSectionId,
        )) {
      nextSectionId = null;
    }

    setState(() {
      sectionOptions = options;
      selectedSectionId =
          nextSectionId;
      loadingSections = false;
    });
  }

  String? requiredField(
    String? value,
  ) {
    if (value == null ||
        value.trim().isEmpty) {
      return 'Required';
    }

    return null;
  }

  String? salaryValidator(
    String? value,
  ) {
    if (value == null ||
        value.trim().isEmpty) {
      return null;
    }

    final salary =
        double.tryParse(
      value.trim(),
    );

    if (salary == null ||
        salary < 0) {
      return 'Enter a valid salary';
    }

    return null;
  }

  void saveTeacher() {
    if (!formKey.currentState!
        .validate()) {
      return;
    }

    if (isClassTeacher &&
        selectedClassId == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(
        const SnackBar(
          content: Text(
            'Please select the class for this class teacher.',
          ),
        ),
      );

      return;
    }

    final salary =
        double.tryParse(
          salaryController.text.trim(),
        ) ??
        0;

    Navigator.pop(
      context,
      TeacherFormResult(
        employeeNo:
            employeeNoController.text.trim(),

        firstName:
            firstNameController.text.trim(),

        lastName:
            lastNameController.text.trim(),

        fatherFirstName:
            fatherFirstNameController.text.trim(),

        fatherLastName:
            fatherLastNameController.text.trim(),

        gender: gender,

        dateOfBirth:
            dateOfBirthController.text.trim(),

        cnicId:
            cnicController.text.trim(),

        phone:
            phoneController.text.trim(),

        whatsappNumber:
            whatsappController.text.trim(),

        emergencyPhone:
            emergencyController.text.trim(),

        email:
            emailController.text.trim(),

        address:
            addressController.text.trim(),

        qualification:
            qualificationController.text.trim(),

        mainSubject:
            mainSubjectController.text.trim(),

        joiningDate:
            joiningDateController.text.trim(),

        monthlySalary: salary,

        status: status,

        isClassTeacher:
            isClassTeacher,

        classId:
            isClassTeacher
                ? selectedClassId
                : null,

        sectionId:
            isClassTeacher
                ? selectedSectionId
                : null,
      ),
    );
  }

  Widget formRow(Widget left, Widget right) => AdaptiveRow(
    breakpoint: 560, crossAxisAlignment: CrossAxisAlignment.start,
    children: [Expanded(child: left), const SizedBox(width: 14), Expanded(child: right)],
  );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
      title: Text(
        isEditing
            ? 'Edit Teacher'
            : 'Add Teacher',
      ),
      content: SizedBox(
        width: 850,
        height: 650,
        child: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                const _TeacherFormTitle(
                  title:
                      'Basic Information',
                  icon:
                      Icons.person_outline,
                ),

                const SizedBox(height: 14),

                formRow(
                  TextFormField(
                    controller:
                        employeeNoController,
                    validator:
                        requiredField,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Employee No *',
                      hintText:
                          'Example: T-001',
                      prefixIcon: Icon(
                        Icons.badge_outlined,
                      ),
                    ),
                  ),
                  DropdownButtonFormField<
                      String>(
              isExpanded: true,
                    initialValue:
                        gender.isEmpty
                            ? null
                            : gender,
                    decoration:
                        const InputDecoration(
                      labelText: 'Gender',
                      prefixIcon: Icon(
                        Icons.wc_outlined,
                      ),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'Male',
                        child: Text(
                          'Male',
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'Female',
                        child: Text(
                          'Female',
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'Other',
                        child: Text(
                          'Other',
                        ),
                      ),
                    ],
                    onChanged: (value) {
                      setState(() {
                        gender =
                            value ?? '';
                      });
                    },
                  ),
                ),

                const SizedBox(height: 14),

                formRow(
                  TextFormField(
                    controller:
                        firstNameController,
                    validator:
                        requiredField,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'First Name *',
                      prefixIcon: Icon(
                        Icons.person_outline,
                      ),
                    ),
                  ),
                  TextFormField(
                    controller:
                        lastNameController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Last Name',
                      prefixIcon: Icon(
                        Icons.person_outline,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                formRow(
                  TextFormField(
                    controller:
                        fatherFirstNameController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Father First Name',
                    ),
                  ),
                  TextFormField(
                    controller:
                        fatherLastNameController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Father Last Name',
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                formRow(
                  TextFormField(
                    controller:
                        dateOfBirthController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Date of Birth',
                      hintText:
                          'YYYY-MM-DD',
                      prefixIcon: Icon(
                        Icons
                            .cake_outlined,
                      ),
                    ),
                  ),
                  TextFormField(
                    controller:
                        cnicController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'CNIC / National ID',
                      prefixIcon: Icon(
                        Icons
                            .credit_card_outlined,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                const _TeacherFormTitle(
                  title:
                      'Contact Information',
                  icon:
                      Icons.phone_outlined,
                ),

                const SizedBox(height: 14),

                formRow(
                  TextFormField(
                    controller:
                        phoneController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Phone Number',
                      prefixIcon: Icon(
                        Icons.phone_outlined,
                      ),
                    ),
                  ),
                  TextFormField(
                    controller:
                        whatsappController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'WhatsApp Number',
                      prefixIcon: Icon(
                        Icons.chat_outlined,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                formRow(
                  TextFormField(
                    controller:
                        emergencyController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Emergency Phone',
                      prefixIcon: Icon(
                        Icons
                            .emergency_outlined,
                      ),
                    ),
                  ),
                  TextFormField(
                    controller:
                        emailController,
                    decoration:
                        const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(
                        Icons
                            .email_outlined,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                TextFormField(
                  controller:
                      addressController,
                  maxLines: 2,
                  decoration:
                      const InputDecoration(
                    labelText: 'Address',
                    prefixIcon: Icon(
                      Icons
                          .location_on_outlined,
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                const _TeacherFormTitle(
                  title:
                      'Academic & Employment',
                  icon:
                      Icons.school_outlined,
                ),

                const SizedBox(height: 14),

                formRow(
                  TextFormField(
                    controller:
                        qualificationController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Qualification',
                      hintText:
                          'Example: M.Sc Physics',
                      prefixIcon: Icon(
                        Icons
                            .workspace_premium_outlined,
                      ),
                    ),
                  ),
                  TextFormField(
                    controller:
                        mainSubjectController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Main Subject',
                      hintText:
                          'Example: Physics',
                      prefixIcon: Icon(
                        Icons
                            .menu_book_outlined,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                formRow(
                  TextFormField(
                    controller:
                        joiningDateController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Joining Date',
                      hintText:
                          'YYYY-MM-DD',
                      prefixIcon: Icon(
                        Icons
                            .calendar_month_outlined,
                      ),
                    ),
                  ),
                  TextFormField(
                    controller:
                        salaryController,
                    keyboardType:
                        const TextInputType
                            .numberWithOptions(
                      decimal: true,
                    ),
                    validator:
                        salaryValidator,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Monthly Salary',
                      hintText:
                          'Example: 50000',
                      prefixIcon: Icon(
                        Icons
                            .payments_outlined,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                DropdownButtonFormField<
                    String>(
              isExpanded: true,
                  initialValue: status,
                  decoration:
                      const InputDecoration(
                    labelText:
                        'Employment Status',
                    prefixIcon: Icon(
                      Icons
                          .fact_check_outlined,
                    ),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'active',
                      child: Text(
                        'Active',
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'inactive',
                      child: Text(
                        'Inactive',
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'resigned',
                      child: Text(
                        'Resigned',
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'terminated',
                      child: Text(
                        'Terminated',
                      ),
                    ),
                  ],
                  onChanged: (value) {
                    setState(() {
                      status =
                          value ?? 'active';
                    });
                  },
                ),

                const SizedBox(height: 24),

                const _TeacherFormTitle(
                  title:
                      'Class Teacher Assignment',
                  icon:
                      Icons.class_outlined,
                ),

                const SizedBox(height: 8),

                CheckboxListTile(
                  contentPadding:
                      EdgeInsets.zero,
                  value:
                      isClassTeacher,
                  title: const Text(
                    'Assign as Class Teacher',
                  ),
                  subtitle: const Text(
                    'A class/section can have only one class teacher.',
                  ),
                  onChanged: (value) {
                    setState(() {
                      isClassTeacher =
                          value ?? false;

                      if (!isClassTeacher) {
                        selectedClassId =
                            null;

                        selectedSectionId =
                            null;

                        sectionOptions = [];
                      }
                    });
                  },
                ),

                if (isClassTeacher) ...[
                  const SizedBox(
                    height: 10,
                  ),

                  if (loadingClasses)
                    const LinearProgressIndicator()
                  else if (classOptions
                      .isEmpty)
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
                          0xFFFFF8E1,
                        ),
                        borderRadius:
                            BorderRadius.circular(
                          10,
                        ),
                      ),
                      child: const Text(
                        'No classes available. Create classes first.',
                      ),
                    )
                  else
                    formRow(
                      DropdownButtonFormField<
                          int>(
              isExpanded: true,
                        initialValue:
                            selectedClassId,
                        decoration:
                            const InputDecoration(
                          labelText:
                              'Class *',
                          prefixIcon: Icon(
                            Icons
                                .class_outlined,
                          ),
                        ),
                        items:
                            classOptions
                                .map(
                          (schoolClass) {
                            return DropdownMenuItem<
                                int>(
                              value:
                                  schoolClass.id,
                              child: Text(
                                schoolClass.name,
                              ),
                            );
                          },
                        ).toList(),
                        onChanged:
                            (value) async {
                          if (value ==
                              null) {
                            return;
                          }

                          setState(() {
                            selectedClassId =
                                value;

                            selectedSectionId =
                                null;

                            sectionOptions = [];
                          });

                          await loadSections(
                            value,
                          );
                        },
                      ),

                      loadingSections
                          ? const Center(
                              child:
                                  CircularProgressIndicator(),
                            )
                          : DropdownButtonFormField<
                              int>(
              isExpanded: true,
                              initialValue:
                                  selectedSectionId,
                              decoration:
                                  const InputDecoration(
                                labelText:
                                    'Section',
                                prefixIcon:
                                    Icon(
                                  Icons
                                      .segment_rounded,
                                ),
                              ),
                              items:
                                  sectionOptions
                                      .map(
                                (section) {
                                  return DropdownMenuItem<
                                      int>(
                                    value:
                                        section.id,
                                    child: Text(
                                      'Section ${section.name}',
                                    ),
                                  );
                                },
                              ).toList(),
                              onChanged:
                                  sectionOptions
                                          .isEmpty
                                      ? null
                                      : (value) {
                                          setState(
                                            () {
                                              selectedSectionId =
                                                  value;
                                            },
                                          );
                                        },
                            ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),

      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(context);
          },
          child: const Text(
            'Cancel',
          ),
        ),

        FilledButton.icon(
          onPressed:
              saveTeacher,
          icon: const Icon(
            Icons.save_outlined,
          ),
          label: Text(
            isEditing
                ? 'Update Teacher'
                : 'Save Teacher',
          ),
        ),
      ],
    );
  }
}

// =====================================================
// FORM RESULT
// =====================================================

class TeacherFormResult {
  final String employeeNo;

  final String firstName;
  final String lastName;

  final String fatherFirstName;
  final String fatherLastName;

  final String gender;
  final String dateOfBirth;

  final String cnicId;

  final String phone;
  final String whatsappNumber;
  final String emergencyPhone;
  final String email;

  final String address;

  final String qualification;
  final String mainSubject;

  final String joiningDate;

  final double monthlySalary;

  final String status;

  final bool isClassTeacher;

  final int? classId;
  final int? sectionId;

  const TeacherFormResult({
    required this.employeeNo,
    required this.firstName,
    required this.lastName,
    required this.fatherFirstName,
    required this.fatherLastName,
    required this.gender,
    required this.dateOfBirth,
    required this.cnicId,
    required this.phone,
    required this.whatsappNumber,
    required this.emergencyPhone,
    required this.email,
    required this.address,
    required this.qualification,
    required this.mainSubject,
    required this.joiningDate,
    required this.monthlySalary,
    required this.status,
    required this.isClassTeacher,
    required this.classId,
    required this.sectionId,
  });
}

// =====================================================
// CLASS OPTION
// =====================================================

class _TeacherClassOption {
  final int id;
  final String name;

  const _TeacherClassOption({
    required this.id,
    required this.name,
  });
}

// =====================================================
// SECTION OPTION
// =====================================================

class _TeacherSectionOption {
  final int id;
  final String name;

  const _TeacherSectionOption({
    required this.id,
    required this.name,
  });
}

// =====================================================
// FORM SECTION TITLE
// =====================================================

class _TeacherFormTitle extends StatelessWidget {
  final String title;
  final IconData icon;

  const _TeacherFormTitle({
    required this.title,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,
          size: 20,
          color: const Color(
            0xFF4F46E5,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(title, style: const TextStyle(fontSize: 17,fontWeight: FontWeight.bold))),
      ],
    );
  }
}

// =====================================================
// STATUS BADGE
// =====================================================

class _TeacherStatusBadge
    extends StatelessWidget {
  final String status;

  const _TeacherStatusBadge({
    required this.status,
  });

  String displayStatus() {
    switch (status) {
      case 'active':
        return 'ACTIVE';

      case 'inactive':
        return 'INACTIVE';

      case 'resigned':
        return 'RESIGNED';

      case 'terminated':
        return 'TERMINATED';

      default:
        return status.toUpperCase();
    }
  }

  @override
  Widget build(BuildContext context) {
    final active =
        status.toLowerCase() ==
            'active';

    return Container(
      padding:
          const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: active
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
        displayStatus(),
        style: TextStyle(
          fontSize: 10,
          fontWeight:
              FontWeight.bold,
          color: active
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

class _EmptyTeachers
    extends StatelessWidget {
  const _EmptyTeachers();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize:
            MainAxisSize.min,
        children: [
          Icon(
            Icons
                .person_outline_rounded,
            size: 70,
            color:
                Color(0xFFD1D5DB),
          ),
          SizedBox(height: 15),
          Text(
            'No teachers found',
            style: TextStyle(
              fontSize: 18,
              fontWeight:
                  FontWeight.w600,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Click Add Teacher to create the first teacher record.',
            style: TextStyle(
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }
}