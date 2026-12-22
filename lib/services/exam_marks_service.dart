import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';

class ExamMarksService {
  ExamMarksService._(this._appDatabase);

  static final _instances = Expando<ExamMarksService>();

  static ExamMarksService get instance {
    final app = AppDatabase.instance;
    return _instances[app] ??= ExamMarksService._(app);
  }

  final AppDatabase _appDatabase;

  static const Uuid _uuid = Uuid();

  bool _initialized = false;

  // =====================================================
  // INITIALIZE
  // =====================================================

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }

    final db =
        await _appDatabase.database;

    await _createExamMarksTable(
      db,
    );

    await _createIndexes(
      db,
    );

    _initialized = true;
  }

  // =====================================================
  // CREATE EXAM MARKS TABLE
  // =====================================================

  Future<void> _createExamMarksTable(
    Database db,
  ) async {
    await db.execute(
      '''
      CREATE TABLE IF NOT EXISTS exam_marks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        sync_id TEXT NOT NULL UNIQUE,

        school_id INTEGER NOT NULL,

        term_id INTEGER NOT NULL,

        class_id INTEGER NOT NULL,

        subject_id INTEGER NOT NULL,

        student_id INTEGER NOT NULL,

        exam_schedule_id INTEGER,

        student_status TEXT NOT NULL DEFAULT 'present',

        obtained_marks REAL,

        remarks TEXT,

        submission_status TEXT NOT NULL DEFAULT 'draft',

        entered_by_type TEXT NOT NULL DEFAULT 'admin',

        entered_by_user TEXT,

        submitted_at TEXT,

        approved_at TEXT,

        returned_at TEXT,

        locked_at TEXT,

        sync_status TEXT NOT NULL DEFAULT 'pending',

        last_synced_at TEXT,

        deleted_at TEXT,

        created_at TEXT NOT NULL,

        updated_at TEXT NOT NULL,

        UNIQUE(
          term_id,
          class_id,
          subject_id,
          student_id
        ),

        CHECK(
          student_status IN (
            'present',
            'absent',
            'exempt'
          )
        ),

        CHECK(
          submission_status IN (
            'draft',
            'submitted',
            'approved',
            'returned',
            'locked'
          )
        )
      )
      ''',
    );
  }

  // =====================================================
  // INDEXES
  // =====================================================

  Future<void> _createIndexes(
    Database db,
  ) async {
    await db.execute(
      '''
      CREATE INDEX IF NOT EXISTS
      idx_exam_marks_term
      ON exam_marks(
        term_id
      )
      ''',
    );

    await db.execute(
      '''
      CREATE INDEX IF NOT EXISTS
      idx_exam_marks_class
      ON exam_marks(
        class_id
      )
      ''',
    );

    await db.execute(
      '''
      CREATE INDEX IF NOT EXISTS
      idx_exam_marks_subject
      ON exam_marks(
        subject_id
      )
      ''',
    );

    await db.execute(
      '''
      CREATE INDEX IF NOT EXISTS
      idx_exam_marks_student
      ON exam_marks(
        student_id
      )
      ''',
    );

    await db.execute(
      '''
      CREATE INDEX IF NOT EXISTS
      idx_exam_marks_status
      ON exam_marks(
        submission_status
      )
      ''',
    );
  }

  // =====================================================
  // GET CLASSES
  // =====================================================

  Future<List<Map<String, Object?>>>
      getClasses() async {
    await initialize();

    final db =
        await _appDatabase.database;

    final schoolId =
        await _appDatabase
            .getSchoolId();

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
  // GET SECTIONS FOR CLASS
  // =====================================================

  Future<List<Map<String, Object?>>>
      getSectionsForClass(
    int classId,
  ) async {
    await initialize();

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
  // GET SCHEDULED SUBJECTS
  // =====================================================

  Future<List<Map<String, Object?>>>
      getScheduledSubjects({
    required int termId,
    required int classId,
  }) async {
    await initialize();

    final db =
        await _appDatabase.database;

    return db.rawQuery(
      '''
      SELECT
        es.id AS exam_schedule_id,

        es.term_id,
        es.class_id,
        es.subject_id,

        es.exam_date,
        es.start_time,
        es.end_time,

        es.total_marks,
        es.pass_marks,

        es.room,
        es.instructions,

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
        es.exam_date ASC,
        es.start_time ASC,
        s.subject_name COLLATE NOCASE ASC
      ''',
      [
        termId,
        classId,
      ],
    );
  }

  // =====================================================
  // GET ONE EXAM SCHEDULE
  // =====================================================

  Future<Map<String, Object?>?>
      getExamSchedule({
    required int termId,
    required int classId,
    required int subjectId,
  }) async {
    await initialize();

    final db =
        await _appDatabase.database;

    final result =
        await db.rawQuery(
      '''
      SELECT
        es.*,

        s.subject_name,
        s.subject_code,

        sc.class_name,

        et.term_name

      FROM exam_schedules es

      INNER JOIN subjects s
        ON s.id = es.subject_id

      INNER JOIN school_classes sc
        ON sc.id = es.class_id

      INNER JOIN exam_terms et
        ON et.id = es.term_id

      WHERE es.term_id = ?
      AND es.class_id = ?
      AND es.subject_id = ?
      AND es.deleted_at IS NULL

      LIMIT 1
      ''',
      [
        termId,
        classId,
        subjectId,
      ],
    );

    if (result.isEmpty) {
      return null;
    }

    return result.first;
  }

  // =====================================================
  // GET STUDENTS FOR CLASS / SECTION
  // =====================================================

  Future<List<Map<String, Object?>>>
      getStudentsForClass({
    required int classId,
    int? sectionId,
  }) async {
    await initialize();

    final db =
        await _appDatabase.database;

    final schoolId =
        await _appDatabase
            .getSchoolId();

    if (schoolId == null) {
      return [];
    }

    final className =
        await _getClassName(
      classId,
    );

    if (className == null ||
        className.trim().isEmpty) {
      return [];
    }

    String? sectionName;

    if (sectionId != null &&
        sectionId > 0) {
      sectionName =
          await _getSectionName(
        sectionId,
      );
    }

    final whereParts =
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
      whereParts.add(
        'section = ?',
      );

      args.add(
        sectionName,
      );
    }

    return db.query(
      'students',
      where:
          whereParts.join(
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
  // LOAD MARKS ENTRY SHEET
  // =====================================================

  Future<List<Map<String, Object?>>>
      getMarksEntrySheet({
    required int termId,
    required int classId,
    required int subjectId,
    int? sectionId,
  }) async {
    await initialize();

    final db =
        await _appDatabase.database;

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
        <Map<String, Object?>>[];

    for (final student in students) {
      final studentId =
          _toInt(
        student['id'],
      );

      if (studentId == null) {
        continue;
      }

      final existing =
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

      final mark =
          existing.isEmpty
              ? null
              : existing.first;

      result.add(
        {
          ...student,

          'mark_id':
              mark?['id'],

          'mark_sync_id':
              mark?['sync_id'],

          'student_status':
              mark?['student_status'] ??
                  'present',

          'obtained_marks':
              mark?['obtained_marks'],

          'mark_remarks':
              mark?['remarks'] ??
                  '',

          'submission_status':
              mark?['submission_status'] ??
                  'draft',

          'entered_by_type':
              mark?['entered_by_type'] ??
                  'admin',

          'entered_by_user':
              mark?['entered_by_user'],

          'submitted_at':
              mark?['submitted_at'],

          'approved_at':
              mark?['approved_at'],

          'locked_at':
              mark?['locked_at'],
        },
      );
    }

    return result;
  }

  // =====================================================
  // SAVE MARKS
  // =====================================================

  Future<void> saveMarks({
    required int termId,
    required int classId,
    required int subjectId,
    required List<ExamMarkEntry> entries,
    String submissionStatus = 'draft',
    String enteredByType = 'admin',
    String? enteredByUser,
  }) async {
    await initialize();

    if (![
      'draft',
      'submitted',
      'approved',
      'returned',
      'locked',
    ].contains(
      submissionStatus,
    )) {
      throw Exception(
        'Invalid submission status.',
      );
    }

    final schoolId =
        await _appDatabase
            .getSchoolId();

    if (schoolId == null) {
      throw Exception(
        'School has not been configured.',
      );
    }

    final term =
        await _getTerm(
      termId,
    );

    if (term == null) {
      throw Exception(
        'Exam term was not found.',
      );
    }

    final marksLocked =
        _toInt(
              term['marks_locked'],
            ) ==
            1;

    final resultFinalized =
        _toInt(
              term['result_finalized'],
            ) ==
            1;

    if (marksLocked) {
      throw Exception(
        'Marks entry is locked for this term.',
      );
    }

    if (resultFinalized) {
      throw Exception(
        'This term result has already been finalized.',
      );
    }

    final schedule =
        await getExamSchedule(
      termId:
          termId,
      classId:
          classId,
      subjectId:
          subjectId,
    );

    if (schedule == null) {
      throw Exception(
        'Create the exam schedule for this subject first.',
      );
    }

    final scheduleId =
        _toInt(
      schedule['id'],
    );

    final totalMarks =
        _toDouble(
      schedule['total_marks'],
    );

    if (totalMarks <= 0) {
      throw Exception(
        'The exam schedule has invalid total marks.',
      );
    }

    for (final entry in entries) {
      _validateEntry(
        entry:
            entry,
        totalMarks:
            totalMarks,
      );
    }

    final db =
        await _appDatabase.database;

    final now =
        DateTime.now().toIso8601String();

    await db.transaction(
      (
        txn,
      ) async {
        for (final entry in entries) {
          final existing =
              await txn.query(
            'exam_marks',
            where: '''
              term_id = ?
              AND class_id = ?
              AND subject_id = ?
              AND student_id = ?
            ''',
            whereArgs: [
              termId,
              classId,
              subjectId,
              entry.studentId,
            ],
            limit:
                1,
          );

          final values =
              <String, Object?>{
            'school_id':
                schoolId,

            'term_id':
                termId,

            'class_id':
                classId,

            'subject_id':
                subjectId,

            'student_id':
                entry.studentId,

            'exam_schedule_id':
                scheduleId,

            'student_status':
                entry.studentStatus,

            'obtained_marks':
                entry.studentStatus ==
                        'present'
                    ? entry.obtainedMarks
                    : null,

            'remarks':
                entry.remarks.trim(),

            'submission_status':
                submissionStatus,

            'entered_by_type':
                enteredByType,

            'entered_by_user':
                enteredByUser,

            'sync_status':
                'pending',

            'deleted_at':
                null,

            'updated_at':
                now,
          };

          _applySubmissionTimestamps(
            values:
                values,
            submissionStatus:
                submissionStatus,
            now:
                now,
          );

          if (existing.isEmpty) {
            values[
                    'sync_id'] =
                _uuid.v4();

            values[
                    'created_at'] =
                now;

            await txn.insert(
              'exam_marks',
              values,
            );
          } else {
            await txn.update(
              'exam_marks',
              values,
              where:
                  'id = ?',
              whereArgs: [
                existing.first[
                    'id'],
              ],
            );
          }
        }
      },
    );
  }

  // =====================================================
  // SAVE AS DRAFT
  // =====================================================

  Future<void> saveDraft({
    required int termId,
    required int classId,
    required int subjectId,
    required List<ExamMarkEntry> entries,
    String enteredByType = 'admin',
    String? enteredByUser,
  }) async {
    await saveMarks(
      termId:
          termId,
      classId:
          classId,
      subjectId:
          subjectId,
      entries:
          entries,
      submissionStatus:
          'draft',
      enteredByType:
          enteredByType,
      enteredByUser:
          enteredByUser,
    );
  }

  // =====================================================
  // SUBMIT MARKS
  // =====================================================

  Future<void> submitMarks({
    required int termId,
    required int classId,
    required int subjectId,
    required List<ExamMarkEntry> entries,
    String enteredByType = 'admin',
    String? enteredByUser,
  }) async {
    await saveMarks(
      termId:
          termId,
      classId:
          classId,
      subjectId:
          subjectId,
      entries:
          entries,
      submissionStatus:
          'submitted',
      enteredByType:
          enteredByType,
      enteredByUser:
          enteredByUser,
    );
  }

  // =====================================================
  // APPROVE SUBJECT MARKS
  // =====================================================

  Future<void> approveSubjectMarks({
    required int termId,
    required int classId,
    required int subjectId,
  }) async {
    await initialize();

    final db =
        await _appDatabase.database;

    final now =
        DateTime.now().toIso8601String();

    await db.update(
      'exam_marks',
      {
        'submission_status':
            'approved',

        'approved_at':
            now,

        'returned_at':
            null,

        'sync_status':
            'pending',

        'updated_at':
            now,
      },
      where: '''
        term_id = ?
        AND class_id = ?
        AND subject_id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        termId,
        classId,
        subjectId,
      ],
    );
  }

  // =====================================================
  // RETURN FOR CORRECTION
  // =====================================================

  Future<void> returnSubjectMarks({
    required int termId,
    required int classId,
    required int subjectId,
  }) async {
    await initialize();

    final db =
        await _appDatabase.database;

    final now =
        DateTime.now().toIso8601String();

    await db.update(
      'exam_marks',
      {
        'submission_status':
            'returned',

        'returned_at':
            now,

        'approved_at':
            null,

        'locked_at':
            null,

        'sync_status':
            'pending',

        'updated_at':
            now,
      },
      where: '''
        term_id = ?
        AND class_id = ?
        AND subject_id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        termId,
        classId,
        subjectId,
      ],
    );
  }

  // =====================================================
  // LOCK SUBJECT MARKS
  // =====================================================

  Future<void> lockSubjectMarks({
    required int termId,
    required int classId,
    required int subjectId,
  }) async {
    await initialize();

    final db =
        await _appDatabase.database;

    final now =
        DateTime.now().toIso8601String();

    await db.update(
      'exam_marks',
      {
        'submission_status':
            'locked',

        'locked_at':
            now,

        'sync_status':
            'pending',

        'updated_at':
            now,
      },
      where: '''
        term_id = ?
        AND class_id = ?
        AND subject_id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        termId,
        classId,
        subjectId,
      ],
    );
  }

  // =====================================================
  // SUBJECT SUBMISSION STATUS
  // =====================================================

  Future<String> getSubjectSubmissionStatus({
    required int termId,
    required int classId,
    required int subjectId,
  }) async {
    await initialize();

    final db =
        await _appDatabase.database;

    final rows =
        await db.query(
      'exam_marks',
      columns: [
        'submission_status',
      ],
      where: '''
        term_id = ?
        AND class_id = ?
        AND subject_id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        termId,
        classId,
        subjectId,
      ],
    );

    if (rows.isEmpty) {
      return 'draft';
    }

    final statuses =
        rows
            .map(
              (
                row,
              ) =>
                  row[
                          'submission_status']
                      ?.toString() ??
                  'draft',
            )
            .toSet();

    if (statuses.length ==
        1) {
      return statuses.first;
    }

    if (statuses.contains(
      'returned',
    )) {
      return 'returned';
    }

    if (statuses.contains(
      'draft',
    )) {
      return 'draft';
    }

    if (statuses.contains(
      'submitted',
    )) {
      return 'submitted';
    }

    if (statuses.contains(
      'approved',
    )) {
      return 'approved';
    }

    if (statuses.contains(
      'locked',
    )) {
      return 'locked';
    }

    return 'draft';
  }

  // =====================================================
  // SUBJECT MARKS SUMMARY
  // =====================================================

  Future<Map<String, Object?>>
      getSubjectMarksSummary({
    required int termId,
    required int classId,
    required int subjectId,
  }) async {
    await initialize();

    final schedule =
        await getExamSchedule(
      termId:
          termId,
      classId:
          classId,
      subjectId:
          subjectId,
    );

    if (schedule == null) {
      return {
        'total_students':
            0,
        'present':
            0,
        'absent':
            0,
        'exempt':
            0,
        'passed':
            0,
        'failed':
            0,
        'average_marks':
            0.0,
      };
    }

    final passMarks =
        _toDouble(
      schedule['pass_marks'],
    );

    final db =
        await _appDatabase.database;

    final rows =
        await db.query(
      'exam_marks',
      where: '''
        term_id = ?
        AND class_id = ?
        AND subject_id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        termId,
        classId,
        subjectId,
      ],
    );

    int present = 0;
    int absent = 0;
    int exempt = 0;
    int passed = 0;
    int failed = 0;

    double totalObtained = 0;

    for (final row in rows) {
      final status =
          row['student_status']
                  ?.toString() ??
              'present';

      if (status ==
          'absent') {
        absent++;
        continue;
      }

      if (status ==
          'exempt') {
        exempt++;
        continue;
      }

      present++;

      final obtained =
          _toDouble(
        row['obtained_marks'],
      );

      totalObtained +=
          obtained;

      if (obtained >=
          passMarks) {
        passed++;
      } else {
        failed++;
      }
    }

    final average =
        present == 0
            ? 0.0
            : totalObtained /
                present;

    return {
      'total_students':
          rows.length,

      'present':
          present,

      'absent':
          absent,

      'exempt':
          exempt,

      'passed':
          passed,

      'failed':
          failed,

      'average_marks':
          average,
    };
  }

  // =====================================================
  // CHECK TERM MARKS LOCK
  // =====================================================

  Future<bool> isTermMarksLocked(
    int termId,
  ) async {
    final term =
        await _getTerm(
      termId,
    );

    if (term == null) {
      return false;
    }

    return _toInt(
          term['marks_locked'],
        ) ==
        1;
  }

  // =====================================================
  // CHECK TERM FINALIZED
  // =====================================================

  Future<bool> isTermFinalized(
    int termId,
  ) async {
    final term =
        await _getTerm(
      termId,
    );

    if (term == null) {
      return false;
    }

    return _toInt(
          term['result_finalized'],
        ) ==
        1;
  }

  // =====================================================
  // GET TERM
  // =====================================================

  Future<Map<String, Object?>?>
      _getTerm(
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
  // GET CLASS NAME
  // =====================================================

  Future<String?> _getClassName(
    int classId,
  ) async {
    final db =
        await _appDatabase.database;

    final rows =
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

    if (rows.isEmpty) {
      return null;
    }

    return rows.first[
            'class_name']
        ?.toString();
  }

  // =====================================================
  // GET SECTION NAME
  // =====================================================

  Future<String?> _getSectionName(
    int sectionId,
  ) async {
    final db =
        await _appDatabase.database;

    final rows =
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

    if (rows.isEmpty) {
      return null;
    }

    return rows.first[
            'section_name']
        ?.toString();
  }

  // =====================================================
  // VALIDATE MARK ENTRY
  // =====================================================

  void _validateEntry({
    required ExamMarkEntry entry,
    required double totalMarks,
  }) {
    if (![
      'present',
      'absent',
      'exempt',
    ].contains(
      entry.studentStatus,
    )) {
      throw Exception(
        'Invalid student exam status.',
      );
    }

    if (entry.studentStatus ==
        'present') {
      final marks =
          entry.obtainedMarks;

      if (marks == null) {
        throw Exception(
          'Marks are required for present students.',
        );
      }

      if (marks < 0) {
        throw Exception(
          'Marks cannot be negative.',
        );
      }

      if (marks >
          totalMarks) {
        throw Exception(
          'Obtained marks cannot exceed total marks.',
        );
      }
    }
  }

  // =====================================================
  // SUBMISSION TIMESTAMPS
  // =====================================================

  void _applySubmissionTimestamps({
    required Map<String, Object?> values,
    required String submissionStatus,
    required String now,
  }) {
    switch (submissionStatus) {
      case 'draft':
        values[
                'submitted_at'] =
            null;

        values[
                'approved_at'] =
            null;

        values[
                'returned_at'] =
            null;

        values[
                'locked_at'] =
            null;

        break;

      case 'submitted':
        values[
                'submitted_at'] =
            now;

        values[
                'approved_at'] =
            null;

        values[
                'returned_at'] =
            null;

        values[
                'locked_at'] =
            null;

        break;

      case 'approved':
        values[
                'approved_at'] =
            now;

        values[
                'returned_at'] =
            null;

        values[
                'locked_at'] =
            null;

        break;

      case 'returned':
        values[
                'returned_at'] =
            now;

        values[
                'approved_at'] =
            null;

        values[
                'locked_at'] =
            null;

        break;

      case 'locked':
        values[
                'locked_at'] =
            now;

        break;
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
}

// =====================================================
// EXAM MARK ENTRY MODEL
// =====================================================

class ExamMarkEntry {
  final int studentId;

  final String studentStatus;

  final double? obtainedMarks;

  final String remarks;

  const ExamMarkEntry({
    required this.studentId,
    required this.studentStatus,
    required this.obtainedMarks,
    required this.remarks,
  });

  ExamMarkEntry copyWith({
    int? studentId,
    String? studentStatus,
    double? obtainedMarks,
    bool clearObtainedMarks = false,
    String? remarks,
  }) {
    return ExamMarkEntry(
      studentId:
          studentId ??
              this.studentId,

      studentStatus:
          studentStatus ??
              this.studentStatus,

      obtainedMarks:
          clearObtainedMarks
              ? null
              : obtainedMarks ??
                  this.obtainedMarks,

      remarks:
          remarks ??
              this.remarks,
    );
  }
}