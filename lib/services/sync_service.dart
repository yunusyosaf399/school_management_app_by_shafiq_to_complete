import 'package:supabase_flutter/supabase_flutter.dart';

import '../database/app_database.dart';
import 'cloud_auth_service.dart';

class SyncResult {
  final int successCount;
  final int failedCount;
  final int remainingCount;
  final String message;

  const SyncResult({
    required this.successCount,
    required this.failedCount,
    required this.remainingCount,
    required this.message,
  });

  bool get success => failedCount == 0;
}

class SyncService {
  SyncService._();

  static final SyncService instance = SyncService._();

  bool _isSyncing = false;

  bool get isSyncing => _isSyncing;

  SupabaseClient get _client =>
      Supabase.instance.client;

  // =====================================================
  // START SYNCHRONIZATION
  // =====================================================

  Future<SyncResult> syncNow() async {
    if (_isSyncing) {
      final remaining =
          await AppDatabase.instance.getPendingSyncCount();

      return SyncResult(
        successCount: 0,
        failedCount: 0,
        remainingCount: remaining,
        message: 'Synchronization is already running.',
      );
    }

    if (_client.auth.currentUser == null ||
        _client.auth.currentSession == null) {
      final remaining =
          await AppDatabase.instance.getPendingSyncCount();

      return SyncResult(
        successCount: 0,
        failedCount: 0,
        remainingCount: remaining,
        message: 'Cloud account is not signed in.',
      );
    }

    _isSyncing = true;

    int successCount = 0;
    int failedCount = 0;

    try {
      // Ensure current school exists in Supabase
      // and belongs to signed-in user.
      await CloudAuthService.instance
          .connectCurrentSchool();

      final pendingItems =
          await AppDatabase.instance
              .getPendingSyncItems(
        limit: 1000,
      );

      for (final queueItem in pendingItems) {
        final queueId =
            queueItem['id'] as int;

        final entityType =
            queueItem['entity_type']
                    ?.toString() ??
                '';

        final entitySyncId =
            queueItem['entity_sync_id']
                    ?.toString() ??
                '';

        final operation =
            queueItem['operation']
                    ?.toString() ??
                'upsert';

        // connectCurrentSchool may already have
        // processed the school queue item.
        if (entityType == 'school') {
          await AppDatabase.instance
              .removeSyncQueueItem(
            queueId,
          );

          successCount++;

          continue;
        }

        try {
          if (operation == 'delete') {
            await _processDelete(
              entityType: entityType,
              syncId: entitySyncId,
            );
          } else {
            await _processUpsert(
              entityType: entityType,
              syncId: entitySyncId,
            );
          }

          await AppDatabase.instance
              .markEntitySynced(
            entityType: entityType,
            syncId: entitySyncId,
          );

          await AppDatabase.instance
              .removeSyncQueueItem(
            queueId,
          );

          successCount++;
        } catch (e) {
          failedCount++;

          await AppDatabase.instance
              .markSyncItemFailed(
            queueId: queueId,
            error: e.toString(),
          );
        }
      }
    } catch (e) {
      failedCount++;

      final remaining =
          await AppDatabase.instance
              .getPendingSyncCount();

      _isSyncing = false;

      return SyncResult(
        successCount: successCount,
        failedCount: failedCount,
        remainingCount: remaining,
        message:
            'Cloud synchronization could not start: $e',
      );
    }

    final remaining =
        await AppDatabase.instance
            .getPendingSyncCount();

    _isSyncing = false;

    if (failedCount == 0) {
      return SyncResult(
        successCount: successCount,
        failedCount: 0,
        remainingCount: remaining,
        message: remaining == 0
            ? 'All local changes are synchronized.'
            : 'Synchronization completed. '
                '$remaining item(s) remain.',
      );
    }

    return SyncResult(
      successCount: successCount,
      failedCount: failedCount,
      remainingCount: remaining,
      message:
          '$successCount item(s) synchronized. '
          '$failedCount item(s) failed. '
          '$remaining item(s) remain pending.',
    );
  }

  // =====================================================
  // UPSERT
  // =====================================================

  Future<void> _processUpsert({
    required String entityType,
    required String syncId,
  }) async {
    final row =
        await AppDatabase.instance
            .getEntityBySyncId(
      entityType: entityType,
      syncId: syncId,
    );

    if (row == null) {
      throw Exception(
        'Local $entityType record was not found.',
      );
    }

    switch (entityType) {
      case 'school_class':
        await _upsertClass(row);
        break;

      case 'class_section':
        await _upsertSection(row);
        break;

      case 'student':
        await _upsertStudent(row);
        break;

      case 'teacher':
        await _upsertTeacher(row);
        break;

      case 'subject':
        await _upsertSubject(row);
        break;

      case 'class_subject_assignment':
        await _upsertClassSubjectAssignment(
          row,
        );
        break;

      case 'class_teacher_assignment':
        await _upsertClassTeacherAssignment(
          row,
        );
        break;

      case 'teaching_assignment':
        await _upsertTeachingAssignment(
          row,
        );
        break;

      // ===============================================
      // STUDENT ATTENDANCE
      // ===============================================

      case 'student_attendance':
        await _upsertStudentAttendance(
          row,
        );
        break;

      default:
        throw Exception(
          'Unsupported synchronization entity: '
          '$entityType',
        );
    }
  }

  // =====================================================
  // DELETE
  // =====================================================

  Future<void> _processDelete({
    required String entityType,
    required String syncId,
  }) async {
    final table =
        _cloudTableForEntity(
      entityType,
    );

    if (table == null) {
      throw Exception(
        'Unsupported delete entity: $entityType',
      );
    }

    // Keep a cloud tombstone instead of permanently
    // deleting the cloud record.
    await _client
        .from(table)
        .update({
          'deleted_at':
              DateTime.now()
                  .toUtc()
                  .toIso8601String(),
        })
        .eq(
          'id',
          syncId,
        );
  }

  // =====================================================
  // SCHOOL CLASS
  // =====================================================

  Future<void> _upsertClass(
    Map<String, Object?> row,
  ) async {
    final schoolSyncId =
        await _requireSchoolSyncId();

    final syncId =
        _requiredText(
      row,
      'sync_id',
    );

    await _client
        .from('school_classes')
        .upsert(
      {
        'id':
            syncId,

        'school_id':
            schoolSyncId,

        'class_name':
            _requiredText(
          row,
          'class_name',
        ),

        'sort_order':
            row['sort_order'] ?? 0,

        'is_active':
            true,

        'created_at':
            _timestamp(
          row['created_at'],
        ),

        'updated_at':
            _timestamp(
          row['updated_at'],
        ),

        'deleted_at':
            _nullIfEmpty(
          row['deleted_at'],
        ),
      },
      onConflict: 'id',
    );
  }

  // =====================================================
  // CLASS SECTION
  // =====================================================

  Future<void> _upsertSection(
    Map<String, Object?> row,
  ) async {
    final schoolSyncId =
        await _requireSchoolSyncId();

    final classId =
        _requiredInt(
      row,
      'class_id',
    );

    final classSyncId =
        await _requireParentSyncId(
      entityType: 'school_class',
      localId: classId,
    );

    await _client
        .from('class_sections')
        .upsert(
      {
        'id':
            _requiredText(
          row,
          'sync_id',
        ),

        'school_id':
            schoolSyncId,

        'class_id':
            classSyncId,

        'section_name':
            _requiredText(
          row,
          'section_name',
        ),

        'is_active':
            true,

        'created_at':
            _timestamp(
          row['created_at'],
        ),

        'updated_at':
            _timestamp(
          row['updated_at'],
        ),

        'deleted_at':
            _nullIfEmpty(
          row['deleted_at'],
        ),
      },
      onConflict: 'id',
    );
  }

  // =====================================================
  // STUDENT
  // =====================================================

  Future<void> _upsertStudent(
    Map<String, Object?> row,
  ) async {
    final schoolSyncId =
        await _requireSchoolSyncId();

    final className =
        row['class_name']
                ?.toString()
                .trim() ??
            '';

    final sectionName =
        row['section']
                ?.toString()
                .trim() ??
            '';

    String? classSyncId;
    String? sectionSyncId;

    if (className.isNotEmpty) {
      classSyncId =
          await _findClassSyncIdByName(
        className,
      );

      if (classSyncId == null) {
        throw Exception(
          'Class "$className" has no local UUID.',
        );
      }

      if (sectionName.isNotEmpty) {
        sectionSyncId =
            await _findSectionSyncId(
          className: className,
          sectionName: sectionName,
        );

        if (sectionSyncId == null) {
          throw Exception(
            'Section "$sectionName" for '
            '"$className" has no local UUID.',
          );
        }
      }
    }

    await _client
        .from('students')
        .upsert(
      {
        'id':
            _requiredText(
          row,
          'sync_id',
        ),

        'school_id':
            schoolSyncId,

        'admission_no':
            _requiredText(
          row,
          'admission_no',
        ),

        'roll_no':
            _nullIfEmpty(
          row['roll_no'],
        ),

        'registration_no':
            _nullIfEmpty(
          row['registration_no'],
        ),

        'student_first_name':
            _requiredText(
          row,
          'student_first_name',
        ),

        'student_last_name':
            _nullIfEmpty(
          row['student_last_name'],
        ),

        'father_first_name':
            _nullIfEmpty(
          row['father_first_name'],
        ),

        'father_last_name':
            _nullIfEmpty(
          row['father_last_name'],
        ),

        'date_of_birth':
            _nullIfEmpty(
          row['date_of_birth'],
        ),

        'gender':
            _nullIfEmpty(
          row['gender'],
        ),

        'blood_group':
            _nullIfEmpty(
          row['blood_group'],
        ),

        'religion':
            _nullIfEmpty(
          row['religion'],
        ),

        'nationality':
            _nullIfEmpty(
          row['nationality'],
        ),

        'class_id':
            classSyncId,

        'section_id':
            sectionSyncId,

        'phone':
            _nullIfEmpty(
          row['phone'],
        ),

        'whatsapp_number':
            _nullIfEmpty(
          row['whatsapp_number'],
        ),

        'emergency_phone':
            _nullIfEmpty(
          row['emergency_phone'],
        ),

        'address':
            _nullIfEmpty(
          row['address'],
        ),

        'previous_school':
            _nullIfEmpty(
          row['previous_school'],
        ),

        'admission_date':
            _nullIfEmpty(
          row['admission_date'],
        ),

        'photo_path':
            _nullIfEmpty(
          row['photo_path'],
        ),

        'status':
            _nullIfEmpty(
                  row['status'],
                ) ??
                'active',

        'created_at':
            _timestamp(
          row['created_at'],
        ),

        'updated_at':
            _timestamp(
          row['updated_at'],
        ),

        'deleted_at':
            _nullIfEmpty(
          row['deleted_at'],
        ),
      },
      onConflict: 'id',
    );
  }

  // =====================================================
  // TEACHER
  // =====================================================

  Future<void> _upsertTeacher(
    Map<String, Object?> row,
  ) async {
    final schoolSyncId =
        await _requireSchoolSyncId();

    await _client
        .from('teachers')
        .upsert(
      {
        'id':
            _requiredText(
          row,
          'sync_id',
        ),

        'school_id':
            schoolSyncId,

        'employee_no':
            _requiredText(
          row,
          'employee_no',
        ),

        'first_name':
            _requiredText(
          row,
          'first_name',
        ),

        'last_name':
            _nullIfEmpty(
          row['last_name'],
        ),

        'father_first_name':
            _nullIfEmpty(
          row['father_first_name'],
        ),

        'father_last_name':
            _nullIfEmpty(
          row['father_last_name'],
        ),

        'gender':
            _nullIfEmpty(
          row['gender'],
        ),

        'date_of_birth':
            _nullIfEmpty(
          row['date_of_birth'],
        ),

        'cnic_id':
            _nullIfEmpty(
          row['cnic_id'],
        ),

        'phone':
            _nullIfEmpty(
          row['phone'],
        ),

        'whatsapp_number':
            _nullIfEmpty(
          row['whatsapp_number'],
        ),

        'emergency_phone':
            _nullIfEmpty(
          row['emergency_phone'],
        ),

        'email':
            _nullIfEmpty(
          row['email'],
        ),

        'address':
            _nullIfEmpty(
          row['address'],
        ),

        'qualification':
            _nullIfEmpty(
          row['qualification'],
        ),

        'main_subject':
            _nullIfEmpty(
          row['main_subject'],
        ),

        'joining_date':
            _nullIfEmpty(
          row['joining_date'],
        ),

        'monthly_salary':
            row['monthly_salary'] ?? 0,

        'status':
            _nullIfEmpty(
                  row['status'],
                ) ??
                'active',

        'photo_path':
            _nullIfEmpty(
          row['photo_path'],
        ),

        'created_at':
            _timestamp(
          row['created_at'],
        ),

        'updated_at':
            _timestamp(
          row['updated_at'],
        ),

        'deleted_at':
            _nullIfEmpty(
          row['deleted_at'],
        ),
      },
      onConflict: 'id',
    );
  }

  // =====================================================
  // SUBJECT
  // =====================================================

  Future<void> _upsertSubject(
    Map<String, Object?> row,
  ) async {
    final schoolSyncId =
        await _requireSchoolSyncId();

    await _client
        .from('subjects')
        .upsert(
      {
        'id':
            _requiredText(
          row,
          'sync_id',
        ),

        'school_id':
            schoolSyncId,

        'subject_name':
            _requiredText(
          row,
          'subject_name',
        ),

        'subject_code':
            _nullIfEmpty(
          row['subject_code'],
        ),

        'is_active':
            _sqliteBool(
          row['is_active'],
        ),

        'created_at':
            _timestamp(
          row['created_at'],
        ),

        'updated_at':
            _timestamp(
          row['updated_at'],
        ),

        'deleted_at':
            _nullIfEmpty(
          row['deleted_at'],
        ),
      },
      onConflict: 'id',
    );
  }

  // =====================================================
  // CLASS SUBJECT ASSIGNMENT
  // =====================================================

  Future<void> _upsertClassSubjectAssignment(
    Map<String, Object?> row,
  ) async {
    final schoolSyncId =
        await _requireSchoolSyncId();

    final classSyncId =
        await _requireParentSyncId(
      entityType: 'school_class',
      localId:
          _requiredInt(
        row,
        'class_id',
      ),
    );

    final subjectSyncId =
        await _requireParentSyncId(
      entityType: 'subject',
      localId:
          _requiredInt(
        row,
        'subject_id',
      ),
    );

    await _client
        .from(
          'class_subject_assignments',
        )
        .upsert(
      {
        'id':
            _requiredText(
          row,
          'sync_id',
        ),

        'school_id':
            schoolSyncId,

        'class_id':
            classSyncId,

        'subject_id':
            subjectSyncId,

        'created_at':
            _timestamp(
          row['created_at'],
        ),

        'updated_at':
            _timestamp(
          row['updated_at'],
        ),

        'deleted_at':
            _nullIfEmpty(
          row['deleted_at'],
        ),
      },
      onConflict: 'id',
    );
  }

  // =====================================================
  // CLASS TEACHER ASSIGNMENT
  // =====================================================

  Future<void> _upsertClassTeacherAssignment(
    Map<String, Object?> row,
  ) async {
    final schoolSyncId =
        await _requireSchoolSyncId();

    final teacherSyncId =
        await _requireParentSyncId(
      entityType: 'teacher',
      localId:
          _requiredInt(
        row,
        'teacher_id',
      ),
    );

    final classSyncId =
        await _requireParentSyncId(
      entityType: 'school_class',
      localId:
          _requiredInt(
        row,
        'class_id',
      ),
    );

    final sectionLocalId =
        _requiredInt(
      row,
      'section_id',
    );

    String? sectionSyncId;

    if (sectionLocalId > 0) {
      sectionSyncId =
          await _requireParentSyncId(
        entityType: 'class_section',
        localId: sectionLocalId,
      );
    }

    await _client
        .from(
          'class_teacher_assignments',
        )
        .upsert(
      {
        'id':
            _requiredText(
          row,
          'sync_id',
        ),

        'school_id':
            schoolSyncId,

        'teacher_id':
            teacherSyncId,

        'class_id':
            classSyncId,

        'section_id':
            sectionSyncId,

        'is_class_teacher':
            _sqliteBool(
          row['is_class_teacher'],
        ),

        'created_at':
            _timestamp(
          row['created_at'],
        ),

        'updated_at':
            _timestamp(
          row['updated_at'],
        ),

        'deleted_at':
            _nullIfEmpty(
          row['deleted_at'],
        ),
      },
      onConflict: 'id',
    );
  }

  // =====================================================
  // TEACHING ASSIGNMENT
  // =====================================================

  Future<void> _upsertTeachingAssignment(
    Map<String, Object?> row,
  ) async {
    final schoolSyncId =
        await _requireSchoolSyncId();

    final teacherSyncId =
        await _requireParentSyncId(
      entityType: 'teacher',
      localId:
          _requiredInt(
        row,
        'teacher_id',
      ),
    );

    final subjectSyncId =
        await _requireParentSyncId(
      entityType: 'subject',
      localId:
          _requiredInt(
        row,
        'subject_id',
      ),
    );

    final classSyncId =
        await _requireParentSyncId(
      entityType: 'school_class',
      localId:
          _requiredInt(
        row,
        'class_id',
      ),
    );

    final sectionLocalId =
        _requiredInt(
      row,
      'section_id',
    );

    String? sectionSyncId;

    if (sectionLocalId > 0) {
      sectionSyncId =
          await _requireParentSyncId(
        entityType: 'class_section',
        localId: sectionLocalId,
      );
    }

    await _client
        .from(
          'teaching_assignments',
        )
        .upsert(
      {
        'id':
            _requiredText(
          row,
          'sync_id',
        ),

        'school_id':
            schoolSyncId,

        'teacher_id':
            teacherSyncId,

        'subject_id':
            subjectSyncId,

        'class_id':
            classSyncId,

        'section_id':
            sectionSyncId,

        'created_at':
            _timestamp(
          row['created_at'],
        ),

        'updated_at':
            _timestamp(
          row['updated_at'],
        ),

        'deleted_at':
            _nullIfEmpty(
          row['deleted_at'],
        ),
      },
      onConflict: 'id',
    );
  }

  // =====================================================
  // STUDENT ATTENDANCE
  // =====================================================

  Future<void> _upsertStudentAttendance(
    Map<String, Object?> row,
  ) async {
    final schoolSyncId =
        await _requireSchoolSyncId();

    // -------------------------------------------------
    // STUDENT
    // -------------------------------------------------

    final studentLocalId =
        _requiredInt(
      row,
      'student_id',
    );

    final studentSyncId =
        await _requireParentSyncId(
      entityType: 'student',
      localId: studentLocalId,
    );

    // -------------------------------------------------
    // CLASS
    // -------------------------------------------------

    final classLocalId =
        _requiredInt(
      row,
      'class_id',
    );

    final classSyncId =
        await _requireParentSyncId(
      entityType: 'school_class',
      localId: classLocalId,
    );

    // -------------------------------------------------
    // SECTION
    // -------------------------------------------------

    final sectionLocalId =
        _requiredInt(
      row,
      'section_id',
    );

    String? sectionSyncId;

    // Local section 0 means no specific section.
    // Supabase must receive NULL instead of 0.
    if (sectionLocalId > 0) {
      sectionSyncId =
          await _requireParentSyncId(
        entityType: 'class_section',
        localId: sectionLocalId,
      );
    }

    // -------------------------------------------------
    // STATUS
    // -------------------------------------------------

    final status =
        _requiredText(
      row,
      'status',
    ).toLowerCase();

    if (!_validAttendanceStatus(
      status,
    )) {
      throw Exception(
        'Invalid attendance status: $status',
      );
    }

    // -------------------------------------------------
    // CLOUD UPSERT
    // -------------------------------------------------

    await _client
        .from('student_attendance')
        .upsert(
      {
        'id':
            _requiredText(
          row,
          'sync_id',
        ),

        'school_id':
            schoolSyncId,

        'student_id':
            studentSyncId,

        'class_id':
            classSyncId,

        'section_id':
            sectionSyncId,

        'attendance_date':
            _requiredText(
          row,
          'attendance_date',
        ),

        'status':
            status,

        'remarks':
            _nullIfEmpty(
          row['remarks'],
        ),

        'marked_at':
            _timestamp(
          row['marked_at'],
        ),

        'created_at':
            _timestamp(
          row['created_at'],
        ),

        'updated_at':
            _timestamp(
          row['updated_at'],
        ),

        'deleted_at':
            _nullIfEmpty(
          row['deleted_at'],
        ),
      },
      onConflict: 'id',
    );
  }

  // =====================================================
  // FIND CLASS BY LOCAL NAME
  // =====================================================

  Future<String?> _findClassSyncIdByName(
    String className,
  ) async {
    final db =
        await AppDatabase.instance.database;

    final schoolId =
        await AppDatabase.instance
            .getSchoolId();

    if (schoolId == null) {
      return null;
    }

    final rows =
        await db.query(
      'school_classes',
      columns: [
        'sync_id',
      ],
      where: '''
        school_id = ?
        AND LOWER(class_name) = LOWER(?)
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        schoolId,
        className.trim(),
      ],
      limit: 1,
    );

    if (rows.isEmpty) {
      return null;
    }

    final value =
        rows.first['sync_id']
            ?.toString()
            .trim();

    if (value == null ||
        value.isEmpty) {
      return null;
    }

    return value;
  }

  // =====================================================
  // FIND SECTION BY CLASS + SECTION NAME
  // =====================================================

  Future<String?> _findSectionSyncId({
    required String className,
    required String sectionName,
  }) async {
    final db =
        await AppDatabase.instance.database;

    final schoolId =
        await AppDatabase.instance
            .getSchoolId();

    if (schoolId == null) {
      return null;
    }

    final rows =
        await db.rawQuery(
      '''
      SELECT
        cs.sync_id

      FROM class_sections cs

      INNER JOIN school_classes sc
        ON sc.id = cs.class_id

      WHERE sc.school_id = ?

      AND LOWER(sc.class_name) =
          LOWER(?)

      AND LOWER(cs.section_name) =
          LOWER(?)

      AND sc.deleted_at IS NULL
      AND cs.deleted_at IS NULL

      LIMIT 1
      ''',
      [
        schoolId,
        className.trim(),
        sectionName.trim(),
      ],
    );

    if (rows.isEmpty) {
      return null;
    }

    final value =
        rows.first['sync_id']
            ?.toString()
            .trim();

    if (value == null ||
        value.isEmpty) {
      return null;
    }

    return value;
  }

  // =====================================================
  // SCHOOL UUID
  // =====================================================

  Future<String> _requireSchoolSyncId() async {
    final syncId =
        await AppDatabase.instance
            .getSchoolSyncId();

    if (syncId == null ||
        syncId.trim().isEmpty) {
      throw Exception(
        'School cloud UUID was not found.',
      );
    }

    return syncId;
  }

  // =====================================================
  // CONVERT LOCAL INTEGER FK -> UUID
  // =====================================================

  Future<String> _requireParentSyncId({
    required String entityType,
    required int localId,
  }) async {
    final syncId =
        await AppDatabase.instance
            .getSyncIdForLocalId(
      entityType: entityType,
      localId: localId,
    );

    if (syncId == null ||
        syncId.trim().isEmpty) {
      throw Exception(
        'Cloud UUID was not found for '
        '$entityType local ID $localId.',
      );
    }

    return syncId;
  }

  // =====================================================
  // CLOUD TABLE
  // =====================================================

  String? _cloudTableForEntity(
    String entityType,
  ) {
    switch (entityType) {
      case 'school':
        return 'schools';

      case 'school_class':
        return 'school_classes';

      case 'class_section':
        return 'class_sections';

      case 'student':
        return 'students';

      case 'teacher':
        return 'teachers';

      case 'subject':
        return 'subjects';

      case 'class_subject_assignment':
        return 'class_subject_assignments';

      case 'class_teacher_assignment':
        return 'class_teacher_assignments';

      case 'teaching_assignment':
        return 'teaching_assignments';

      // ===============================================
      // STUDENT ATTENDANCE
      // ===============================================

      case 'student_attendance':
        return 'student_attendance';

      default:
        return null;
    }
  }

  // =====================================================
  // HELPERS
  // =====================================================

  String _requiredText(
    Map<String, Object?> row,
    String key,
  ) {
    final value =
        row[key]
                ?.toString()
                .trim() ??
            '';

    if (value.isEmpty) {
      throw Exception(
        '$key is missing.',
      );
    }

    return value;
  }

  int _requiredInt(
    Map<String, Object?> row,
    String key,
  ) {
    final value =
        row[key];

    if (value is int) {
      return value;
    }

    if (value is num) {
      return value.toInt();
    }

    final parsed =
        int.tryParse(
      value?.toString() ?? '',
    );

    if (parsed == null) {
      throw Exception(
        '$key is not a valid integer.',
      );
    }

    return parsed;
  }

  bool _sqliteBool(
    Object? value,
  ) {
    if (value is bool) {
      return value;
    }

    if (value is int) {
      return value == 1;
    }

    if (value is num) {
      return value.toInt() == 1;
    }

    final text =
        value
            ?.toString()
            .toLowerCase();

    return text == '1' ||
        text == 'true';
  }

  String? _nullIfEmpty(
    Object? value,
  ) {
    if (value == null) {
      return null;
    }

    final text =
        value
            .toString()
            .trim();

    if (text.isEmpty) {
      return null;
    }

    return text;
  }

  String _timestamp(
    Object? value,
  ) {
    final text =
        value
                ?.toString()
                .trim() ??
            '';

    if (text.isNotEmpty) {
      return text;
    }

    return DateTime.now()
        .toUtc()
        .toIso8601String();
  }

  bool _validAttendanceStatus(
    String status,
  ) {
    return status == 'present' ||
        status == 'absent' ||
        status == 'late' ||
        status == 'leave';
  }
}