import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';

class AttendanceService {
  AttendanceService._(this._appDatabase);

  static final _instances = Expando<AttendanceService>();

  static AttendanceService get instance {
    final app = AppDatabase.instance;
    return _instances[app] ??= AttendanceService._(app);
  }

  final AppDatabase _appDatabase;

  static const Uuid _uuid = Uuid();

  // =====================================================
  // DATE FORMAT: YYYY-MM-DD
  // =====================================================

  String formatDate(
    DateTime date,
  ) {
    final year =
        date.year.toString().padLeft(4, '0');

    final month =
        date.month.toString().padLeft(2, '0');

    final day =
        date.day.toString().padLeft(2, '0');

    return '$year-$month-$day';
  }

  // =====================================================
  // GET STUDENTS FOR CLASS / SECTION
  // =====================================================

  Future<List<Map<String, Object?>>>
      getStudentsForAttendance({
    required int classId,
    int? sectionId,
  }) async {
    final db =
        await _appDatabase.database;

    final schoolId =
        await _appDatabase
            .getSchoolId();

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
      limit: 1,
    );

    if (classRows.isEmpty) {
      return [];
    }

    final className =
        classRows.first['class_name']
                ?.toString() ??
            '';

    String sectionName = '';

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
        limit: 1,
      );

      if (sectionRows.isNotEmpty) {
        sectionName =
            sectionRows.first[
                        'section_name']
                    ?.toString() ??
                '';
      }
    }

    if (sectionName.isEmpty) {
      return db.query(
        'students',
        where: '''
          school_id = ?
          AND class_name = ?
          AND status = 'active'
          AND deleted_at IS NULL
        ''',
        whereArgs: [
          schoolId,
          className,
        ],
        orderBy: '''
          roll_no COLLATE NOCASE ASC,
          student_first_name COLLATE NOCASE ASC
        ''',
      );
    }

    return db.query(
      'students',
      where: '''
        school_id = ?
        AND class_name = ?
        AND section = ?
        AND status = 'active'
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        schoolId,
        className,
        sectionName,
      ],
      orderBy: '''
        roll_no COLLATE NOCASE ASC,
        student_first_name COLLATE NOCASE ASC
      ''',
    );
  }

  // =====================================================
  // GET ATTENDANCE FOR ONE DATE
  // =====================================================

  Future<Map<int, Map<String, Object?>>>
      getAttendanceForDate({
    required int classId,
    int? sectionId,
    required DateTime date,
  }) async {
    final db =
        await _appDatabase.database;

    final schoolId =
        await _appDatabase
            .getSchoolId();

    if (schoolId == null) {
      return {};
    }

    final attendanceDate =
        formatDate(date);

    String where = '''
      school_id = ?
      AND class_id = ?
      AND attendance_date = ?
      AND deleted_at IS NULL
    ''';

    final args = <Object?>[
      schoolId,
      classId,
      attendanceDate,
    ];

    if (sectionId != null &&
        sectionId > 0) {
      where += '''
        AND section_id = ?
      ''';

      args.add(
        sectionId,
      );
    }

    final rows =
        await db.query(
      'student_attendance',
      where: where,
      whereArgs: args,
    );

    final result =
        <int, Map<String, Object?>>{};

    for (final row in rows) {
      final studentId =
          _toInt(
        row['student_id'],
      );

      if (studentId != null) {
        result[studentId] =
            row;
      }
    }

    return result;
  }

  // =====================================================
  // SAVE CLASS ATTENDANCE
  // =====================================================

  Future<void> saveAttendance({
    required int classId,
    int? sectionId,
    required DateTime date,
    required Map<int, String> statuses,
    Map<int, String>? remarks,
  }) async {
    final db =
        await _appDatabase.database;

    final schoolId =
        await _appDatabase
            .getSchoolId();

    if (schoolId == null) {
      throw Exception(
        'School has not been configured.',
      );
    }

    if (statuses.isEmpty) {
      throw Exception(
        'No attendance records were provided.',
      );
    }

    final attendanceDate =
        formatDate(date);

    final now =
        DateTime.now()
            .toUtc()
            .toIso8601String();

    await db.transaction(
      (txn) async {
        for (final item
            in statuses.entries) {
          final studentId =
              item.key;

          final status =
              item.value
                  .trim()
                  .toLowerCase();

          if (!_isValidStatus(
            status,
          )) {
            throw Exception(
              'Invalid attendance status: $status',
            );
          }

          final remark =
              remarks?[studentId]
                      ?.trim() ??
                  '';

          final existing =
              await txn.query(
            'student_attendance',
            where: '''
              student_id = ?
              AND attendance_date = ?
            ''',
            whereArgs: [
              studentId,
              attendanceDate,
            ],
            limit: 1,
          );

          if (existing.isEmpty) {
            final syncId =
                _uuid.v4();

            await txn.insert(
              'student_attendance',
              {
                'sync_id':
                    syncId,

                'school_id':
                    schoolId,

                'student_id':
                    studentId,

                'class_id':
                    classId,

                'section_id':
                    sectionId ?? 0,

                'attendance_date':
                    attendanceDate,

                'status':
                    status,

                'remarks':
                    remark,

                'marked_at':
                    now,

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

            await _queueSync(
              txn,
              syncId: syncId,
              operation: 'upsert',
            );
          } else {
            final existingRow =
                existing.first;

            final syncId =
                existingRow[
                            'sync_id']
                        ?.toString() ??
                    '';

            if (syncId.isEmpty) {
              throw Exception(
                'Attendance sync ID is missing.',
              );
            }

            await txn.update(
              'student_attendance',
              {
                'class_id':
                    classId,

                'section_id':
                    sectionId ?? 0,

                'status':
                    status,

                'remarks':
                    remark,

                'marked_at':
                    now,

                'updated_at':
                    now,

                'deleted_at':
                    null,

                'sync_status':
                    'pending',
              },
              where: 'id = ?',
              whereArgs: [
                existingRow['id'],
              ],
            );

            await _queueSync(
              txn,
              syncId: syncId,
              operation: 'upsert',
            );
          }
        }
      },
    );
  }

  // =====================================================
  // DELETE ONE ATTENDANCE RECORD
  // =====================================================

  Future<void> deleteAttendance({
    required int studentId,
    required DateTime date,
  }) async {
    final db =
        await _appDatabase.database;

    final attendanceDate =
        formatDate(date);

    await db.transaction(
      (txn) async {
        final rows =
            await txn.query(
          'student_attendance',
          where: '''
            student_id = ?
            AND attendance_date = ?
            AND deleted_at IS NULL
          ''',
          whereArgs: [
            studentId,
            attendanceDate,
          ],
          limit: 1,
        );

        if (rows.isEmpty) {
          return;
        }

        final row =
            rows.first;

        final syncId =
            row['sync_id']
                    ?.toString() ??
                '';

        if (syncId.isEmpty) {
          return;
        }

        final now =
            DateTime.now()
                .toUtc()
                .toIso8601String();

        await txn.update(
          'student_attendance',
          {
            'deleted_at':
                now,

            'updated_at':
                now,

            'sync_status':
                'pending',
          },
          where: 'id = ?',
          whereArgs: [
            row['id'],
          ],
        );

        await _queueSync(
          txn,
          syncId: syncId,
          operation: 'delete',
        );
      },
    );
  }

  // =====================================================
  // DAILY SUMMARY
  // =====================================================

  Future<Map<String, int>>
      getDailySummary({
    required int classId,
    int? sectionId,
    required DateTime date,
  }) async {
    final attendance =
        await getAttendanceForDate(
      classId: classId,
      sectionId: sectionId,
      date: date,
    );

    int present = 0;
    int absent = 0;
    int late = 0;
    int leave = 0;

    for (final row
        in attendance.values) {
      final status =
          row['status']
                  ?.toString()
                  .toLowerCase() ??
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

    return {
      'present': present,
      'absent': absent,
      'late': late,
      'leave': leave,
      'total': attendance.length,
    };
  }

  // =====================================================
  // ATTENDANCE HISTORY
  // =====================================================

  Future<List<Map<String, Object?>>>
      getAttendanceHistory({
    DateTime? fromDate,
    DateTime? toDate,
    int? classId,
    int? sectionId,
    int? studentId,
  }) async {
    final db =
        await _appDatabase.database;

    final schoolId =
        await _appDatabase
            .getSchoolId();

    if (schoolId == null) {
      return [];
    }

    final whereParts =
        <String>[
      'a.school_id = ?',
      'a.deleted_at IS NULL',
    ];

    final args =
        <Object?>[
      schoolId,
    ];

    if (fromDate != null) {
      whereParts.add(
        'a.attendance_date >= ?',
      );

      args.add(
        formatDate(
          fromDate,
        ),
      );
    }

    if (toDate != null) {
      whereParts.add(
        'a.attendance_date <= ?',
      );

      args.add(
        formatDate(
          toDate,
        ),
      );
    }

    if (classId != null) {
      whereParts.add(
        'a.class_id = ?',
      );

      args.add(
        classId,
      );
    }

    if (sectionId != null &&
        sectionId > 0) {
      whereParts.add(
        'a.section_id = ?',
      );

      args.add(
        sectionId,
      );
    }

    if (studentId != null) {
      whereParts.add(
        'a.student_id = ?',
      );

      args.add(
        studentId,
      );
    }

    return db.rawQuery(
      '''
      SELECT
        a.*,

        s.admission_no,
        s.roll_no,
        s.student_first_name,
        s.student_last_name,
        s.student_name,
        s.father_name,

        sc.class_name,

        cs.section_name

      FROM student_attendance a

      INNER JOIN students s
        ON s.id = a.student_id

      INNER JOIN school_classes sc
        ON sc.id = a.class_id

      LEFT JOIN class_sections cs
        ON cs.id = a.section_id

      WHERE ${whereParts.join(' AND ')}

      ORDER BY
        a.attendance_date DESC,
        sc.class_name COLLATE NOCASE ASC,
        s.roll_no COLLATE NOCASE ASC,
        s.student_first_name COLLATE NOCASE ASC
      ''',
      args,
    );
  }

  // =====================================================
  // SYNC QUEUE
  // =====================================================

  Future<void> _queueSync(
    DatabaseExecutor txn, {
    required String syncId,
    required String operation,
  }) async {
    final now =
        DateTime.now()
            .toUtc()
            .toIso8601String();

    final existing =
        await txn.query(
      'sync_queue',
      columns: [
        'id',
      ],
      where: '''
        entity_type = ?
        AND entity_sync_id = ?
      ''',
      whereArgs: [
        'student_attendance',
        syncId,
      ],
      limit: 1,
    );

    if (existing.isEmpty) {
      await txn.insert(
        'sync_queue',
        {
          'entity_type':
              'student_attendance',

          'entity_sync_id':
              syncId,

          'operation':
              operation,

          'priority':
              70,

          'attempt_count':
              0,

          'last_error':
              null,

          'created_at':
              now,

          'updated_at':
              now,
        },
      );
    } else {
      await txn.update(
        'sync_queue',
        {
          'operation':
              operation,

          'priority':
              70,

          'attempt_count':
              0,

          'last_error':
              null,

          'updated_at':
              now,
        },
        where: 'id = ?',
        whereArgs: [
          existing.first['id'],
        ],
      );
    }
  }

  // =====================================================
  // HELPERS
  // =====================================================

  bool _isValidStatus(
    String status,
  ) {
    return status == 'present' ||
        status == 'absent' ||
        status == 'late' ||
        status == 'leave';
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