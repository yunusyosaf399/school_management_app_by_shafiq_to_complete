import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';

class ExamScheduleService {
  ExamScheduleService._(this._appDatabase);

  static final _instances = Expando<ExamScheduleService>();

  static ExamScheduleService get instance {
    final app = AppDatabase.instance;
    return _instances[app] ??= ExamScheduleService._(app);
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

    await _createExamScheduleTable(
      db,
    );

    await _createIndexes(
      db,
    );

    _initialized = true;
  }

  // =====================================================
  // CREATE TABLE
  // =====================================================

  Future<void> _createExamScheduleTable(
    Database db,
  ) async {
    await db.execute(
      '''
      CREATE TABLE IF NOT EXISTS exam_schedules (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        sync_id TEXT NOT NULL UNIQUE,

        school_id INTEGER NOT NULL,

        term_id INTEGER NOT NULL,

        class_id INTEGER NOT NULL,

        section_id INTEGER,

        subject_id INTEGER NOT NULL,

        exam_date TEXT,

        start_time TEXT,

        end_time TEXT,

        total_marks REAL NOT NULL DEFAULT 100,

        pass_marks REAL NOT NULL DEFAULT 40,

        room TEXT,

        instructions TEXT,

        is_active INTEGER NOT NULL DEFAULT 1,

        sync_status TEXT NOT NULL DEFAULT 'pending',

        last_synced_at TEXT,

        deleted_at TEXT,

        created_at TEXT NOT NULL,

        updated_at TEXT NOT NULL,

        UNIQUE(
          term_id,
          class_id,
          section_id,
          subject_id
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
      idx_exam_schedule_term
      ON exam_schedules(
        term_id
      )
      ''',
    );

    await db.execute(
      '''
      CREATE INDEX IF NOT EXISTS
      idx_exam_schedule_class
      ON exam_schedules(
        class_id
      )
      ''',
    );

    await db.execute(
      '''
      CREATE INDEX IF NOT EXISTS
      idx_exam_schedule_subject
      ON exam_schedules(
        subject_id
      )
      ''',
    );

    await db.execute(
      '''
      CREATE INDEX IF NOT EXISTS
      idx_exam_schedule_date
      ON exam_schedules(
        exam_date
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
          'sort_order ASC, class_name ASC',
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
          'section_name ASC',
    );
  }

  // =====================================================
  // GET SUBJECTS FOR CLASS
  // =====================================================

  Future<List<Map<String, Object?>>>
      getSubjectsForClass(
    int classId,
  ) async {
    await initialize();

    final db =
        await _appDatabase.database;

    return db.rawQuery(
      '''
      SELECT
        s.id,
        s.sync_id,
        s.school_id,
        s.subject_name,
        s.subject_code,
        s.is_active

      FROM class_subject_assignments csa

      INNER JOIN subjects s
        ON s.id = csa.subject_id

      WHERE csa.class_id = ?
      AND csa.deleted_at IS NULL
      AND s.deleted_at IS NULL
      AND s.is_active = 1

      ORDER BY
        s.subject_name ASC
      ''',
      [
        classId,
      ],
    );
  }

  // =====================================================
  // SAVE SCHEDULE
  // =====================================================

  Future<int> saveSchedule({
    int? scheduleId,
    required int termId,
    required int classId,
    int? sectionId,
    required int subjectId,
    DateTime? examDate,
    String startTime = '',
    String endTime = '',
    required double totalMarks,
    required double passMarks,
    String room = '',
    String instructions = '',
  }) async {
    await initialize();

    final schoolId =
        await _appDatabase
            .getSchoolId();

    if (schoolId == null) {
      throw Exception(
        'School has not been configured.',
      );
    }

    if (totalMarks <= 0) {
      throw Exception(
        'Total marks must be greater than zero.',
      );
    }

    if (passMarks < 0) {
      throw Exception(
        'Pass marks cannot be negative.',
      );
    }

    if (passMarks > totalMarks) {
      throw Exception(
        'Pass marks cannot be greater than total marks.',
      );
    }

    final normalizedStart =
        _normalizeTime(
      startTime,
    );

    final normalizedEnd =
        _normalizeTime(
      endTime,
    );

    if (normalizedStart.isNotEmpty &&
        normalizedEnd.isNotEmpty &&
        normalizedEnd.compareTo(
              normalizedStart,
            ) <=
            0) {
      throw Exception(
        'End time must be after start time.',
      );
    }

    final db =
        await _appDatabase.database;

    final now =
        DateTime.now().toIso8601String();

    if (scheduleId == null) {
      final existing =
          await db.query(
        'exam_schedules',
        columns: [
          'id',
        ],
        where: '''
          term_id = ?
          AND class_id = ?
          AND subject_id = ?
          AND (
            section_id = ?
            OR (
              section_id IS NULL
              AND ? IS NULL
            )
          )
          AND deleted_at IS NULL
        ''',
        whereArgs: [
          termId,
          classId,
          subjectId,
          sectionId,
          sectionId,
        ],
        limit: 1,
      );

      if (existing.isNotEmpty) {
        throw Exception(
          'A schedule already exists for this term, class, section and subject.',
        );
      }

      return db.insert(
        'exam_schedules',
        {
          'sync_id':
              _uuid.v4(),
          'school_id':
              schoolId,
          'term_id':
              termId,
          'class_id':
              classId,
          'section_id':
              sectionId,
          'subject_id':
              subjectId,
          'exam_date':
              examDate == null
                  ? null
                  : _dateOnly(
                      examDate,
                    ),
          'start_time':
              normalizedStart.isEmpty
                  ? null
                  : normalizedStart,
          'end_time':
              normalizedEnd.isEmpty
                  ? null
                  : normalizedEnd,
          'total_marks':
              totalMarks,
          'pass_marks':
              passMarks,
          'room':
              room.trim(),
          'instructions':
              instructions.trim(),
          'is_active':
              1,
          'sync_status':
              'pending',
          'last_synced_at':
              null,
          'deleted_at':
              null,
          'created_at':
              now,
          'updated_at':
              now,
        },
      );
    }

    final existing =
        await db.query(
      'exam_schedules',
      columns: [
        'id',
      ],
      where: '''
        term_id = ?
        AND class_id = ?
        AND subject_id = ?
        AND (
          section_id = ?
          OR (
            section_id IS NULL
            AND ? IS NULL
          )
        )
        AND id != ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        termId,
        classId,
        subjectId,
        sectionId,
        sectionId,
        scheduleId,
      ],
      limit: 1,
    );

    if (existing.isNotEmpty) {
      throw Exception(
        'Another schedule already exists for this term, class, section and subject.',
      );
    }

    await db.update(
      'exam_schedules',
      {
        'term_id':
            termId,
        'class_id':
            classId,
        'section_id':
            sectionId,
        'subject_id':
            subjectId,
        'exam_date':
            examDate == null
                ? null
                : _dateOnly(
                    examDate,
                  ),
        'start_time':
            normalizedStart.isEmpty
                ? null
                : normalizedStart,
        'end_time':
            normalizedEnd.isEmpty
                ? null
                : normalizedEnd,
        'total_marks':
            totalMarks,
        'pass_marks':
            passMarks,
        'room':
            room.trim(),
        'instructions':
            instructions.trim(),
        'sync_status':
            'pending',
        'updated_at':
            now,
      },
      where: '''
        id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        scheduleId,
      ],
    );

    return scheduleId;
  }

  // =====================================================
  // GET ALL SCHEDULES
  // =====================================================

  Future<List<Map<String, Object?>>>
      getSchedules({
    int? termId,
    int? classId,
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

    final conditions = <String>[
      'es.school_id = ?',
      'es.deleted_at IS NULL',
    ];

    final args = <Object?>[
      schoolId,
    ];

    if (termId != null) {
      conditions.add(
        'es.term_id = ?',
      );

      args.add(
        termId,
      );
    }

    if (classId != null) {
      conditions.add(
        'es.class_id = ?',
      );

      args.add(
        classId,
      );
    }

    if (sectionId != null) {
      conditions.add(
        'es.section_id = ?',
      );

      args.add(
        sectionId,
      );
    }

    return db.rawQuery(
      '''
      SELECT
        es.*,

        et.term_no,
        et.term_name,

        sc.class_name,

        cs.section_name,

        s.subject_name,
        s.subject_code

      FROM exam_schedules es

      INNER JOIN exam_terms et
        ON et.id = es.term_id

      INNER JOIN school_classes sc
        ON sc.id = es.class_id

      LEFT JOIN class_sections cs
        ON cs.id = es.section_id

      INNER JOIN subjects s
        ON s.id = es.subject_id

      WHERE ${conditions.join(' AND ')}

      ORDER BY
        et.term_no ASC,
        sc.sort_order ASC,
        cs.section_name ASC,
        es.exam_date ASC,
        es.start_time ASC,
        s.subject_name ASC
      ''',
      args,
    );
  }

  // =====================================================
  // GET SINGLE SCHEDULE
  // =====================================================

  Future<Map<String, Object?>?>
      getSchedule(
    int scheduleId,
  ) async {
    await initialize();

    final db =
        await _appDatabase.database;

    final result =
        await db.rawQuery(
      '''
      SELECT
        es.*,

        et.term_name,

        sc.class_name,

        cs.section_name,

        s.subject_name,
        s.subject_code

      FROM exam_schedules es

      INNER JOIN exam_terms et
        ON et.id = es.term_id

      INNER JOIN school_classes sc
        ON sc.id = es.class_id

      LEFT JOIN class_sections cs
        ON cs.id = es.section_id

      INNER JOIN subjects s
        ON s.id = es.subject_id

      WHERE es.id = ?
      AND es.deleted_at IS NULL

      LIMIT 1
      ''',
      [
        scheduleId,
      ],
    );

    if (result.isEmpty) {
      return null;
    }

    return result.first;
  }

  // =====================================================
  // DELETE SCHEDULE
  // =====================================================

  Future<void> deleteSchedule(
    int scheduleId,
  ) async {
    await initialize();

    final db =
        await _appDatabase.database;

    final now =
        DateTime.now().toIso8601String();

    await db.update(
      'exam_schedules',
      {
        'deleted_at':
            now,
        'sync_status':
            'pending',
        'updated_at':
            now,
      },
      where: 'id = ?',
      whereArgs: [
        scheduleId,
      ],
    );
  }

  // =====================================================
  // RESTORE SCHEDULE
  // =====================================================

  Future<void> restoreSchedule(
    int scheduleId,
  ) async {
    await initialize();

    final db =
        await _appDatabase.database;

    await db.update(
      'exam_schedules',
      {
        'deleted_at':
            null,
        'sync_status':
            'pending',
        'updated_at':
            DateTime.now()
                .toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [
        scheduleId,
      ],
    );
  }

  // =====================================================
  // SCHEDULE COUNT
  // =====================================================

  Future<int> getScheduleCount({
    required int termId,
  }) async {
    await initialize();

    final db =
        await _appDatabase.database;

    final result =
        await db.rawQuery(
      '''
      SELECT
        COUNT(*) AS total

      FROM exam_schedules

      WHERE term_id = ?
      AND deleted_at IS NULL
      ''',
      [
        termId,
      ],
    );

    if (result.isEmpty) {
      return 0;
    }

    final value =
        result.first['total'];

    if (value is int) {
      return value;
    }

    if (value is num) {
      return value.toInt();
    }

    return int.tryParse(
          value?.toString() ??
              '',
        ) ??
        0;
  }

  // =====================================================
  // DATE FORMAT
  // =====================================================

  String _dateOnly(
    DateTime date,
  ) {
    final month =
        date.month
            .toString()
            .padLeft(
              2,
              '0',
            );

    final day =
        date.day
            .toString()
            .padLeft(
              2,
              '0',
            );

    return '${date.year}-$month-$day';
  }

  // =====================================================
  // NORMALIZE TIME
  // =====================================================

  String _normalizeTime(
    String value,
  ) {
    final text =
        value.trim();

    if (text.isEmpty) {
      return '';
    }

    final parts =
        text.split(
      ':',
    );

    if (parts.length < 2) {
      throw Exception(
        'Time must use HH:MM format.',
      );
    }

    final hour =
        int.tryParse(
      parts[0],
    );

    final minute =
        int.tryParse(
      parts[1],
    );

    if (hour == null ||
        minute == null ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59) {
      throw Exception(
        'Invalid time.',
      );
    }

    return '${hour.toString().padLeft(2, '0')}:'
        '${minute.toString().padLeft(2, '0')}';
  }
}