import 'package:supabase_flutter/supabase_flutter.dart';

import '../database/app_database.dart';

class PullSyncResult {
  final int appliedCount;
  final int skippedCount;
  final int failedCount;
  final String message;

  const PullSyncResult({
    required this.appliedCount,
    required this.skippedCount,
    required this.failedCount,
    required this.message,
  });
}

class PullSyncService {
  PullSyncService._();

  static final PullSyncService instance =
      PullSyncService._();

  SupabaseClient get _client =>
      Supabase.instance.client;

  bool _isPulling = false;

  bool get isPulling => _isPulling;

  // =====================================================
  // PULL CLOUD DATA
  // =====================================================

  Future<PullSyncResult> pullNow() async {
    if (_isPulling) {
      return const PullSyncResult(
        appliedCount: 0,
        skippedCount: 0,
        failedCount: 0,
        message: 'Cloud download is already running.',
      );
    }

    if (_client.auth.currentSession == null) {
      return const PullSyncResult(
        appliedCount: 0,
        skippedCount: 0,
        failedCount: 0,
        message: 'Cloud account is not signed in.',
      );
    }

    final schoolSyncId =
        await AppDatabase.instance.getSchoolSyncId();

    final schoolLocalId =
        await AppDatabase.instance.getSchoolId();

    if (schoolSyncId == null ||
        schoolSyncId.isEmpty ||
        schoolLocalId == null) {
      return const PullSyncResult(
        appliedCount: 0,
        skippedCount: 0,
        failedCount: 1,
        message: 'Local school information was not found.',
      );
    }

    _isPulling = true;

    final stats = _PullStats();

    try {
      // Dependency order matters.
      await _pullClasses(
        schoolSyncId,
        schoolLocalId,
        stats,
      );

      await _pullSections(
        schoolSyncId,
        stats,
      );

      await _pullSubjects(
        schoolSyncId,
        schoolLocalId,
        stats,
      );

      await _pullTeachers(
        schoolSyncId,
        schoolLocalId,
        stats,
      );

      await _pullStudents(
        schoolSyncId,
        schoolLocalId,
        stats,
      );

      await _pullClassSubjectAssignments(
        schoolSyncId,
        stats,
      );

      await _pullClassTeacherAssignments(
        schoolSyncId,
        stats,
      );

      await _pullTeachingAssignments(
        schoolSyncId,
        stats,
      );

      // Attendance comes after students/classes/sections.
      await _pullStudentAttendance(
        schoolSyncId,
        schoolLocalId,
        stats,
      );

      _isPulling = false;

      return PullSyncResult(
        appliedCount: stats.applied,
        skippedCount: stats.skipped,
        failedCount: stats.failed,
        message: stats.failed == 0
            ? 'Cloud data downloaded successfully. '
                '${stats.applied} record(s) applied.'
            : 'Cloud download finished with '
                '${stats.failed} failed record(s).',
      );
    } catch (e) {
      _isPulling = false;

      return PullSyncResult(
        appliedCount: stats.applied,
        skippedCount: stats.skipped,
        failedCount: stats.failed + 1,
        message: 'Cloud download failed: $e',
      );
    }
  }

  // =====================================================
  // FETCH CLOUD TABLE
  // =====================================================

  Future<List<Map<String, dynamic>>> _fetch(
    String table,
    String schoolSyncId,
  ) async {
    final data = await _client
        .from(table)
        .select()
        .eq(
          'school_id',
          schoolSyncId,
        );

    return List<Map<String, dynamic>>.from(
      data,
    );
  }

  // =====================================================
  // CLASSES
  // =====================================================

  Future<void> _pullClasses(
    String schoolSyncId,
    int schoolLocalId,
    _PullStats stats,
  ) async {
    final rows = await _fetch(
      'school_classes',
      schoolSyncId,
    );

    for (final row in rows) {
      try {
        final syncId =
            _requiredCloudId(row);

        if (await _localRecordIsPending(
          'school_classes',
          syncId,
        )) {
          stats.skipped++;
          continue;
        }

        await _saveLocalRecord(
          table: 'school_classes',
          syncId: syncId,
          deletedAt: _textOrNull(
            row['deleted_at'],
          ),
          values: {
            'school_id': schoolLocalId,
            'class_name':
                row['class_name']?.toString() ?? '',
            'sort_order':
                _toInt(row['sort_order']),
            'created_at':
                _cloudTimestamp(row['created_at']),
            'updated_at':
                _cloudTimestamp(row['updated_at']),
          },
        );

        stats.applied++;
      } catch (e) {
        stats.failed++;
        stats.firstError ??= e.toString();
      }
    }
  }

  // =====================================================
  // SECTIONS
  // =====================================================

  Future<void> _pullSections(
    String schoolSyncId,
    _PullStats stats,
  ) async {
    final rows = await _fetch(
      'class_sections',
      schoolSyncId,
    );

    for (final row in rows) {
      try {
        final syncId =
            _requiredCloudId(row);

        if (await _localRecordIsPending(
          'class_sections',
          syncId,
        )) {
          stats.skipped++;
          continue;
        }

        final classSyncId =
            row['class_id']?.toString();

        final classLocalId =
            await _localIdForSyncId(
          'school_classes',
          classSyncId,
        );

        if (classLocalId == null) {
          throw Exception(
            'Parent class was not found for section.',
          );
        }

        await _saveLocalRecord(
          table: 'class_sections',
          syncId: syncId,
          deletedAt: _textOrNull(
            row['deleted_at'],
          ),
          values: {
            'class_id': classLocalId,
            'section_name':
                row['section_name']?.toString() ?? '',
            'created_at':
                _cloudTimestamp(row['created_at']),
            'updated_at':
                _cloudTimestamp(row['updated_at']),
          },
        );

        stats.applied++;
      } catch (e) {
        stats.failed++;
        stats.firstError ??= e.toString();
      }
    }
  }

  // =====================================================
  // SUBJECTS
  // =====================================================

  Future<void> _pullSubjects(
    String schoolSyncId,
    int schoolLocalId,
    _PullStats stats,
  ) async {
    final rows = await _fetch(
      'subjects',
      schoolSyncId,
    );

    for (final row in rows) {
      try {
        final syncId =
            _requiredCloudId(row);

        if (await _localRecordIsPending(
          'subjects',
          syncId,
        )) {
          stats.skipped++;
          continue;
        }

        await _saveLocalRecord(
          table: 'subjects',
          syncId: syncId,
          deletedAt: _textOrNull(
            row['deleted_at'],
          ),
          values: {
            'school_id': schoolLocalId,
            'subject_name':
                row['subject_name']?.toString() ?? '',
            'subject_code':
                _textOrEmpty(row['subject_code']),
            'is_active':
                _boolToSqlite(row['is_active']),
            'created_at':
                _cloudTimestamp(row['created_at']),
            'updated_at':
                _cloudTimestamp(row['updated_at']),
          },
        );

        stats.applied++;
      } catch (e) {
        stats.failed++;
        stats.firstError ??= e.toString();
      }
    }
  }

  // =====================================================
  // TEACHERS
  // =====================================================

  Future<void> _pullTeachers(
    String schoolSyncId,
    int schoolLocalId,
    _PullStats stats,
  ) async {
    final rows = await _fetch(
      'teachers',
      schoolSyncId,
    );

    for (final row in rows) {
      try {
        final syncId =
            _requiredCloudId(row);

        if (await _localRecordIsPending(
          'teachers',
          syncId,
        )) {
          stats.skipped++;
          continue;
        }

        await _saveLocalRecord(
          table: 'teachers',
          syncId: syncId,
          deletedAt: _textOrNull(
            row['deleted_at'],
          ),
          values: {
            'school_id': schoolLocalId,
            'employee_no':
                _textOrEmpty(row['employee_no']),
            'first_name':
                _textOrEmpty(row['first_name']),
            'last_name':
                _textOrEmpty(row['last_name']),
            'father_first_name':
                _textOrEmpty(
                  row['father_first_name'],
                ),
            'father_last_name':
                _textOrEmpty(
                  row['father_last_name'],
                ),
            'gender':
                _textOrEmpty(row['gender']),
            'date_of_birth':
                _textOrEmpty(
                  row['date_of_birth'],
                ),
            'cnic_id':
                _textOrEmpty(row['cnic_id']),
            'phone':
                _textOrEmpty(row['phone']),
            'whatsapp_number':
                _textOrEmpty(
                  row['whatsapp_number'],
                ),
            'emergency_phone':
                _textOrEmpty(
                  row['emergency_phone'],
                ),
            'email':
                _textOrEmpty(row['email']),
            'address':
                _textOrEmpty(row['address']),
            'qualification':
                _textOrEmpty(
                  row['qualification'],
                ),
            'main_subject':
                _textOrEmpty(
                  row['main_subject'],
                ),
            'joining_date':
                _textOrEmpty(
                  row['joining_date'],
                ),
            'monthly_salary':
                _toDouble(
                  row['monthly_salary'],
                ),
            'status':
                _textOrEmpty(row['status']).isEmpty
                    ? 'active'
                    : _textOrEmpty(
                        row['status'],
                      ),
            'photo_path':
                _textOrEmpty(
                  row['photo_path'],
                ),
            'created_at':
                _cloudTimestamp(row['created_at']),
            'updated_at':
                _cloudTimestamp(row['updated_at']),
          },
        );

        stats.applied++;
      } catch (e) {
        stats.failed++;
        stats.firstError ??= e.toString();
      }
    }
  }

  // =====================================================
  // STUDENTS
  // =====================================================

  Future<void> _pullStudents(
    String schoolSyncId,
    int schoolLocalId,
    _PullStats stats,
  ) async {
    final rows = await _fetch(
      'students',
      schoolSyncId,
    );

    for (final row in rows) {
      try {
        final syncId =
            _requiredCloudId(row);

        if (await _localRecordIsPending(
          'students',
          syncId,
        )) {
          stats.skipped++;
          continue;
        }

        final classSyncId =
            _textOrNull(
          row['class_id'],
        );

        final sectionSyncId =
            _textOrNull(
          row['section_id'],
        );

        final className =
            await _valueForSyncId(
                  table: 'school_classes',
                  syncId: classSyncId,
                  column: 'class_name',
                ) ??
                '';

        final sectionName =
            await _valueForSyncId(
                  table: 'class_sections',
                  syncId: sectionSyncId,
                  column: 'section_name',
                ) ??
                '';

        final firstName =
            _textOrEmpty(
          row['student_first_name'],
        );

        final lastName =
            _textOrEmpty(
          row['student_last_name'],
        );

        final fatherFirstName =
            _textOrEmpty(
          row['father_first_name'],
        );

        final fatherLastName =
            _textOrEmpty(
          row['father_last_name'],
        );

        final studentName =
            _joinNames(
          firstName,
          lastName,
        );

        final fatherName =
            _joinNames(
          fatherFirstName,
          fatherLastName,
        );

        final whatsapp =
            _textOrEmpty(
          row['whatsapp_number'],
        );

        final emergency =
            _textOrEmpty(
          row['emergency_phone'],
        );

        await _saveLocalRecord(
          table: 'students',
          syncId: syncId,
          deletedAt: _textOrNull(
            row['deleted_at'],
          ),
          values: {
            'school_id': schoolLocalId,
            'admission_no':
                _textOrEmpty(
                  row['admission_no'],
                ),
            'roll_no':
                _textOrEmpty(
                  row['roll_no'],
                ),
            'registration_no':
                _textOrEmpty(
                  row['registration_no'],
                ),
            'student_first_name':
                firstName,
            'student_last_name':
                lastName,
            'father_first_name':
                fatherFirstName,
            'father_last_name':
                fatherLastName,
            'student_name':
                studentName,
            'father_name':
                fatherName,
            'date_of_birth':
                _textOrEmpty(
                  row['date_of_birth'],
                ),
            'gender':
                _textOrEmpty(
                  row['gender'],
                ),
            'blood_group':
                _textOrEmpty(
                  row['blood_group'],
                ),
            'religion':
                _textOrEmpty(
                  row['religion'],
                ),
            'nationality':
                _textOrEmpty(
                  row['nationality'],
                ),
            'class_name':
                className,
            'section':
                sectionName,
            'phone':
                _textOrEmpty(
                  row['phone'],
                ),
            'whatsapp_number':
                whatsapp,
            'emergency_phone':
                emergency,
            'parent_phone':
                whatsapp,
            'emergency_contact':
                emergency,
            'address':
                _textOrEmpty(
                  row['address'],
                ),
            'previous_school':
                _textOrEmpty(
                  row['previous_school'],
                ),
            'admission_date':
                _textOrEmpty(
                  row['admission_date'],
                ),
            'photo_path':
                _textOrEmpty(
                  row['photo_path'],
                ),
            'status':
                _textOrEmpty(row['status']).isEmpty
                    ? 'active'
                    : _textOrEmpty(
                        row['status'],
                      ),
            'created_at':
                _cloudTimestamp(
                  row['created_at'],
                ),
            'updated_at':
                _cloudTimestamp(
                  row['updated_at'],
                ),
          },
        );

        stats.applied++;
      } catch (e) {
        stats.failed++;
        stats.firstError ??= e.toString();
      }
    }
  }

  // =====================================================
  // CLASS SUBJECT ASSIGNMENTS
  // =====================================================

  Future<void>
      _pullClassSubjectAssignments(
    String schoolSyncId,
    _PullStats stats,
  ) async {
    final rows = await _fetch(
      'class_subject_assignments',
      schoolSyncId,
    );

    for (final row in rows) {
      try {
        final syncId =
            _requiredCloudId(row);

        if (await _localRecordIsPending(
          'class_subject_assignments',
          syncId,
        )) {
          stats.skipped++;
          continue;
        }

        final deletedAt =
            _textOrNull(
          row['deleted_at'],
        );

        if (deletedAt != null) {
          await _hardDeleteLocal(
            'class_subject_assignments',
            syncId,
          );

          stats.applied++;
          continue;
        }

        final classLocalId =
            await _localIdForSyncId(
          'school_classes',
          row['class_id']?.toString(),
        );

        final subjectLocalId =
            await _localIdForSyncId(
          'subjects',
          row['subject_id']?.toString(),
        );

        if (classLocalId == null ||
            subjectLocalId == null) {
          throw Exception(
            'Class or subject was not found locally.',
          );
        }

        await _saveLocalRecord(
          table:
              'class_subject_assignments',
          syncId: syncId,
          deletedAt: null,
          values: {
            'class_id': classLocalId,
            'subject_id': subjectLocalId,
            'created_at':
                _cloudTimestamp(
                  row['created_at'],
                ),
            'updated_at':
                _cloudTimestamp(
                  row['updated_at'],
                ),
          },
        );

        stats.applied++;
      } catch (e) {
        stats.failed++;
        stats.firstError ??= e.toString();
      }
    }
  }

  // =====================================================
  // CLASS TEACHER ASSIGNMENTS
  // =====================================================

  Future<void>
      _pullClassTeacherAssignments(
    String schoolSyncId,
    _PullStats stats,
  ) async {
    final rows = await _fetch(
      'class_teacher_assignments',
      schoolSyncId,
    );

    for (final row in rows) {
      try {
        final syncId =
            _requiredCloudId(row);

        if (await _localRecordIsPending(
          'class_teacher_assignments',
          syncId,
        )) {
          stats.skipped++;
          continue;
        }

        final deletedAt =
            _textOrNull(
          row['deleted_at'],
        );

        if (deletedAt != null) {
          await _hardDeleteLocal(
            'class_teacher_assignments',
            syncId,
          );

          stats.applied++;
          continue;
        }

        final teacherLocalId =
            await _localIdForSyncId(
          'teachers',
          row['teacher_id']?.toString(),
        );

        final classLocalId =
            await _localIdForSyncId(
          'school_classes',
          row['class_id']?.toString(),
        );

        int sectionLocalId = 0;

        final sectionSyncId =
            _textOrNull(
          row['section_id'],
        );

        if (sectionSyncId != null) {
          sectionLocalId =
              await _localIdForSyncId(
                    'class_sections',
                    sectionSyncId,
                  ) ??
                  0;
        }

        if (teacherLocalId == null ||
            classLocalId == null) {
          throw Exception(
            'Teacher or class was not found locally.',
          );
        }

        await _saveLocalRecord(
          table:
              'class_teacher_assignments',
          syncId: syncId,
          deletedAt: null,
          values: {
            'teacher_id':
                teacherLocalId,
            'class_id':
                classLocalId,
            'section_id':
                sectionLocalId,
            'is_class_teacher':
                _boolToSqlite(
                  row['is_class_teacher'],
                ),
            'created_at':
                _cloudTimestamp(
                  row['created_at'],
                ),
            'updated_at':
                _cloudTimestamp(
                  row['updated_at'],
                ),
          },
        );

        stats.applied++;
      } catch (e) {
        stats.failed++;
        stats.firstError ??= e.toString();
      }
    }
  }

  // =====================================================
  // TEACHING ASSIGNMENTS
  // =====================================================

  Future<void> _pullTeachingAssignments(
    String schoolSyncId,
    _PullStats stats,
  ) async {
    final rows = await _fetch(
      'teaching_assignments',
      schoolSyncId,
    );

    for (final row in rows) {
      try {
        final syncId =
            _requiredCloudId(row);

        if (await _localRecordIsPending(
          'teaching_assignments',
          syncId,
        )) {
          stats.skipped++;
          continue;
        }

        final deletedAt =
            _textOrNull(
          row['deleted_at'],
        );

        if (deletedAt != null) {
          await _hardDeleteLocal(
            'teaching_assignments',
            syncId,
          );

          stats.applied++;
          continue;
        }

        final teacherLocalId =
            await _localIdForSyncId(
          'teachers',
          row['teacher_id']?.toString(),
        );

        final subjectLocalId =
            await _localIdForSyncId(
          'subjects',
          row['subject_id']?.toString(),
        );

        final classLocalId =
            await _localIdForSyncId(
          'school_classes',
          row['class_id']?.toString(),
        );

        int sectionLocalId = 0;

        final sectionSyncId =
            _textOrNull(
          row['section_id'],
        );

        if (sectionSyncId != null) {
          sectionLocalId =
              await _localIdForSyncId(
                    'class_sections',
                    sectionSyncId,
                  ) ??
                  0;
        }

        if (teacherLocalId == null ||
            subjectLocalId == null ||
            classLocalId == null) {
          throw Exception(
            'Teaching assignment parent record was not found locally.',
          );
        }

        await _saveLocalRecord(
          table:
              'teaching_assignments',
          syncId: syncId,
          deletedAt: null,
          values: {
            'teacher_id':
                teacherLocalId,
            'subject_id':
                subjectLocalId,
            'class_id':
                classLocalId,
            'section_id':
                sectionLocalId,
            'created_at':
                _cloudTimestamp(
                  row['created_at'],
                ),
            'updated_at':
                _cloudTimestamp(
                  row['updated_at'],
                ),
          },
        );

        stats.applied++;
      } catch (e) {
        stats.failed++;
        stats.firstError ??= e.toString();
      }
    }
  }

  // =====================================================
  // STUDENT ATTENDANCE
  // =====================================================

  Future<void> _pullStudentAttendance(
    String schoolSyncId,
    int schoolLocalId,
    _PullStats stats,
  ) async {
    final rows = await _fetch(
      'student_attendance',
      schoolSyncId,
    );

    for (final row in rows) {
      try {
        final syncId =
            _requiredCloudId(row);

        if (await _localRecordIsPending(
          'student_attendance',
          syncId,
        )) {
          stats.skipped++;
          continue;
        }

        final deletedAt =
            _textOrNull(
          row['deleted_at'],
        );

        final studentLocalId =
            await _localIdForSyncId(
          'students',
          row['student_id']?.toString(),
        );

        final classLocalId =
            await _localIdForSyncId(
          'school_classes',
          row['class_id']?.toString(),
        );

        int sectionLocalId = 0;

        final sectionSyncId =
            _textOrNull(
          row['section_id'],
        );

        if (sectionSyncId != null) {
          sectionLocalId =
              await _localIdForSyncId(
                    'class_sections',
                    sectionSyncId,
                  ) ??
                  0;
        }

        if (studentLocalId == null ||
            classLocalId == null) {
          throw Exception(
            'Attendance student or class was not found locally.',
          );
        }

        await _saveLocalRecord(
          table: 'student_attendance',
          syncId: syncId,
          deletedAt: deletedAt,
          values: {
            'school_id':
                schoolLocalId,

            'student_id':
                studentLocalId,

            'class_id':
                classLocalId,

            'section_id':
                sectionLocalId,

            'attendance_date':
                _dateOnly(
                  row['attendance_date'],
                ),

            'status':
                _textOrEmpty(
                  row['status'],
                ).isEmpty
                    ? 'present'
                    : _textOrEmpty(
                        row['status'],
                      ),

            'remarks':
                _textOrEmpty(
                  row['remarks'],
                ),

            'marked_at':
                _cloudTimestamp(
                  row['marked_at'],
                ),

            'created_at':
                _cloudTimestamp(
                  row['created_at'],
                ),

            'updated_at':
                _cloudTimestamp(
                  row['updated_at'],
                ),
          },
        );

        stats.applied++;
      } catch (e) {
        stats.failed++;
        stats.firstError ??= e.toString();
      }
    }
  }

  // =====================================================
  // SAVE CLOUD RECORD INTO SQLITE
  // =====================================================

  Future<void> _saveLocalRecord({
    required String table,
    required String syncId,
    required String? deletedAt,
    required Map<String, Object?> values,
  }) async {
    final db =
        await AppDatabase.instance.database;

    final existing =
        await db.query(
      table,
      where: 'sync_id = ?',
      whereArgs: [
        syncId,
      ],
      limit: 1,
    );

    // Do not create a new local row
    // just to store an already-deleted cloud record.
    if (existing.isEmpty &&
        deletedAt != null) {
      return;
    }

    final now =
        DateTime.now()
            .toUtc()
            .toIso8601String();

    final localValues =
        Map<String, Object?>.from(
      values,
    );

    localValues['sync_id'] =
        syncId;

    localValues['sync_status'] =
        'synced';

    localValues['last_synced_at'] =
        now;

    localValues['deleted_at'] =
        deletedAt;

    if (existing.isEmpty) {
      await db.insert(
        table,
        localValues,
      );
    } else {
      await db.update(
        table,
        localValues,
        where: 'sync_id = ?',
        whereArgs: [
          syncId,
        ],
      );
    }
  }

  // =====================================================
  // PROTECT PENDING LOCAL CHANGES
  // =====================================================

  Future<bool> _localRecordIsPending(
    String table,
    String syncId,
  ) async {
    final db =
        await AppDatabase.instance.database;

    final rows =
        await db.query(
      table,
      columns: [
        'sync_status',
      ],
      where: 'sync_id = ?',
      whereArgs: [
        syncId,
      ],
      limit: 1,
    );

    if (rows.isEmpty) {
      return false;
    }

    return rows.first['sync_status']
            ?.toString() ==
        'pending';
  }

  // =====================================================
  // LOCAL INTEGER ID FROM UUID
  // =====================================================

  Future<int?> _localIdForSyncId(
    String table,
    String? syncId,
  ) async {
    if (syncId == null ||
        syncId.isEmpty) {
      return null;
    }

    final db =
        await AppDatabase.instance.database;

    final rows =
        await db.query(
      table,
      columns: [
        'id',
      ],
      where: 'sync_id = ?',
      whereArgs: [
        syncId,
      ],
      limit: 1,
    );

    if (rows.isEmpty) {
      return null;
    }

    return rows.first['id'] as int?;
  }

  // =====================================================
  // GET LOCAL VALUE FROM UUID
  // =====================================================

  Future<String?> _valueForSyncId({
    required String table,
    required String? syncId,
    required String column,
  }) async {
    if (syncId == null ||
        syncId.isEmpty) {
      return null;
    }

    final db =
        await AppDatabase.instance.database;

    final rows =
        await db.query(
      table,
      columns: [
        column,
      ],
      where: 'sync_id = ?',
      whereArgs: [
        syncId,
      ],
      limit: 1,
    );

    if (rows.isEmpty) {
      return null;
    }

    return rows.first[column]
        ?.toString();
  }

  // =====================================================
  // HARD DELETE LOCAL RELATIONSHIP
  // =====================================================

  Future<void> _hardDeleteLocal(
    String table,
    String syncId,
  ) async {
    final db =
        await AppDatabase.instance.database;

    await db.delete(
      table,
      where: 'sync_id = ?',
      whereArgs: [
        syncId,
      ],
    );
  }

  // =====================================================
  // HELPERS
  // =====================================================

  String _requiredCloudId(
    Map<String, dynamic> row,
  ) {
    final value =
        row['id']?.toString().trim() ?? '';

    if (value.isEmpty) {
      throw Exception(
        'Cloud record UUID is missing.',
      );
    }

    return value;
  }

  String _textOrEmpty(
    Object? value,
  ) {
    return value
            ?.toString()
            .trim() ??
        '';
  }

  String? _textOrNull(
    Object? value,
  ) {
    final text =
        value?.toString().trim() ?? '';

    if (text.isEmpty) {
      return null;
    }

    return text;
  }

  int _toInt(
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
        ) ??
        0;
  }

  double _toDouble(
    Object? value,
  ) {
    if (value is double) {
      return value;
    }

    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(
          value?.toString() ?? '',
        ) ??
        0;
  }

  int _boolToSqlite(
    Object? value,
  ) {
    if (value is bool) {
      return value ? 1 : 0;
    }

    if (value is num) {
      return value.toInt() == 1
          ? 1
          : 0;
    }

    final text =
        value?.toString().toLowerCase();

    return text == 'true' ||
            text == '1'
        ? 1
        : 0;
  }

  String _cloudTimestamp(
    Object? value,
  ) {
    final text =
        value?.toString().trim() ?? '';

    if (text.isNotEmpty) {
      return text;
    }

    return DateTime.now()
        .toUtc()
        .toIso8601String();
  }

  String _dateOnly(
    Object? value,
  ) {
    final text =
        value?.toString().trim() ?? '';

    if (text.isEmpty) {
      return '';
    }

    if (text.length >= 10) {
      return text.substring(
        0,
        10,
      );
    }

    return text;
  }

  String _joinNames(
    String first,
    String last,
  ) {
    return [
      first.trim(),
      last.trim(),
    ].where(
      (value) => value.isNotEmpty,
    ).join(' ');
  }
}

// =====================================================
// INTERNAL STATS
// =====================================================

class _PullStats {
  int applied = 0;
  int skipped = 0;
  int failed = 0;

  String? firstError;
}