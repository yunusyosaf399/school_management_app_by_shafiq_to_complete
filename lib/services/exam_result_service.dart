import '../database/app_database.dart';

class ExamResultService {
  ExamResultService._(this._appDatabase);

  static final _instances = Expando<ExamResultService>();

  static ExamResultService get instance {
    final app = AppDatabase.instance;
    return _instances[app] ??= ExamResultService._(app);
  }

  final AppDatabase _appDatabase;

  // =====================================================
  // GET CLASSES
  // =====================================================

  Future<List<Map<String, Object?>>>
      getClasses() async {
    final db =
        await _appDatabase.database;

    final schoolId =
        await _appDatabase.getSchoolId();

    if (schoolId == null) {
      return [];
    }

    return db.query(
      'school_classes',
      where: '''
        school_id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        schoolId,
      ],
      orderBy:
          'sort_order ASC, class_name COLLATE NOCASE ASC',
    );
  }

  // =====================================================
  // GET SECTIONS
  // =====================================================

  Future<List<Map<String, Object?>>>
      getSectionsForClass(
    int classId,
  ) async {
    final db =
        await _appDatabase.database;

    return db.query(
      'class_sections',
      where: '''
        class_id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        classId,
      ],
      orderBy:
          'section_name COLLATE NOCASE ASC',
    );
  }

  // =====================================================
  // GET TERM
  // =====================================================

  Future<Map<String, Object?>?> getTerm(
    int termId,
  ) async {
    final db =
        await _appDatabase.database;

    final rows =
        await db.query(
      'exam_terms',
      where: '''
        id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        termId,
      ],
      limit:
          1,
    );

    if (rows.isEmpty) {
      return null;
    }

    return rows.first;
  }

  // =====================================================
  // GET STUDENTS
  // =====================================================

  Future<List<Map<String, Object?>>>
      getStudentsForClass({
    required int classId,
    int? sectionId,
  }) async {
    final db =
        await _appDatabase.database;

    final schoolId =
        await _appDatabase.getSchoolId();

    if (schoolId == null) {
      return [];
    }

    final classRows =
        await db.query(
      'school_classes',
      columns: [
        'class_name',
      ],
      where: '''
        id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        classId,
      ],
      limit:
          1,
    );

    if (classRows.isEmpty) {
      return [];
    }

    final className =
        classRows.first['class_name']
                ?.toString() ??
            '';

    String? sectionName;

    if (sectionId != null &&
        sectionId > 0) {
      final sectionRows =
          await db.query(
        'class_sections',
        columns: [
          'section_name',
        ],
        where: '''
          id = ?
          AND deleted_at IS NULL
        ''',
        whereArgs: [
          sectionId,
        ],
        limit:
            1,
      );

      if (sectionRows.isNotEmpty) {
        sectionName =
            sectionRows.first[
                    'section_name']
                ?.toString();
      }
    }

    final where =
        <String>[
      'school_id = ?',
      'class_name = ?',
      'deleted_at IS NULL',
      "LOWER(COALESCE(status, 'active')) = 'active'",
    ];

    final args =
        <Object?>[
      schoolId,
      className,
    ];

    if (sectionName != null &&
        sectionName.trim().isNotEmpty) {
      where.add(
        'section = ?',
      );

      args.add(
        sectionName,
      );
    }

    return db.query(
      'students',
      where:
          where.join(
        ' AND ',
      ),
      whereArgs:
          args,
      orderBy: '''
        roll_no COLLATE NOCASE ASC,
        student_name COLLATE NOCASE ASC
      ''',
    );
  }

  // =====================================================
  // GET TERM SUBJECTS
  // =====================================================

  Future<List<Map<String, Object?>>>
      getTermSubjects({
    required int termId,
    required int classId,
  }) async {
    final db =
        await _appDatabase.database;

    return db.rawQuery(
      '''
      SELECT
        es.id AS exam_schedule_id,
        es.subject_id,
        es.total_marks,
        es.pass_marks,
        es.exam_date,

        s.subject_name,
        s.subject_code

      FROM exam_schedules es

      INNER JOIN subjects s
        ON s.id = es.subject_id

      WHERE es.term_id = ?
      AND es.class_id = ?
      AND es.deleted_at IS NULL
      AND s.deleted_at IS NULL

      ORDER BY
        s.subject_name COLLATE NOCASE ASC
      ''',
      [
        termId,
        classId,
      ],
    );
  }

  // =====================================================
  // GET CLASS TERM RESULT
  // =====================================================

  Future<List<StudentTermResult>>
      getClassTermResults({
    required int termId,
    required int classId,
    int? sectionId,
  }) async {
    final term =
        await getTerm(
      termId,
    );

    if (term == null) {
      throw Exception(
        'Exam term was not found.',
      );
    }

    final subjects =
        await getTermSubjects(
      termId:
          termId,
      classId:
          classId,
    );

    if (subjects.isEmpty) {
      throw Exception(
        'No exam schedule exists for this class and term.',
      );
    }

    final students =
        await getStudentsForClass(
      classId:
          classId,
      sectionId:
          sectionId,
    );

    if (students.isEmpty) {
      return [];
    }

    final result =
        <StudentTermResult>[];

    for (final student in students) {
      final studentId =
          _toInt(
        student['id'],
      );

      if (studentId == null) {
        continue;
      }

      final studentResult =
          await _calculateStudentResult(
        student:
            student,
        term:
            term,
        subjects:
            subjects,
        termId:
            termId,
        classId:
            classId,
        studentId:
            studentId,
      );

      result.add(
        studentResult,
      );
    }

    _assignPositions(
      result,
    );

    return result;
  }

  // =====================================================
  // CALCULATE ONE STUDENT
  // =====================================================

  Future<StudentTermResult>
      _calculateStudentResult({
    required Map<String, Object?> student,
    required Map<String, Object?> term,
    required List<Map<String, Object?>>
        subjects,
    required int termId,
    required int classId,
    required int studentId,
  }) async {
    final db =
        await _appDatabase.database;

    final subjectResults =
        <StudentSubjectResult>[];

    double totalMarks = 0;
    double obtainedMarks = 0;

    bool failedAnySubject = false;
    bool hasMissingMarks = false;

    int absentSubjects = 0;
    int exemptSubjects = 0;

    for (final subject in subjects) {
      final subjectId =
          _toInt(
        subject['subject_id'],
      );

      if (subjectId == null) {
        continue;
      }

      final subjectTotal =
          _toDouble(
        subject['total_marks'],
      );

      final subjectPass =
          _toDouble(
        subject['pass_marks'],
      );

      final rows =
          await db.query(
        'exam_marks',
        where: '''
          term_id = ?
          AND class_id = ?
          AND subject_id = ?
          AND student_id = ?
          AND deleted_at IS NULL
        ''',
        whereArgs: [
          termId,
          classId,
          subjectId,
          studentId,
        ],
        limit:
            1,
      );

      String examStatus = 'missing';
      double? obtained;
      String remarks = '';
      String submissionStatus =
          'draft';

      if (rows.isNotEmpty) {
        final mark =
            rows.first;

        examStatus =
            mark['student_status']
                    ?.toString() ??
                'present';

        submissionStatus =
            mark['submission_status']
                    ?.toString() ??
                'draft';

        remarks =
            mark['remarks']
                    ?.toString() ??
                '';

        if (examStatus ==
            'present') {
          obtained =
              mark['obtained_marks'] ==
                      null
                  ? null
                  : _toDouble(
                      mark[
                          'obtained_marks'],
                    );
        }
      }

      bool subjectPassed = false;

      if (examStatus ==
          'exempt') {
        exemptSubjects++;

        subjectPassed = true;
      } else {
        totalMarks +=
            subjectTotal;

        if (examStatus ==
            'absent') {
          absentSubjects++;

          failedAnySubject = true;

          obtained = 0;
        } else if (examStatus ==
            'present') {
          if (obtained ==
              null) {
            hasMissingMarks =
                true;
          } else {
            obtainedMarks +=
                obtained;

            subjectPassed =
                obtained >=
                    subjectPass;

            if (!subjectPassed) {
              failedAnySubject =
                  true;
            }
          }
        } else {
          hasMissingMarks = true;
        }
      }

      final percentage =
          examStatus ==
                      'exempt' ||
                  obtained ==
                      null ||
                  subjectTotal <=
                      0
              ? null
              : (obtained /
                      subjectTotal) *
                  100;

      subjectResults.add(
        StudentSubjectResult(
          subjectId:
              subjectId,
          subjectName:
              subject[
                          'subject_name']
                      ?.toString() ??
                  '',
          subjectCode:
              subject[
                          'subject_code']
                      ?.toString() ??
                  '',
          totalMarks:
              subjectTotal,
          passMarks:
              subjectPass,
          obtainedMarks:
              obtained,
          examStatus:
              examStatus,
          submissionStatus:
              submissionStatus,
          passed:
              subjectPassed,
          percentage:
              percentage,
          grade:
              percentage == null
                  ? examStatus ==
                          'exempt'
                      ? 'Exempt'
                      : '-'
                  : gradeForPercentage(
                      percentage,
                    ),
          remarks:
              remarks,
        ),
      );
    }

    final percentage =
        totalMarks <= 0
            ? 0.0
            : (obtainedMarks /
                    totalMarks) *
                100;

    String resultStatus;

    if (hasMissingMarks) {
      resultStatus =
          'incomplete';
    } else if (failedAnySubject) {
      resultStatus =
          'fail';
    } else {
      resultStatus =
          'pass';
    }

    final attendance =
        await getStudentTermAttendance(
      studentId:
          studentId,
      termId:
          termId,
    );

    return StudentTermResult(
      studentId:
          studentId,
      studentName:
          student['student_name']
                  ?.toString() ??
              '',
      fatherName:
          student['father_name']
                  ?.toString() ??
              '',
      rollNo:
          student['roll_no']
                  ?.toString() ??
              '',
      admissionNo:
          student['admission_no']
                  ?.toString() ??
              '',
      className:
          student['class_name']
                  ?.toString() ??
              '',
      sectionName:
          student['section']
                  ?.toString() ??
              '',
      totalMarks:
          totalMarks,
      obtainedMarks:
          obtainedMarks,
      percentage:
          percentage,
      grade:
          resultStatus ==
                  'incomplete'
              ? '-'
              : gradeForPercentage(
                  percentage,
                ),
      resultStatus:
          resultStatus,
      position:
          null,
      absentSubjects:
          absentSubjects,
      exemptSubjects:
          exemptSubjects,
      attendance:
          attendance,
      subjects:
          subjectResults,
    );
  }

  // =====================================================
  // STUDENT TERM ATTENDANCE
  // =====================================================

  Future<TermAttendanceSummary>
      getStudentTermAttendance({
    required int studentId,
    required int termId,
  }) async {
    final term =
        await getTerm(
      termId,
    );

    if (term == null) {
      return const TermAttendanceSummary(
        present:
            0,
        absent:
            0,
        late:
            0,
        leave:
            0,
        totalMarkedDays:
            0,
        attendancePercentage:
            0,
      );
    }

    final startDate =
        term['start_date']
                ?.toString()
                .trim() ??
            '';

    final endDate =
        term['end_date']
                ?.toString()
                .trim() ??
            '';

    if (startDate.isEmpty ||
        endDate.isEmpty) {
      return const TermAttendanceSummary(
        present:
            0,
        absent:
            0,
        late:
            0,
        leave:
            0,
        totalMarkedDays:
            0,
        attendancePercentage:
            0,
      );
    }

    final db =
        await _appDatabase.database;

    final rows =
        await db.query(
      'student_attendance',
      columns: [
        'status',
      ],
      where: '''
        student_id = ?
        AND attendance_date >= ?
        AND attendance_date <= ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        studentId,
        startDate,
        endDate,
      ],
    );

    int present = 0;
    int absent = 0;
    int late = 0;
    int leave = 0;

    for (final row in rows) {
      final status =
          row['status']
                  ?.toString() ??
              '';

      switch (status) {
        case 'present':
          present++;
          break;

        case 'absent':
          absent++;
          break;

        case 'late':
          late++;
          break;

        case 'leave':
          leave++;
          break;
      }
    }

    final totalMarkedDays =
        present +
            absent +
            late +
            leave;

    // Late is counted as attended.
    // Leave is not counted as present.
    final attendedDays =
        present + late;

    final attendancePercentage =
        totalMarkedDays == 0
            ? 0.0
            : (attendedDays /
                    totalMarkedDays) *
                100;

    return TermAttendanceSummary(
      present:
          present,
      absent:
          absent,
      late:
          late,
      leave:
          leave,
      totalMarkedDays:
          totalMarkedDays,
      attendancePercentage:
          attendancePercentage,
    );
  }

  // =====================================================
  // CLASS RESULT SUMMARY
  // =====================================================

  Future<ClassTermSummary>
      getClassTermSummary({
    required int termId,
    required int classId,
    int? sectionId,
  }) async {
    final results =
        await getClassTermResults(
      termId:
          termId,
      classId:
          classId,
      sectionId:
          sectionId,
    );

    int passed = 0;
    int failed = 0;
    int incomplete = 0;

    double percentageTotal = 0;
    int percentageCount = 0;

    for (final result in results) {
      switch (result.resultStatus) {
        case 'pass':
          passed++;
          break;

        case 'fail':
          failed++;
          break;

        default:
          incomplete++;
      }

      if (result.resultStatus !=
          'incomplete') {
        percentageTotal +=
            result.percentage;

        percentageCount++;
      }
    }

    final averagePercentage =
        percentageCount == 0
            ? 0.0
            : percentageTotal /
                percentageCount;

    final completedStudents =
        passed + failed;

    final passPercentage =
        completedStudents == 0
            ? 0.0
            : (passed /
                    completedStudents) *
                100;

    return ClassTermSummary(
      totalStudents:
          results.length,
      passed:
          passed,
      failed:
          failed,
      incomplete:
          incomplete,
      classAveragePercentage:
          averagePercentage,
      passPercentage:
          passPercentage,
    );
  }

  // =====================================================
  // ASSIGN CLASS POSITIONS
  // =====================================================

  void _assignPositions(
    List<StudentTermResult> results,
  ) {
    final eligible =
        results
            .where(
              (
                result,
              ) =>
                  result.resultStatus !=
                  'incomplete',
            )
            .toList();

    eligible.sort(
      (
        a,
        b,
      ) {
        final percentageCompare =
            b.percentage.compareTo(
          a.percentage,
        );

        if (percentageCompare != 0) {
          return percentageCompare;
        }

        final marksCompare =
            b.obtainedMarks.compareTo(
          a.obtainedMarks,
        );

        if (marksCompare != 0) {
          return marksCompare;
        }

        return a.studentName
            .toLowerCase()
            .compareTo(
              b.studentName
                  .toLowerCase(),
            );
      },
    );

    int position = 0;
    int index = 0;

    double? previousPercentage;
    double? previousMarks;

    for (final result in eligible) {
      index++;

      if (previousPercentage == null ||
          !_sameNumber(
            result.percentage,
            previousPercentage,
          ) ||
          !_sameNumber(
            result.obtainedMarks,
            previousMarks ?? 0,
          )) {
        position = index;
      }

      result.position =
          position;

      previousPercentage =
          result.percentage;

      previousMarks =
          result.obtainedMarks;
    }
  }

  // =====================================================
  // GRADE
  // =====================================================

  String gradeForPercentage(
    double percentage,
  ) {
    if (percentage >= 90) {
      return 'A+';
    }

    if (percentage >= 80) {
      return 'A';
    }

    if (percentage >= 70) {
      return 'B+';
    }

    if (percentage >= 60) {
      return 'B';
    }

    if (percentage >= 50) {
      return 'C';
    }

    return 'F';
  }

  // =====================================================
  // POSITION TEXT
  // =====================================================

  String positionText(
    int? position,
  ) {
    if (position == null ||
        position <= 0) {
      return '-';
    }

    final mod100 =
        position % 100;

    if (mod100 >= 11 &&
        mod100 <= 13) {
      return '${position}th';
    }

    switch (position % 10) {
      case 1:
        return '${position}st';

      case 2:
        return '${position}nd';

      case 3:
        return '${position}rd';

      default:
        return '${position}th';
    }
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

  bool _sameNumber(
    double first,
    double second,
  ) {
    return (first - second).abs() <
        0.000001;
  }
}

// =====================================================
// STUDENT SUBJECT RESULT
// =====================================================

class StudentSubjectResult {
  final int subjectId;

  final String subjectName;
  final String subjectCode;

  final double totalMarks;
  final double passMarks;

  final double? obtainedMarks;

  final String examStatus;
  final String submissionStatus;

  final bool passed;

  final double? percentage;

  final String grade;
  final String remarks;

  const StudentSubjectResult({
    required this.subjectId,
    required this.subjectName,
    required this.subjectCode,
    required this.totalMarks,
    required this.passMarks,
    required this.obtainedMarks,
    required this.examStatus,
    required this.submissionStatus,
    required this.passed,
    required this.percentage,
    required this.grade,
    required this.remarks,
  });
}

// =====================================================
// STUDENT TERM RESULT
// =====================================================

class StudentTermResult {
  final int studentId;

  final String studentName;
  final String fatherName;

  final String rollNo;
  final String admissionNo;

  final String className;
  final String sectionName;

  final double totalMarks;
  final double obtainedMarks;

  final double percentage;

  final String grade;
  final String resultStatus;

  int? position;

  final int absentSubjects;
  final int exemptSubjects;

  final TermAttendanceSummary attendance;

  final List<StudentSubjectResult> subjects;

  StudentTermResult({
    required this.studentId,
    required this.studentName,
    required this.fatherName,
    required this.rollNo,
    required this.admissionNo,
    required this.className,
    required this.sectionName,
    required this.totalMarks,
    required this.obtainedMarks,
    required this.percentage,
    required this.grade,
    required this.resultStatus,
    required this.position,
    required this.absentSubjects,
    required this.exemptSubjects,
    required this.attendance,
    required this.subjects,
  });
}

// =====================================================
// ATTENDANCE SUMMARY
// =====================================================

class TermAttendanceSummary {
  final int present;
  final int absent;
  final int late;
  final int leave;

  final int totalMarkedDays;

  final double attendancePercentage;

  const TermAttendanceSummary({
    required this.present,
    required this.absent,
    required this.late,
    required this.leave,
    required this.totalMarkedDays,
    required this.attendancePercentage,
  });
}

// =====================================================
// CLASS TERM SUMMARY
// =====================================================

class ClassTermSummary {
  final int totalStudents;

  final int passed;
  final int failed;
  final int incomplete;

  final double classAveragePercentage;
  final double passPercentage;

  const ClassTermSummary({
    required this.totalStudents,
    required this.passed,
    required this.failed,
    required this.incomplete,
    required this.classAveragePercentage,
    required this.passPercentage,
  });
}