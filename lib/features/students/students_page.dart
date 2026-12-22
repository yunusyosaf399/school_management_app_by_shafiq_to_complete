import 'package:flutter/material.dart';
import '../../widgets/adaptive_row.dart';

import '../../database/app_database.dart';

class StudentsPage extends StatefulWidget {
  const StudentsPage({super.key});

  @override
  State<StudentsPage> createState() => _StudentsPageState();
}

class _StudentsPageState extends State<StudentsPage> {
  final _workspace = AppDatabase.instance;
  final searchController = TextEditingController();

  List<Map<String, Object?>> students = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    loadStudents();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  String combineNames(
    String first,
    String last,
  ) {
    return [
      first.trim(),
      last.trim(),
    ].where((name) => name.isNotEmpty).join(' ');
  }

  String studentDisplayName(
    Map<String, Object?> student,
  ) {
    final first =
        student['student_first_name']?.toString() ?? '';

    final last =
        student['student_last_name']?.toString() ?? '';

    final name = combineNames(first, last);

    if (name.isNotEmpty) {
      return name;
    }

    return student['student_name']?.toString() ?? '';
  }

  String fatherDisplayName(
    Map<String, Object?> student,
  ) {
    final first =
        student['father_first_name']?.toString() ?? '';

    final last =
        student['father_last_name']?.toString() ?? '';

    final name = combineNames(first, last);

    if (name.isNotEmpty) {
      return name;
    }

    return student['father_name']?.toString() ?? '';
  }

  Future<void> loadStudents() async {
    setState(() {
      isLoading = true;
    });

    try {
      final result =
          await _workspace.getStudents(
        search: searchController.text,
      );

      if (!mounted) return;

      setState(() {
        students = result;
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
            'Failed to load students: $e',
          ),
        ),
      );
    }
  }

  Future<void> addStudent() async {
    final studentData =
        await showDialog<Map<String, String>>(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        return const StudentFormDialog();
      },
    );

    if (studentData == null) return;

    try {
      await _workspace.addStudent(
        admissionNo:
            studentData['admissionNo']!,
        studentFirstName:
            studentData['studentFirstName']!,
        studentLastName:
            studentData['studentLastName'] ?? '',
        fatherFirstName:
            studentData['fatherFirstName']!,
        fatherLastName:
            studentData['fatherLastName'] ?? '',
        className:
            studentData['className']!,
        section:
            studentData['section'] ?? '',
        rollNo:
            studentData['rollNo'] ?? '',
        registrationNo:
            studentData['registrationNo'] ?? '',
        dateOfBirth:
            studentData['dateOfBirth'] ?? '',
        gender:
            studentData['gender'] ?? '',
        bloodGroup:
            studentData['bloodGroup'] ?? '',
        religion:
            studentData['religion'] ?? '',
        nationality:
            studentData['nationality'] ?? '',
        phone:
            studentData['phone'] ?? '',
        whatsappNumber:
            studentData['whatsappNumber'] ?? '',
        emergencyPhone:
            studentData['emergencyPhone'] ?? '',
        address:
            studentData['address'] ?? '',
        previousSchool:
            studentData['previousSchool'] ?? '',
        admissionDate:
            studentData['admissionDate'] ?? '',
        status:
            studentData['status'] ?? 'active',
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Student added successfully.',
          ),
        ),
      );

      await loadStudents();
    } catch (e) {
      if (!mounted) return;

      String message =
          'Failed to add student.';

      if (e
          .toString()
          .contains('UNIQUE constraint failed')) {
        message =
            'This admission number already exists.';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
    }
  }

  Future<void> editStudent(
    Map<String, Object?> student,
  ) async {
    final studentData =
        await showDialog<Map<String, String>>(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        return StudentFormDialog(
          student: student,
        );
      },
    );

    if (studentData == null) return;

    final studentId = student['id'] as int;

    final studentFullName = combineNames(
      studentData['studentFirstName']!,
      studentData['studentLastName'] ?? '',
    );

    final fatherFullName = combineNames(
      studentData['fatherFirstName']!,
      studentData['fatherLastName'] ?? '',
    );

    try {
      await _workspace.updateStudent(
        studentId,
        {
          'admission_no':
              studentData['admissionNo'],
          'roll_no':
              studentData['rollNo'],
          'registration_no':
              studentData['registrationNo'],

          'student_first_name':
              studentData['studentFirstName'],
          'student_last_name':
              studentData['studentLastName'],

          'father_first_name':
              studentData['fatherFirstName'],
          'father_last_name':
              studentData['fatherLastName'],

          'student_name':
              studentFullName,
          'father_name':
              fatherFullName,

          'class_name':
              studentData['className'],
          'section':
              studentData['section'],

          'date_of_birth':
              studentData['dateOfBirth'],
          'gender':
              studentData['gender'],
          'blood_group':
              studentData['bloodGroup'],
          'religion':
              studentData['religion'],
          'nationality':
              studentData['nationality'],

          'phone':
              studentData['phone'],
          'whatsapp_number':
              studentData['whatsappNumber'],
          'emergency_phone':
              studentData['emergencyPhone'],

          'parent_phone':
              studentData['whatsappNumber'],
          'emergency_contact':
              studentData['emergencyPhone'],

          'address':
              studentData['address'],
          'previous_school':
              studentData['previousSchool'],
          'admission_date':
              studentData['admissionDate'],
          'status':
              studentData['status'],
        },
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Student updated successfully.',
          ),
        ),
      );

      await loadStudents();
    } catch (e) {
      if (!mounted) return;

      String message =
          'Failed to update student.';

      if (e
          .toString()
          .contains('UNIQUE constraint failed')) {
        message =
            'This admission number belongs to another student.';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
    }
  }

  Future<void> deleteStudent(
    int studentId,
    String studentName,
  ) async {
    final confirmed =
        await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'Delete Student',
          ),
          content: Text(
            'Are you sure you want to delete "$studentName"?',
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
      await _workspace
          .deleteStudent(studentId);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Student deleted successfully.',
          ),
        ),
      );

      await loadStudents();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Failed to delete student: $e',
          ),
        ),
      );
    }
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
                  Text('Students', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
                  SizedBox(height: 4), Text('Manage admissions, academic records and parent contacts', style: TextStyle(color: Colors.grey)),
                ])),
                FilledButton.icon(onPressed: addStudent, icon: const Icon(Icons.person_add_alt_1_rounded), label: const Text('Add Student')),
              ]),
          ),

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
                                loadStudents();
                              },
                              decoration:
                                  InputDecoration(
                                hintText:
                                    'Search student, father, admission no, class or WhatsApp...',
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

                                              loadStudents();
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
                            onPressed:
                                loadStudents,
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
                          : students.isEmpty
                              ? const _EmptyStudents()
                              : MediaQuery.sizeOf(context).width < 700 ? ListView.builder(
    itemCount: students.length, itemBuilder: (context,index) {
      final student = students[index];
      return Card(margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 5), child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(studentDisplayName(student), style: const TextStyle(fontWeight: FontWeight.bold)),
        Text('Admission: ${student['admission_no']} • ${student['class_name']} ${student['section'] ?? ''}'),
        Text('Father: ${fatherDisplayName(student)}'),
        Wrap(children: [
          TextButton.icon(onPressed: () => editStudent(student), icon: const Icon(Icons.edit), label: const Text('Edit')),
          TextButton.icon(onPressed: () => deleteStudent(student['id'] as int, studentDisplayName(student)), icon: const Icon(Icons.delete_outline), label: const Text('Delete')),
        ]),
      ])));
    }) : SingleChildScrollView(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: DataTable(
                                      headingRowHeight: 54,
                                      dataRowMinHeight: 58,
                                      dataRowMaxHeight: 66,
                                      columns: const [
                                        DataColumn(
                                          label: Text(
                                            'Admission No',
                                          ),
                                        ),
                                        DataColumn(
                                          label: Text(
                                            'Student Name',
                                          ),
                                        ),
                                        DataColumn(
                                          label: Text(
                                            'Father Name',
                                          ),
                                        ),
                                        DataColumn(
                                          label: Text(
                                            'Class',
                                          ),
                                        ),
                                        DataColumn(
                                          label: Text(
                                            'Section',
                                          ),
                                        ),
                                        DataColumn(
                                          label: Text(
                                            'Roll No',
                                          ),
                                        ),
                                        DataColumn(
                                          label: Text(
                                            'WhatsApp',
                                          ),
                                        ),
                                        DataColumn(
                                          label: Text(
                                            'Emergency Phone',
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
                                      rows: students.map(
                                        (student) {
                                          final studentId =
                                              student['id']
                                                  as int;

                                          final studentName =
                                              studentDisplayName(
                                            student,
                                          );

                                          final fatherName =
                                              fatherDisplayName(
                                            student,
                                          );

                                          return DataRow(
                                            cells: [
                                              DataCell(
                                                Text(
                                                  student['admission_no']
                                                          ?.toString() ??
                                                      '',
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  studentName,
                                                  style:
                                                      const TextStyle(
                                                    fontWeight:
                                                        FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  fatherName,
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  student['class_name']
                                                          ?.toString() ??
                                                      '',
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  student['section']
                                                          ?.toString() ??
                                                      '',
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  student['roll_no']
                                                          ?.toString() ??
                                                      '',
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  student['whatsapp_number']
                                                          ?.toString() ??
                                                      '',
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  student['emergency_phone']
                                                          ?.toString() ??
                                                      '',
                                                ),
                                              ),
                                              DataCell(
                                                _StatusBadge(
                                                  status:
                                                      student['status']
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
                                                          'Edit Student',
                                                      onPressed:
                                                          () {
                                                        editStudent(
                                                          student,
                                                        );
                                                      },
                                                      icon:
                                                          const Icon(
                                                        Icons.edit_outlined,
                                                      ),
                                                    ),
                                                    IconButton(
                                                      tooltip:
                                                          'Delete Student',
                                                      onPressed:
                                                          () {
                                                        deleteStudent(
                                                          studentId,
                                                          studentName,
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
// STUDENT FORM
// =====================================================

class StudentFormDialog extends StatefulWidget {
  final Map<String, Object?>? student;

  const StudentFormDialog({
    super.key,
    this.student,
  });

  @override
  State<StudentFormDialog> createState() =>
      _StudentFormDialogState();
}

class _StudentFormDialogState
    extends State<StudentFormDialog> {
  final _workspace = AppDatabase.instance;
  final formKey = GlobalKey<FormState>();

  late final TextEditingController
      studentFirstNameController;

  late final TextEditingController
      studentLastNameController;

  late final TextEditingController
      fatherFirstNameController;

  late final TextEditingController
      fatherLastNameController;

  late final TextEditingController
      admissionNoController;

  late final TextEditingController
      rollNoController;

  late final TextEditingController
      registrationNoController;

  late final TextEditingController
      dateOfBirthController;

  late final TextEditingController
      bloodGroupController;

  late final TextEditingController
      religionController;

  late final TextEditingController
      nationalityController;

  late final TextEditingController
      phoneController;

  late final TextEditingController
      whatsappController;

  late final TextEditingController
      emergencyPhoneController;

  late final TextEditingController
      admissionDateController;

  late final TextEditingController
      previousSchoolController;

  late final TextEditingController
      addressController;

  List<_ClassOption> classOptions = [];
  List<String> sectionOptions = [];

  int? selectedClassId;
  String? selectedClassName;
  String? selectedSection;

  bool loadingClasses = true;
  bool loadingSections = false;

  String gender = '';
  String status = 'active';

  bool get isEditing =>
      widget.student != null;

  String valueOf(String key) {
    return widget.student?[key]
            ?.toString() ??
        '';
  }

  @override
  void initState() {
    super.initState();

    var studentFirst =
        valueOf('student_first_name');

    var studentLast =
        valueOf('student_last_name');

    var fatherFirst =
        valueOf('father_first_name');

    var fatherLast =
        valueOf('father_last_name');

    if (studentFirst.isEmpty &&
        valueOf('student_name').isNotEmpty) {
      studentFirst =
          valueOf('student_name');
    }

    if (fatherFirst.isEmpty &&
        valueOf('father_name').isNotEmpty) {
      fatherFirst =
          valueOf('father_name');
    }

    studentFirstNameController =
        TextEditingController(
      text: studentFirst,
    );

    studentLastNameController =
        TextEditingController(
      text: studentLast,
    );

    fatherFirstNameController =
        TextEditingController(
      text: fatherFirst,
    );

    fatherLastNameController =
        TextEditingController(
      text: fatherLast,
    );

    admissionNoController =
        TextEditingController(
      text: valueOf('admission_no'),
    );

    rollNoController =
        TextEditingController(
      text: valueOf('roll_no'),
    );

    registrationNoController =
        TextEditingController(
      text: valueOf('registration_no'),
    );

    dateOfBirthController =
        TextEditingController(
      text: valueOf('date_of_birth'),
    );

    bloodGroupController =
        TextEditingController(
      text: valueOf('blood_group'),
    );

    religionController =
        TextEditingController(
      text: valueOf('religion'),
    );

    nationalityController =
        TextEditingController(
      text: valueOf('nationality'),
    );

    phoneController =
        TextEditingController(
      text: valueOf('phone'),
    );

    whatsappController =
        TextEditingController(
      text: valueOf('whatsapp_number').isNotEmpty
          ? valueOf('whatsapp_number')
          : valueOf('parent_phone'),
    );

    emergencyPhoneController =
        TextEditingController(
      text: valueOf('emergency_phone').isNotEmpty
          ? valueOf('emergency_phone')
          : valueOf('emergency_contact'),
    );

    admissionDateController =
        TextEditingController(
      text: valueOf('admission_date'),
    );

    previousSchoolController =
        TextEditingController(
      text: valueOf('previous_school'),
    );

    addressController =
        TextEditingController(
      text: valueOf('address'),
    );

    gender = valueOf('gender');

    final oldStatus =
        valueOf('status');

    if (oldStatus.isNotEmpty) {
      status = oldStatus;
    }

    selectedClassName =
        valueOf('class_name').isEmpty
            ? null
            : valueOf('class_name');

    selectedSection =
        valueOf('section').isEmpty
            ? null
            : valueOf('section');

    loadClasses();
  }

  Future<void> loadClasses() async {
    try {
      final result =
          await _workspace.getClasses();

      final options = result.map(
        (item) {
          return _ClassOption(
            id: item['id'] as int,
            name:
                item['class_name']
                        ?.toString() ??
                    '',
          );
        },
      ).where(
        (item) => item.name.isNotEmpty,
      ).toList();

      int? matchedId;

      if (selectedClassName != null) {
        for (final option in options) {
          if (option.name.toLowerCase() ==
              selectedClassName!
                  .toLowerCase()) {
            matchedId = option.id;
            break;
          }
        }

        // Keeps old student records editable
        // if their class was created manually.
        if (matchedId == null &&
            selectedClassName!.isNotEmpty) {
          options.add(
            _ClassOption(
              id: -1,
              name: selectedClassName!,
            ),
          );

          matchedId = -1;
        }
      }

      if (!mounted) return;

      setState(() {
        classOptions = options;
        selectedClassId = matchedId;
        loadingClasses = false;
      });

      if (matchedId != null &&
          matchedId > 0) {
        await loadSections(
          matchedId,
          keepCurrentSection: true,
        );
      } else if (selectedSection != null &&
          selectedSection!.isNotEmpty) {
        setState(() {
          sectionOptions = [
            selectedSection!,
          ];
        });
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
    bool keepCurrentSection = false,
  }) async {
    if (classId <= 0) {
      return;
    }

    setState(() {
      loadingSections = true;
    });

    final result =
        await _workspace
            .getSectionsForClass(classId);

    final sections = result
        .map(
          (item) =>
              item['section_name']
                  ?.toString() ??
              '',
        )
        .where(
          (section) =>
              section.isNotEmpty,
        )
        .toList();

    if (!mounted) return;

    String? newSelectedSection =
        selectedSection;

    if (!keepCurrentSection ||
        newSelectedSection == null ||
        !sections.contains(
          newSelectedSection,
        )) {
      newSelectedSection = null;
    }

    setState(() {
      sectionOptions = sections;
      selectedSection =
          newSelectedSection;
      loadingSections = false;
    });
  }

  @override
  void dispose() {
    studentFirstNameController.dispose();
    studentLastNameController.dispose();
    fatherFirstNameController.dispose();
    fatherLastNameController.dispose();
    admissionNoController.dispose();
    rollNoController.dispose();
    registrationNoController.dispose();
    dateOfBirthController.dispose();
    bloodGroupController.dispose();
    religionController.dispose();
    nationalityController.dispose();
    phoneController.dispose();
    whatsappController.dispose();
    emergencyPhoneController.dispose();
    admissionDateController.dispose();
    previousSchoolController.dispose();
    addressController.dispose();

    super.dispose();
  }

  String? requiredField(String? value) {
    if (value == null ||
        value.trim().isEmpty) {
      return 'Required';
    }

    return null;
  }

  void saveStudent() {
    if (!formKey.currentState!.validate()) {
      return;
    }

    if (selectedClassName == null ||
        selectedClassName!.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(
        const SnackBar(
          content: Text(
            'Please select a class.',
          ),
        ),
      );
      return;
    }

    Navigator.pop(
      context,
      <String, String>{
        'studentFirstName':
            studentFirstNameController
                .text
                .trim(),

        'studentLastName':
            studentLastNameController
                .text
                .trim(),

        'fatherFirstName':
            fatherFirstNameController
                .text
                .trim(),

        'fatherLastName':
            fatherLastNameController
                .text
                .trim(),

        'admissionNo':
            admissionNoController
                .text
                .trim(),

        'rollNo':
            rollNoController
                .text
                .trim(),

        'registrationNo':
            registrationNoController
                .text
                .trim(),

        'className':
            selectedClassName!,

        'section':
            selectedSection ?? '',

        'dateOfBirth':
            dateOfBirthController
                .text
                .trim(),

        'gender':
            gender,

        'bloodGroup':
            bloodGroupController
                .text
                .trim(),

        'religion':
            religionController
                .text
                .trim(),

        'nationality':
            nationalityController
                .text
                .trim(),

        'phone':
            phoneController
                .text
                .trim(),

        'whatsappNumber':
            whatsappController
                .text
                .trim(),

        'emergencyPhone':
            emergencyPhoneController
                .text
                .trim(),

        'admissionDate':
            admissionDateController
                .text
                .trim(),

        'previousSchool':
            previousSchoolController
                .text
                .trim(),

        'address':
            addressController
                .text
                .trim(),

        'status':
            status,
      },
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
            ? 'Edit Student'
            : 'Add New Student',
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
                const _FormSectionTitle(
                  title:
                      'Student Information',
                  icon:
                      Icons.person_outline,
                ),

                const SizedBox(height: 14),

                formRow(
                  TextFormField(
                    controller:
                        studentFirstNameController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Student First Name *',
                      prefixIcon: Icon(
                        Icons.person_outline,
                      ),
                    ),
                    validator:
                        requiredField,
                  ),
                  TextFormField(
                    controller:
                        studentLastNameController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Student Last Name',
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
                          'Father First Name *',
                      prefixIcon: Icon(
                        Icons
                            .supervisor_account_outlined,
                      ),
                    ),
                    validator:
                        requiredField,
                  ),
                  TextFormField(
                    controller:
                        fatherLastNameController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Father Last Name',
                      prefixIcon: Icon(
                        Icons
                            .supervisor_account_outlined,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 22),

                const _FormSectionTitle(
                  title:
                      'Academic Information',
                  icon:
                      Icons.school_outlined,
                ),

                const SizedBox(height: 14),

                formRow(
                  TextFormField(
                    controller:
                        admissionNoController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Admission No *',
                      prefixIcon: Icon(
                        Icons.badge_outlined,
                      ),
                    ),
                    validator:
                        requiredField,
                  ),
                  TextFormField(
                    controller:
                        rollNoController,
                    decoration:
                        const InputDecoration(
                      labelText: 'Roll No',
                      prefixIcon: Icon(
                        Icons.numbers_rounded,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                if (loadingClasses)
                  const LinearProgressIndicator()
                else if (classOptions.isEmpty)
                  Container(
                    width: double.infinity,
                    padding:
                        const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color:
                          const Color(0xFFFFF8E1),
                      borderRadius:
                          BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'No classes have been created. Go to Classes and create a class first.',
                    ),
                  )
                else
                  formRow(
                    DropdownButtonFormField<int>(
              isExpanded: true,
                      initialValue:
                          selectedClassId,
                      decoration:
                          const InputDecoration(
                        labelText: 'Class *',
                        prefixIcon: Icon(
                          Icons.class_outlined,
                        ),
                      ),
                      items: classOptions
                          .map(
                            (schoolClass) =>
                                DropdownMenuItem<int>(
                              value:
                                  schoolClass.id,
                              child: Text(
                                schoolClass.name,
                              ),
                            ),
                          )
                          .toList(),
                      validator: (value) {
                        if (value == null) {
                          return 'Class is required';
                        }

                        return null;
                      },
                      onChanged: (classId) async {
                        if (classId == null) {
                          return;
                        }

                        final selected =
                            classOptions
                                .firstWhere(
                          (item) =>
                              item.id ==
                              classId,
                        );

                        setState(() {
                          selectedClassId =
                              classId;

                          selectedClassName =
                              selected.name;

                          selectedSection =
                              null;

                          sectionOptions = [];
                        });

                        if (classId > 0) {
                          await loadSections(
                            classId,
                          );
                        }
                      },
                    ),

                    loadingSections
                        ? const Center(
                            child:
                                CircularProgressIndicator(),
                          )
                        : DropdownButtonFormField<
                            String>(
              isExpanded: true,
                            initialValue:
                                sectionOptions.contains(
                              selectedSection,
                            )
                                    ? selectedSection
                                    : null,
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
                            items: sectionOptions
                                .map(
                                  (section) =>
                                      DropdownMenuItem<
                                          String>(
                                    value:
                                        section,
                                    child: Text(
                                      'Section $section',
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged:
                                sectionOptions
                                        .isEmpty
                                    ? null
                                    : (value) {
                                        setState(
                                          () {
                                            selectedSection =
                                                value;
                                          },
                                        );
                                      },
                          ),
                  ),

                const SizedBox(height: 14),

                formRow(
                  TextFormField(
                    controller:
                        registrationNoController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Registration No',
                      prefixIcon: Icon(
                        Icons
                            .app_registration_outlined,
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
                        child: Text('Male'),
                      ),
                      DropdownMenuItem(
                        value: 'Female',
                        child:
                            Text('Female'),
                      ),
                      DropdownMenuItem(
                        value: 'Other',
                        child:
                            Text('Other'),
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
                        dateOfBirthController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Date of Birth',
                      hintText:
                          'YYYY-MM-DD',
                      prefixIcon: Icon(
                        Icons.cake_outlined,
                      ),
                    ),
                  ),
                  TextFormField(
                    controller:
                        bloodGroupController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Blood Group',
                      prefixIcon: Icon(
                        Icons
                            .bloodtype_outlined,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                formRow(
                  TextFormField(
                    controller:
                        religionController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Religion',
                    ),
                  ),
                  TextFormField(
                    controller:
                        nationalityController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Nationality',
                      prefixIcon: Icon(
                        Icons.public_outlined,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 22),

                const _FormSectionTitle(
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
                          'Student Phone',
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
                          'Parent WhatsApp Number',
                      hintText:
                          '+92 300 1234567',
                      prefixIcon: Icon(
                        Icons.chat_outlined,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                TextFormField(
                  controller:
                      emergencyPhoneController,
                  decoration:
                      const InputDecoration(
                    labelText:
                        'Emergency Phone Number',
                    prefixIcon: Icon(
                      Icons.emergency_outlined,
                    ),
                  ),
                ),

                const SizedBox(height: 22),

                const _FormSectionTitle(
                  title:
                      'Admission & Status',
                  icon:
                      Icons.fact_check_outlined,
                ),

                const SizedBox(height: 14),

                formRow(
                  TextFormField(
                    controller:
                        admissionDateController,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Admission Date',
                      hintText:
                          'YYYY-MM-DD',
                      prefixIcon: Icon(
                        Icons
                            .calendar_month_outlined,
                      ),
                    ),
                  ),
                  DropdownButtonFormField<
                      String>(
              isExpanded: true,
                    initialValue: status,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Student Status',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'active',
                        child:
                            Text('Active'),
                      ),
                      DropdownMenuItem(
                        value: 'inactive',
                        child:
                            Text('Inactive'),
                      ),
                      DropdownMenuItem(
                        value:
                            'passed_out',
                        child:
                            Text('Passed Out'),
                      ),
                      DropdownMenuItem(
                        value:
                            'left_school',
                        child:
                            Text('Left School'),
                      ),
                    ],
                    onChanged: (value) {
                      setState(() {
                        status =
                            value ?? 'active';
                      });
                    },
                  ),
                ),

                const SizedBox(height: 14),

                TextFormField(
                  controller:
                      previousSchoolController,
                  decoration:
                      const InputDecoration(
                    labelText:
                        'Previous School',
                    prefixIcon: Icon(
                      Icons.school_outlined,
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                TextFormField(
                  controller:
                      addressController,
                  maxLines: 3,
                  decoration:
                      const InputDecoration(
                    labelText:
                        'Home Address',
                    prefixIcon: Icon(
                      Icons
                          .location_on_outlined,
                    ),
                  ),
                ),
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
          child:
              const Text('Cancel'),
        ),

        FilledButton.icon(
          onPressed:
              classOptions.isEmpty
                  ? null
                  : saveStudent,
          icon: const Icon(
            Icons.save_outlined,
          ),
          label: Text(
            isEditing
                ? 'Update Student'
                : 'Save Student',
          ),
        ),
      ],
    );
  }
}

// =====================================================
// CLASS OPTION
// =====================================================

class _ClassOption {
  final int id;
  final String name;

  const _ClassOption({
    required this.id,
    required this.name,
  });
}

// =====================================================
// FORM TITLE
// =====================================================

class _FormSectionTitle extends StatelessWidget {
  final String title;
  final IconData icon;

  const _FormSectionTitle({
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
          color: const Color(0xFF4F46E5),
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

class _StatusBadge extends StatelessWidget {
  final String status;

  const _StatusBadge({
    required this.status,
  });

  String readableStatus() {
    switch (status.toLowerCase()) {
      case 'passed_out':
        return 'PASSED OUT';

      case 'left_school':
        return 'LEFT SCHOOL';

      default:
        return status.toUpperCase();
    }
  }

  @override
  Widget build(BuildContext context) {
    final active =
        status.toLowerCase() == 'active';

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: active
            ? const Color(0xFFE8F5E9)
            : const Color(0xFFFFEBEE),
        borderRadius:
            BorderRadius.circular(20),
      ),
      child: Text(
        readableStatus(),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: active
              ? const Color(0xFF2E7D32)
              : const Color(0xFFC62828),
        ),
      ),
    );
  }
}

// =====================================================
// EMPTY STATE
// =====================================================

class _EmptyStudents extends StatelessWidget {
  const _EmptyStudents();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.groups_outlined,
            size: 70,
            color: Color(0xFFD1D5DB),
          ),
          SizedBox(height: 15),
          Text(
            'No students found',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Click Add Student to create the first student record.',
            style: TextStyle(
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }
}