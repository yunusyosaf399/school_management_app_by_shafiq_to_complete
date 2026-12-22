import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:sqflite/sqflite.dart' as mobile;

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../core/school_profile.dart';

enum AuthStatus {
  success,
  invalidPassword,
  userNotFound,
  locked,
}

class AuthResult {
  final AuthStatus status;
  final Map<String, Object?>? user;
  final int attemptsRemaining;
  final DateTime? lockUntil;

  const AuthResult({
    required this.status,
    this.user,
    this.attemptsRemaining = 3,
    this.lockUntil,
  });
}

class AppDatabase {
  AppDatabase._(this._fileName);

  static final _legacy = AppDatabase._('school_management.db');
  static final _scopeKey = Object();
  static final _schoolFiles = <String, AppDatabase>{};
  static AppDatabase? _active;
  static bool _requireVerifiedSchool = false;

  static AppDatabase get instance {
    final scoped = Zone.current[_scopeKey] as AppDatabase?;
    if (scoped != null) return scoped;
    if (_active != null) return _active!;
    if (!_requireVerifiedSchool) return _legacy;
    throw StateError('Sign in to open a school workspace.');
  }

  static void requireVerifiedSchool() => _requireVerifiedSchool = true;

  static void setActive(AppDatabase? value) => _active = value;

  /// Call only after the backend has verified ownership of the school UUID.
  static Future<AppDatabase> forOwnedSchool(String schoolId) async {
    if (!RegExp(r'^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$')
        .hasMatch(schoolId)) {
      throw ArgumentError.value(schoolId, 'schoolId', 'Invalid school ID');
    }

    final path = await _legacy._path();
    final factory = _factory;
    if (await factory.databaseExists(path)) {
      // Inspect an old install without upgrading or writing to the database of
      // another school. An exact UUID match is required to reuse its records.
      final previous = await factory.openDatabase(path, options:
          OpenDatabaseOptions(readOnly: true, singleInstance: false));
      try {
        final columns = await previous.rawQuery('PRAGMA table_info(schools)');
        if (columns.any((column) => column['name'] == 'sync_id') &&
            columns.any((column) => column['name'] == 'deleted_at')) {
          final rows = await previous.query('schools', columns: ['sync_id'],
              where: 'deleted_at IS NULL', limit: 2);
          if (rows.length == 1 && rows.single['sync_id'] == schoolId) {
            return _legacy;
          }
        }
      } finally {
        await previous.close();
      }
    }
    return _schoolFiles.putIfAbsent(schoolId, () => AppDatabase._('school_$schoolId.db'));
  }

  T inScope<T>(T Function() work) =>
      runZoned(work, zoneValues: {_scopeKey: this});

  static const Uuid _uuid = Uuid();
  final String _fileName;
  Future<Database>? _opening;

  Future<Database> get database async {
    try {
      return await (_opening ??= _openDatabase());
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  static DatabaseFactory get _factory {
    final isMobile = Platform.isAndroid || Platform.isIOS;
    if (!isMobile) sqfliteFfiInit();
    return isMobile ? mobile.databaseFactory : databaseFactoryFfi;
  }

  Future<String> _path() async =>
      p.join((await getApplicationSupportDirectory()).path, _fileName);

  Future<Database> _openDatabase() async {
    final factory = _factory;
    final databasePath = await _path();
    return factory.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(
        version: 11,
        onCreate: _createDatabase,
        onUpgrade: _upgradeDatabase,
      ),
    );
  }

  // =====================================================
  // CREATE DATABASE
  // =====================================================

  Future<void> _createDatabase(
    Database db,
    int version,
  ) async {
    await db.execute('''
      CREATE TABLE schools (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        sync_id TEXT NOT NULL UNIQUE,

        school_name TEXT NOT NULL,
        address TEXT,
        phone TEXT,
        email TEXT,
        logo_base64 TEXT,

        sync_status TEXT NOT NULL DEFAULT 'pending',
        last_synced_at TEXT,
        deleted_at TEXT,

        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE academic_years (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        school_id INTEGER NOT NULL,

        academic_year TEXT NOT NULL,

        is_active INTEGER NOT NULL DEFAULT 1,

        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        school_id INTEGER NOT NULL,

        full_name TEXT NOT NULL,

        username TEXT NOT NULL UNIQUE,

        password_hash TEXT NOT NULL,

        role TEXT NOT NULL,

        is_active INTEGER NOT NULL DEFAULT 1,

        failed_attempts INTEGER NOT NULL DEFAULT 0,

        lock_until TEXT,

        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE app_settings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        setting_key TEXT NOT NULL UNIQUE,

        setting_value TEXT
      )
    ''');

    await _createStudentsTable(db);
    await _createClassesTables(db);
    await _createTeachersTables(db);
    await _createSubjectsTables(db);
    await _createAttendanceTable(db);
    await _createSyncQueueTable(db);
    await _createSyncIndexes(db);
  }

  // =====================================================
  // DATABASE UPGRADE
  // =====================================================

  Future<void> _upgradeDatabase(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    // VERSION 2
    if (oldVersion < 2) {
      await _addColumnIfMissing(
        db,
        'users',
        'failed_attempts',
        "failed_attempts INTEGER NOT NULL DEFAULT 0",
      );

      await _addColumnIfMissing(
        db,
        'users',
        'lock_until',
        'lock_until TEXT',
      );
    }

    // VERSION 3
    if (oldVersion < 3) {
      await _createStudentsTable(db);
    }

    // VERSION 4
    if (oldVersion < 4) {
      await _addColumnIfMissing(
        db,
        'students',
        'student_first_name',
        "student_first_name TEXT NOT NULL DEFAULT ''",
      );

      await _addColumnIfMissing(
        db,
        'students',
        'student_last_name',
        "student_last_name TEXT NOT NULL DEFAULT ''",
      );

      await _addColumnIfMissing(
        db,
        'students',
        'father_first_name',
        "father_first_name TEXT NOT NULL DEFAULT ''",
      );

      await _addColumnIfMissing(
        db,
        'students',
        'father_last_name',
        "father_last_name TEXT NOT NULL DEFAULT ''",
      );

      await _addColumnIfMissing(
        db,
        'students',
        'whatsapp_number',
        "whatsapp_number TEXT DEFAULT ''",
      );

      await _addColumnIfMissing(
        db,
        'students',
        'emergency_phone',
        "emergency_phone TEXT DEFAULT ''",
      );

      await db.execute('''
        UPDATE students
        SET student_first_name = student_name
        WHERE (
          student_first_name IS NULL
          OR student_first_name = ''
        )
      ''');

      await db.execute('''
        UPDATE students
        SET father_first_name = father_name
        WHERE (
          father_first_name IS NULL
          OR father_first_name = ''
        )
      ''');

      await db.execute('''
        UPDATE students
        SET whatsapp_number = parent_phone
        WHERE (
          whatsapp_number IS NULL
          OR whatsapp_number = ''
        )
      ''');

      await db.execute('''
        UPDATE students
        SET emergency_phone = emergency_contact
        WHERE (
          emergency_phone IS NULL
          OR emergency_phone = ''
        )
      ''');
    }

    // VERSION 5
    if (oldVersion < 5) {
      await _createClassesTables(db);
    }

    // VERSION 6
    if (oldVersion < 6) {
      await _createTeachersTables(db);
    }

    // VERSION 7
    if (oldVersion < 7) {
      await _createSubjectsTables(db);
    }

    // VERSION 8
    if (oldVersion < 8) {
      await _createSyncQueueTable(db);

      await _ensureVersion8Columns(db);

      await _backfillSyncIds(db);

      await _createSyncIndexes(db);

      await _queueExistingRecords(db);
    }

    // VERSION 9
    if (oldVersion < 9) {
      await _createAttendanceTable(db);
    }

    // Databases created directly at version 10 may still lack this column.
    if (oldVersion < 11) {
      await _addColumnIfMissing(db, 'schools', 'logo_base64', 'logo_base64 TEXT');
    }
  }

  // =====================================================
  // COLUMN HELPERS
  // =====================================================

  Future<bool> _columnExists(
    Database db,
    String table,
    String column,
  ) async {
    final columns = await db.rawQuery(
      'PRAGMA table_info($table)',
    );

    return columns.any(
      (row) => row['name']?.toString() == column,
    );
  }

  Future<void> _addColumnIfMissing(
    Database db,
    String table,
    String column,
    String definition,
  ) async {
    final exists = await _columnExists(
      db,
      table,
      column,
    );

    if (!exists) {
      await db.execute(
        'ALTER TABLE $table '
        'ADD COLUMN $definition',
      );
    }
  }

  // =====================================================
  // VERSION 8 MIGRATION
  // =====================================================

  Future<void> _ensureVersion8Columns(
    Database db,
  ) async {
    final syncTables = [
      'schools',
      'school_classes',
      'class_sections',
      'students',
      'teachers',
      'subjects',
      'class_subject_assignments',
      'class_teacher_assignments',
      'teaching_assignments',
    ];

    for (final table in syncTables) {
      await _addColumnIfMissing(
        db,
        table,
        'sync_id',
        'sync_id TEXT',
      );

      await _addColumnIfMissing(
        db,
        table,
        'sync_status',
        "sync_status TEXT NOT NULL DEFAULT 'pending'",
      );

      await _addColumnIfMissing(
        db,
        table,
        'last_synced_at',
        'last_synced_at TEXT',
      );

      await _addColumnIfMissing(
        db,
        table,
        'deleted_at',
        'deleted_at TEXT',
      );
    }

    await _addColumnIfMissing(
      db,
      'schools',
      'updated_at',
      'updated_at TEXT',
    );

    await db.execute('''
      UPDATE schools
      SET updated_at = created_at
      WHERE updated_at IS NULL
    ''');
  }

  Future<void> _backfillSyncIds(
    Database db,
  ) async {
    final tables = [
      'schools',
      'school_classes',
      'class_sections',
      'students',
      'teachers',
      'subjects',
      'class_subject_assignments',
      'class_teacher_assignments',
      'teaching_assignments',
    ];

    for (final table in tables) {
      final rows = await db.query(
        table,
        columns: [
          'id',
          'sync_id',
        ],
      );

      for (final row in rows) {
        final syncId =
            row['sync_id']?.toString() ?? '';

        if (syncId.isEmpty) {
          await db.update(
            table,
            {
              'sync_id': _uuid.v4(),
              'sync_status': 'pending',
            },
            where: 'id = ?',
            whereArgs: [
              row['id'],
            ],
          );
        }
      }
    }
  }

  Future<void> _createSyncIndexes(
    Database db,
  ) async {
    final tables = [
      'schools',
      'school_classes',
      'class_sections',
      'students',
      'teachers',
      'subjects',
      'class_subject_assignments',
      'class_teacher_assignments',
      'teaching_assignments',
    ];

    for (final table in tables) {
      await db.execute('''
        CREATE UNIQUE INDEX IF NOT EXISTS
        idx_${table}_sync_id
        ON $table(sync_id)
      ''');
    }
  }

  Future<void> _queueExistingRecords(
    Database db,
  ) async {
    final items = <Map<String, Object>>[
      {
        'table': 'schools',
        'entity': 'school',
        'priority': 10,
      },
      {
        'table': 'school_classes',
        'entity': 'school_class',
        'priority': 20,
      },
      {
        'table': 'class_sections',
        'entity': 'class_section',
        'priority': 30,
      },
      {
        'table': 'students',
        'entity': 'student',
        'priority': 40,
      },
      {
        'table': 'teachers',
        'entity': 'teacher',
        'priority': 40,
      },
      {
        'table': 'subjects',
        'entity': 'subject',
        'priority': 40,
      },
      {
        'table': 'class_subject_assignments',
        'entity': 'class_subject_assignment',
        'priority': 50,
      },
      {
        'table': 'class_teacher_assignments',
        'entity': 'class_teacher_assignment',
        'priority': 50,
      },
      {
        'table': 'teaching_assignments',
        'entity': 'teaching_assignment',
        'priority': 60,
      },
    ];

    for (final item in items) {
      final table =
          item['table'] as String;

      final entity =
          item['entity'] as String;

      final priority =
          item['priority'] as int;

      final rows = await db.query(
        table,
        columns: [
          'sync_id',
          'deleted_at',
        ],
      );

      for (final row in rows) {
        final syncId =
            row['sync_id']?.toString() ?? '';

        if (syncId.isEmpty) {
          continue;
        }

        final deletedAt =
            row['deleted_at']?.toString();

        await _queueSync(
          db,
          entityType: entity,
          entitySyncId: syncId,
          operation:
              deletedAt == null ||
                      deletedAt.isEmpty
                  ? 'upsert'
                  : 'delete',
          priority: priority,
        );
      }
    }
  }

  // =====================================================
  // SYNC QUEUE
  // =====================================================

  Future<void> _createSyncQueueTable(
    Database db,
  ) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_queue (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        entity_type TEXT NOT NULL,
        entity_sync_id TEXT NOT NULL,

        operation TEXT NOT NULL,

        priority INTEGER NOT NULL DEFAULT 100,

        attempt_count INTEGER NOT NULL DEFAULT 0,

        last_error TEXT,

        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,

        UNIQUE(
          entity_type,
          entity_sync_id
        )
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS
      idx_sync_queue_priority
      ON sync_queue(
        priority,
        created_at
      )
    ''');
  }

  Future<void> _queueSync(
    DatabaseExecutor executor, {
    required String entityType,
    required String entitySyncId,
    required String operation,
    required int priority,
  }) async {
    final now =
        DateTime.now().toIso8601String();

    final existing =
        await executor.query(
      'sync_queue',
      columns: [
        'id',
      ],
      where: '''
        entity_type = ?
        AND entity_sync_id = ?
      ''',
      whereArgs: [
        entityType,
        entitySyncId,
      ],
      limit: 1,
    );

    if (existing.isEmpty) {
      await executor.insert(
        'sync_queue',
        {
          'entity_type': entityType,
          'entity_sync_id': entitySyncId,
          'operation': operation,
          'priority': priority,
          'attempt_count': 0,
          'last_error': null,
          'created_at': now,
          'updated_at': now,
        },
      );
    } else {
      await executor.update(
        'sync_queue',
        {
          'operation': operation,
          'priority': priority,
          'attempt_count': 0,
          'last_error': null,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [
          existing.first['id'],
        ],
      );
    }
  }

  Future<int> getPendingSyncCount() async {
    final db = await database;

    final result =
        await db.rawQuery(
      '''
      SELECT COUNT(*) AS total
      FROM sync_queue
      ''',
    );

    return (result.first['total']
            as int?) ??
        0;
  }

  Future<List<Map<String, Object?>>>
      getPendingSyncItems({
    int limit = 100,
  }) async {
    final db = await database;

    return db.query(
      'sync_queue',
      orderBy:
          'priority ASC, created_at ASC',
      limit: limit,
    );
  }

  Future<void> markSyncItemFailed({
    required int queueId,
    required String error,
  }) async {
    final db = await database;

    await db.rawUpdate(
      '''
      UPDATE sync_queue
      SET
        attempt_count =
          attempt_count + 1,
        last_error = ?,
        updated_at = ?
      WHERE id = ?
      ''',
      [
        error,
        DateTime.now()
            .toIso8601String(),
        queueId,
      ],
    );
  }

  Future<void> removeSyncQueueItem(
    int queueId,
  ) async {
    final db = await database;

    await db.delete(
      'sync_queue',
      where: 'id = ?',
      whereArgs: [
        queueId,
      ],
    );
  }

  String? _tableForEntity(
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

      case 'student_attendance':
        return 'student_attendance';

      default:
        return null;
    }
  }

  Future<void> markEntitySynced({
    required String entityType,
    required String syncId,
  }) async {
    final table =
        _tableForEntity(entityType);

    if (table == null) {
      return;
    }

    final db = await database;

    await db.update(
      table,
      {
        'sync_status': 'synced',
        'last_synced_at':
            DateTime.now()
                .toIso8601String(),
      },
      where: 'sync_id = ?',
      whereArgs: [
        syncId,
      ],
    );
  }

  Future<Map<String, Object?>?>
      getEntityBySyncId({
    required String entityType,
    required String syncId,
  }) async {
    final table =
        _tableForEntity(entityType);

    if (table == null) {
      return null;
    }

    final db = await database;

    final result =
        await db.query(
      table,
      where: 'sync_id = ?',
      whereArgs: [
        syncId,
      ],
      limit: 1,
    );

    if (result.isEmpty) {
      return null;
    }

    return result.first;
  }

  Future<String?> getSyncIdForLocalId({
    required String entityType,
    required int localId,
  }) async {
    final table =
        _tableForEntity(entityType);

    if (table == null) {
      return null;
    }

    final db = await database;

    final result =
        await db.query(
      table,
      columns: [
        'sync_id',
      ],
      where: 'id = ?',
      whereArgs: [
        localId,
      ],
      limit: 1,
    );

    if (result.isEmpty) {
      return null;
    }

    return result.first['sync_id']
        ?.toString();
  }

  // =====================================================
  // STUDENTS TABLE
  // =====================================================

  Future<void> _createStudentsTable(
    Database db,
  ) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS students (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        sync_id TEXT NOT NULL UNIQUE,

        school_id INTEGER NOT NULL,

        admission_no TEXT NOT NULL UNIQUE,
        roll_no TEXT,
        registration_no TEXT,

        student_first_name TEXT NOT NULL DEFAULT '',
        student_last_name TEXT NOT NULL DEFAULT '',

        father_first_name TEXT NOT NULL DEFAULT '',
        father_last_name TEXT NOT NULL DEFAULT '',

        student_name TEXT NOT NULL,
        father_name TEXT NOT NULL,

        date_of_birth TEXT,
        gender TEXT,
        blood_group TEXT,
        religion TEXT,
        nationality TEXT,

        class_name TEXT NOT NULL,
        section TEXT,

        phone TEXT,
        whatsapp_number TEXT,
        emergency_phone TEXT,

        parent_phone TEXT,
        emergency_contact TEXT,

        address TEXT,
        previous_school TEXT,
        admission_date TEXT,
        photo_path TEXT,

        status TEXT NOT NULL DEFAULT 'active',

        sync_status TEXT NOT NULL DEFAULT 'pending',
        last_synced_at TEXT,
        deleted_at TEXT,

        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  // =====================================================
  // CLASSES TABLES
  // =====================================================

  Future<void> _createClassesTables(
    Database db,
  ) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS school_classes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        sync_id TEXT NOT NULL UNIQUE,

        school_id INTEGER NOT NULL,

        class_name TEXT NOT NULL,

        sort_order INTEGER NOT NULL DEFAULT 0,

        sync_status TEXT NOT NULL DEFAULT 'pending',
        last_synced_at TEXT,
        deleted_at TEXT,

        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,

        UNIQUE(
          school_id,
          class_name
        )
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS class_sections (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        sync_id TEXT NOT NULL UNIQUE,

        class_id INTEGER NOT NULL,

        section_name TEXT NOT NULL,

        sync_status TEXT NOT NULL DEFAULT 'pending',
        last_synced_at TEXT,
        deleted_at TEXT,

        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,

        UNIQUE(
          class_id,
          section_name
        )
      )
    ''');
  }

  // =====================================================
  // TEACHERS TABLES
  // =====================================================

  Future<void> _createTeachersTables(
    Database db,
  ) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS teachers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        sync_id TEXT NOT NULL UNIQUE,

        school_id INTEGER NOT NULL,

        employee_no TEXT NOT NULL,

        first_name TEXT NOT NULL,
        last_name TEXT,

        father_first_name TEXT,
        father_last_name TEXT,

        gender TEXT,
        date_of_birth TEXT,

        cnic_id TEXT,

        phone TEXT,
        whatsapp_number TEXT,
        emergency_phone TEXT,
        email TEXT,

        address TEXT,

        qualification TEXT,
        main_subject TEXT,

        joining_date TEXT,

        monthly_salary REAL NOT NULL DEFAULT 0,

        status TEXT NOT NULL DEFAULT 'active',

        photo_path TEXT,

        sync_status TEXT NOT NULL DEFAULT 'pending',
        last_synced_at TEXT,
        deleted_at TEXT,

        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,

        UNIQUE(
          school_id,
          employee_no
        )
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS class_teacher_assignments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        sync_id TEXT NOT NULL UNIQUE,

        teacher_id INTEGER NOT NULL UNIQUE,

        class_id INTEGER NOT NULL,

        section_id INTEGER NOT NULL DEFAULT 0,

        is_class_teacher INTEGER NOT NULL DEFAULT 1,

        sync_status TEXT NOT NULL DEFAULT 'pending',
        last_synced_at TEXT,
        deleted_at TEXT,

        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,

        UNIQUE(
          class_id,
          section_id
        )
      )
    ''');
  }

  // =====================================================
  // SUBJECT TABLES
  // =====================================================

  Future<void> _createSubjectsTables(
    Database db,
  ) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS subjects (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        sync_id TEXT NOT NULL UNIQUE,

        school_id INTEGER NOT NULL,

        subject_name TEXT NOT NULL COLLATE NOCASE,

        subject_code TEXT,

        is_active INTEGER NOT NULL DEFAULT 1,

        sync_status TEXT NOT NULL DEFAULT 'pending',
        last_synced_at TEXT,
        deleted_at TEXT,

        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,

        UNIQUE(
          school_id,
          subject_name
        )
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS class_subject_assignments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        sync_id TEXT NOT NULL UNIQUE,

        class_id INTEGER NOT NULL,

        subject_id INTEGER NOT NULL,

        sync_status TEXT NOT NULL DEFAULT 'pending',
        last_synced_at TEXT,
        deleted_at TEXT,

        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,

        UNIQUE(
          class_id,
          subject_id
        )
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS teaching_assignments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        sync_id TEXT NOT NULL UNIQUE,

        teacher_id INTEGER NOT NULL,

        subject_id INTEGER NOT NULL,

        class_id INTEGER NOT NULL,

        section_id INTEGER NOT NULL DEFAULT 0,

        sync_status TEXT NOT NULL DEFAULT 'pending',
        last_synced_at TEXT,
        deleted_at TEXT,

        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,

        UNIQUE(
          subject_id,
          class_id,
          section_id
        )
      )
    ''');
  }

  // =====================================================
  // ATTENDANCE TABLE - VERSION 9
  // =====================================================

  Future<void> _createAttendanceTable(
    Database db,
  ) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS student_attendance (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        sync_id TEXT NOT NULL UNIQUE,

        school_id INTEGER NOT NULL,

        student_id INTEGER NOT NULL,

        class_id INTEGER NOT NULL,

        section_id INTEGER NOT NULL DEFAULT 0,

        attendance_date TEXT NOT NULL,

        status TEXT NOT NULL DEFAULT 'present'
          CHECK (
            status IN (
              'present',
              'absent',
              'late',
              'leave'
            )
          ),

        remarks TEXT,

        marked_at TEXT NOT NULL,

        sync_status TEXT NOT NULL DEFAULT 'pending',
        last_synced_at TEXT,
        deleted_at TEXT,

        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,

        UNIQUE(
          student_id,
          attendance_date
        )
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS
      idx_student_attendance_date
      ON student_attendance(
        attendance_date
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS
      idx_student_attendance_class_date
      ON student_attendance(
        class_id,
        attendance_date
      )
    ''');

    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS
      idx_student_attendance_sync_id
      ON student_attendance(
        sync_id
      )
    ''');
  }

  // =====================================================
  // PASSWORD
  // =====================================================

  String hashPassword(
    String password,
  ) {
    final bytes =
        utf8.encode(password);

    return sha256
        .convert(bytes)
        .toString();
  }

  String _joinNames(
    String firstName,
    String lastName,
  ) {
    return [
      firstName.trim(),
      lastName.trim(),
    ].where(
      (value) =>
          value.isNotEmpty,
    ).join(' ');
  }

  // =====================================================
  // SCHOOL
  // =====================================================

  Future<bool> isSchoolConfigured() async {
    final db = await database;

    final result =
        await db.query(
      'app_settings',
      where: 'setting_key = ?',
      whereArgs: [
        'school_configured',
      ],
      limit: 1,
    );

    if (result.isEmpty) {
      return false;
    }

    return result.first[
            'setting_value'] ==
        '1';
  }

  Future<int?> getSchoolId() async {
    final db = await database;

    final result =
        await db.query(
      'schools',
      columns: [
        'id',
      ],
      where: 'deleted_at IS NULL',
      limit: 1,
    );

    if (result.isEmpty) {
      return null;
    }

    return result.first['id']
        as int;
  }

  Future<String?> getSchoolSyncId() async {
    final db = await database;

    final result =
        await db.query(
      'schools',
      columns: [
        'sync_id',
      ],
      where: 'deleted_at IS NULL',
      limit: 1,
    );

    if (result.isEmpty) {
      return null;
    }

    return result.first['sync_id']
        ?.toString();
  }

  Future<Map<String, Object?>?>
      getSchoolForSync() async {
    final db = await database;

    final result =
        await db.query(
      'schools',
      where: 'deleted_at IS NULL',
      limit: 1,
    );

    if (result.isEmpty) {
      return null;
    }

    return result.first;
  }

  Future<void> cacheSchoolProfile(String schoolId, SchoolProfile profile) async {
    final db = await database;
    final count = await db.update(
      'schools',
      {...profile.contactFields, 'logo_base64': profile.logo},
      where: 'sync_id = ? AND deleted_at IS NULL',
      whereArgs: [schoolId],
    );
    if (count != 1) throw StateError('The verified school workspace could not be opened.');
  }

  Future<void> createInitialSchool({
    String? existingSchoolSyncId,
    required String schoolName,
    required String academicYear,
    required String address,
    required String phone,
    required String email,
    required String adminName,
    required String username,
    required String password,
  }) async {
    final db = await database;

    await db.transaction(
      (txn) async {
        final now =
            DateTime.now()
                .toIso8601String();

        final existing = await txn.query('schools', where: 'deleted_at IS NULL', limit: 1);
        if (existing.isNotEmpty) throw StateError('A school is already configured on this device.');
        final schoolSyncId = existingSchoolSyncId ?? _uuid.v4();

        final schoolId =
            await txn.insert(
          'schools',
          {
            'sync_id':
                schoolSyncId,
            'school_name':
                schoolName.trim(),
            'address':
                address.trim(),
            'phone':
                phone.trim(),
            'email':
                email.trim(),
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
          entityType: 'school',
          entitySyncId:
              schoolSyncId,
          operation: 'upsert',
          priority: 10,
        );

        await txn.insert(
          'academic_years',
          {
            'school_id':
                schoolId,
            'academic_year':
                academicYear.trim(),
            'is_active':
                1,
            'created_at':
                now,
          },
        );

        await txn.insert(
          'users',
          {
            'school_id':
                schoolId,
            'full_name':
                adminName.trim(),
            'username':
                username.trim(),
            'password_hash':
                hashPassword(
              password,
            ),
            'role': 'admin',
            'is_active': 1,
            'failed_attempts': 0,
            'lock_until': null,
            'created_at': now,
          },
        );

        await txn.insert(
          'app_settings',
          {
            'setting_key':
                'school_configured',
            'setting_value': '1',
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      },
    );
  }

  // =====================================================
  // LOGIN
  // =====================================================

  Future<AuthResult>
      authenticateUser({
    required String username,
    required String password,
  }) async {
    final db = await database;

    final users =
        await db.query(
      'users',
      where: '''
        LOWER(username) =
        LOWER(?)
        AND is_active = 1
      ''',
      whereArgs: [
        username.trim(),
      ],
      limit: 1,
    );

    if (users.isEmpty) {
      return const AuthResult(
        status:
            AuthStatus.userNotFound,
      );
    }

    final user =
        users.first;

    final userId =
        user['id'] as int;

    final lockUntilText =
        user['lock_until']
            as String?;

    if (lockUntilText != null &&
        lockUntilText.isNotEmpty) {
      final lockUntil =
          DateTime.tryParse(
        lockUntilText,
      );

      if (lockUntil != null) {
        final now =
            DateTime.now();

        if (now.isBefore(
          lockUntil,
        )) {
          return AuthResult(
            status:
                AuthStatus.locked,
            lockUntil:
                lockUntil,
          );
        }

        await db.update(
          'users',
          {
            'failed_attempts':
                0,
            'lock_until':
                null,
          },
          where: 'id = ?',
          whereArgs: [
            userId,
          ],
        );
      }
    }

    final enteredHash =
        hashPassword(password);

    final savedHash =
        user['password_hash']
            as String;

    if (enteredHash ==
        savedHash) {
      await db.update(
        'users',
        {
          'failed_attempts': 0,
          'lock_until': null,
        },
        where: 'id = ?',
        whereArgs: [
          userId,
        ],
      );

      final refreshed =
          await db.query(
        'users',
        where: 'id = ?',
        whereArgs: [
          userId,
        ],
        limit: 1,
      );

      return AuthResult(
        status:
            AuthStatus.success,
        user:
            refreshed.first,
      );
    }

    final previous =
        (user['failed_attempts']
                as int?) ??
            0;

    final attempts =
        previous + 1;

    if (attempts >= 3) {
      final lockUntil =
          DateTime.now().add(
        const Duration(
          hours: 1,
        ),
      );

      await db.update(
        'users',
        {
          'failed_attempts':
              3,
          'lock_until':
              lockUntil
                  .toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [
          userId,
        ],
      );

      return AuthResult(
        status:
            AuthStatus.locked,
        attemptsRemaining: 0,
        lockUntil:
            lockUntil,
      );
    }

    await db.update(
      'users',
      {
        'failed_attempts':
            attempts,
      },
      where: 'id = ?',
      whereArgs: [
        userId,
      ],
    );

    return AuthResult(
      status:
          AuthStatus.invalidPassword,
      attemptsRemaining:
          3 - attempts,
    );
  }

  // =====================================================
  // STUDENTS
  // =====================================================

  Future<int> addStudent({
    required String admissionNo,
    required String studentFirstName,
    required String fatherFirstName,
    required String className,
    String studentLastName = '',
    String fatherLastName = '',
    String rollNo = '',
    String registrationNo = '',
    String dateOfBirth = '',
    String gender = '',
    String bloodGroup = '',
    String religion = '',
    String nationality = '',
    String section = '',
    String phone = '',
    String whatsappNumber = '',
    String emergencyPhone = '',
    String address = '',
    String previousSchool = '',
    String admissionDate = '',
    String photoPath = '',
    String status = 'active',
  }) async {
    final db = await database;

    final schoolId =
        await getSchoolId();

    if (schoolId == null) {
      throw Exception(
        'School has not been configured.',
      );
    }

    final now =
        DateTime.now()
            .toIso8601String();

    final syncId =
        _uuid.v4();

    final studentName =
        _joinNames(
      studentFirstName,
      studentLastName,
    );

    final fatherName =
        _joinNames(
      fatherFirstName,
      fatherLastName,
    );

    return db.transaction<int>(
      (txn) async {
        final id =
            await txn.insert(
          'students',
          {
            'sync_id': syncId,
            'school_id': schoolId,

            'admission_no':
                admissionNo.trim(),
            'roll_no':
                rollNo.trim(),
            'registration_no':
                registrationNo.trim(),

            'student_first_name':
                studentFirstName
                    .trim(),
            'student_last_name':
                studentLastName
                    .trim(),

            'father_first_name':
                fatherFirstName
                    .trim(),
            'father_last_name':
                fatherLastName
                    .trim(),

            'student_name':
                studentName,
            'father_name':
                fatherName,

            'date_of_birth':
                dateOfBirth.trim(),
            'gender':
                gender.trim(),
            'blood_group':
                bloodGroup.trim(),
            'religion':
                religion.trim(),
            'nationality':
                nationality.trim(),

            'class_name':
                className.trim(),
            'section':
                section.trim(),

            'phone':
                phone.trim(),
            'whatsapp_number':
                whatsappNumber
                    .trim(),
            'emergency_phone':
                emergencyPhone
                    .trim(),

            'parent_phone':
                whatsappNumber
                    .trim(),
            'emergency_contact':
                emergencyPhone
                    .trim(),

            'address':
                address.trim(),
            'previous_school':
                previousSchool
                    .trim(),
            'admission_date':
                admissionDate
                    .trim(),
            'photo_path':
                photoPath.trim(),

            'status': status,

            'sync_status':
                'pending',
            'last_synced_at':
                null,
            'deleted_at':
                null,

            'created_at': now,
            'updated_at': now,
          },
        );

        await _queueSync(
          txn,
          entityType: 'student',
          entitySyncId: syncId,
          operation: 'upsert',
          priority: 40,
        );

        return id;
      },
    );
  }

  Future<List<Map<String, Object?>>>
      getStudents({
    String search = '',
  }) async {
    final db = await database;

    final schoolId =
        await getSchoolId();

    if (schoolId == null) {
      return [];
    }

    if (search.trim().isEmpty) {
      return db.query(
        'students',
        where: '''
          school_id = ?
          AND deleted_at IS NULL
        ''',
        whereArgs: [
          schoolId,
        ],
        orderBy: '''
          student_first_name
          COLLATE NOCASE ASC,
          student_last_name
          COLLATE NOCASE ASC
        ''',
      );
    }

    final text =
        '%${search.trim()}%';

    return db.query(
      'students',
      where: '''
        school_id = ?
        AND deleted_at IS NULL
        AND (
          student_first_name LIKE ?
          OR student_last_name LIKE ?
          OR student_name LIKE ?
          OR father_first_name LIKE ?
          OR father_last_name LIKE ?
          OR father_name LIKE ?
          OR admission_no LIKE ?
          OR roll_no LIKE ?
          OR class_name LIKE ?
          OR section LIKE ?
          OR whatsapp_number LIKE ?
          OR emergency_phone LIKE ?
        )
      ''',
      whereArgs: [
        schoolId,
        text,
        text,
        text,
        text,
        text,
        text,
        text,
        text,
        text,
        text,
        text,
        text,
      ],
      orderBy: '''
        student_first_name
        COLLATE NOCASE ASC,
        student_last_name
        COLLATE NOCASE ASC
      ''',
    );
  }

  Future<int> getStudentCount() async {
    final db = await database;

    final schoolId =
        await getSchoolId();

    if (schoolId == null) {
      return 0;
    }

    final result =
        await db.rawQuery(
      '''
      SELECT COUNT(*) AS total
      FROM students
      WHERE school_id = ?
      AND status = 'active'
      AND deleted_at IS NULL
      ''',
      [
        schoolId,
      ],
    );

    return (result.first['total']
            as int?) ??
        0;
  }

  Future<int> updateStudent(
    int studentId,
    Map<String, Object?> values,
  ) async {
    final db = await database;

    return db.transaction<int>(
      (txn) async {
        final rows =
            await txn.query(
          'students',
          columns: [
            'sync_id',
          ],
          where: 'id = ?',
          whereArgs: [
            studentId,
          ],
          limit: 1,
        );

        if (rows.isEmpty) {
          throw Exception(
            'Student not found.',
          );
        }

        final syncId =
            rows.first['sync_id']
                .toString();

        final updatedValues =
            Map<String, Object?>.from(
          values,
        );

        updatedValues[
                'updated_at'] =
            DateTime.now()
                .toIso8601String();

        updatedValues[
                'sync_status'] =
            'pending';

        final count =
            await txn.update(
          'students',
          updatedValues,
          where: '''
            id = ?
            AND deleted_at IS NULL
          ''',
          whereArgs: [
            studentId,
          ],
        );

        await _queueSync(
          txn,
          entityType: 'student',
          entitySyncId: syncId,
          operation: 'upsert',
          priority: 40,
        );

        return count;
      },
    );
  }

  Future<int> deleteStudent(
    int studentId,
  ) async {
    final db = await database;

    return db.transaction<int>(
      (txn) async {
        final rows =
            await txn.query(
          'students',
          columns: [
            'sync_id',
          ],
          where: 'id = ?',
          whereArgs: [
            studentId,
          ],
          limit: 1,
        );

        if (rows.isEmpty) {
          return 0;
        }

        final syncId =
            rows.first['sync_id']
                .toString();

        final now =
            DateTime.now()
                .toIso8601String();

        final count =
            await txn.update(
          'students',
          {
            'deleted_at': now,
            'updated_at': now,
            'sync_status':
                'pending',
          },
          where: 'id = ?',
          whereArgs: [
            studentId,
          ],
        );

        await _queueSync(
          txn,
          entityType: 'student',
          entitySyncId: syncId,
          operation: 'delete',
          priority: 40,
        );

        return count;
      },
    );
  }

  // =====================================================
  // CLASSES
  // =====================================================

  Future<int> addClass({
    required String className,
    required List<String> sections,
  }) async {
    final db = await database;

    final schoolId =
        await getSchoolId();

    if (schoolId == null) {
      throw Exception(
        'School has not been configured.',
      );
    }

    final cleanClassName =
        className.trim();

    if (cleanClassName.isEmpty) {
      throw Exception(
        'Class name is required.',
      );
    }

    final now =
        DateTime.now()
            .toIso8601String();

    final classSyncId =
        _uuid.v4();

    return db.transaction<int>(
      (txn) async {
        final classId =
            await txn.insert(
          'school_classes',
          {
            'sync_id':
                classSyncId,
            'school_id':
                schoolId,
            'class_name':
                cleanClassName,
            'sort_order': 0,

            'sync_status':
                'pending',
            'last_synced_at':
                null,
            'deleted_at':
                null,

            'created_at': now,
            'updated_at': now,
          },
        );

        await _queueSync(
          txn,
          entityType:
              'school_class',
          entitySyncId:
              classSyncId,
          operation: 'upsert',
          priority: 20,
        );

        final uniqueSections =
            <String>{};

        for (final section
            in sections) {
          final cleanSection =
              section.trim();

          if (cleanSection.isEmpty) {
            continue;
          }

          final key =
              cleanSection
                  .toLowerCase();

          if (!uniqueSections.add(
            key,
          )) {
            continue;
          }

          final sectionSyncId =
              _uuid.v4();

          await txn.insert(
            'class_sections',
            {
              'sync_id':
                  sectionSyncId,
              'class_id':
                  classId,
              'section_name':
                  cleanSection,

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
            entityType:
                'class_section',
            entitySyncId:
                sectionSyncId,
            operation:
                'upsert',
            priority: 30,
          );
        }

        return classId;
      },
    );
  }

  Future<List<Map<String, Object?>>>
      getClasses({
    String search = '',
  }) async {
    final db = await database;

    final schoolId =
        await getSchoolId();

    if (schoolId == null) {
      return [];
    }

    if (search.trim().isEmpty) {
      return db.query(
        'school_classes',
        where: '''
          school_id = ?
          AND deleted_at IS NULL
        ''',
        whereArgs: [
          schoolId,
        ],
        orderBy: '''
          sort_order ASC,
          class_name COLLATE NOCASE ASC
        ''',
      );
    }

    return db.query(
      'school_classes',
      where: '''
        school_id = ?
        AND deleted_at IS NULL
        AND class_name LIKE ?
      ''',
      whereArgs: [
        schoolId,
        '%${search.trim()}%',
      ],
      orderBy: '''
        sort_order ASC,
        class_name COLLATE NOCASE ASC
      ''',
    );
  }

  Future<List<Map<String, Object?>>>
      getSectionsForClass(
    int classId,
  ) async {
    final db = await database;

    return db.query(
      'class_sections',
      where: '''
        class_id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        classId,
      ],
      orderBy: '''
        section_name
        COLLATE NOCASE ASC
      ''',
    );
  }

  Future<int> getClassCount() async {
    final db = await database;

    final schoolId =
        await getSchoolId();

    if (schoolId == null) {
      return 0;
    }

    final result =
        await db.rawQuery(
      '''
      SELECT COUNT(*) AS total
      FROM school_classes
      WHERE school_id = ?
      AND deleted_at IS NULL
      ''',
      [
        schoolId,
      ],
    );

    return (result.first['total']
            as int?) ??
        0;
  }

  Future<void> updateClass({
    required int classId,
    required String oldClassName,
    required String className,
    required List<String> sections,
  }) async {
    final db = await database;

    final cleanClassName =
        className.trim();

    if (cleanClassName.isEmpty) {
      throw Exception(
        'Class name is required.',
      );
    }

    final schoolId =
        await getSchoolId();

    if (schoolId == null) {
      throw Exception(
        'School has not been configured.',
      );
    }

    await db.transaction(
      (txn) async {
        final now =
            DateTime.now()
                .toIso8601String();

        final classRows =
            await txn.query(
          'school_classes',
          columns: [
            'sync_id',
          ],
          where: 'id = ?',
          whereArgs: [
            classId,
          ],
          limit: 1,
        );

        if (classRows.isEmpty) {
          throw Exception(
            'Class not found.',
          );
        }

        final classSyncId =
            classRows.first[
                    'sync_id']
                .toString();

        await txn.update(
          'school_classes',
          {
            'class_name':
                cleanClassName,
            'updated_at':
                now,
            'sync_status':
                'pending',
          },
          where: 'id = ?',
          whereArgs: [
            classId,
          ],
        );

        await _queueSync(
          txn,
          entityType:
              'school_class',
          entitySyncId:
              classSyncId,
          operation: 'upsert',
          priority: 20,
        );

        if (oldClassName.trim() !=
            cleanClassName) {
          final affectedStudents =
              await txn.query(
            'students',
            columns: [
              'id',
              'sync_id',
            ],
            where: '''
              school_id = ?
              AND class_name = ?
              AND deleted_at IS NULL
            ''',
            whereArgs: [
              schoolId,
              oldClassName.trim(),
            ],
          );

          await txn.update(
            'students',
            {
              'class_name':
                  cleanClassName,
              'updated_at':
                  now,
              'sync_status':
                  'pending',
            },
            where: '''
              school_id = ?
              AND class_name = ?
              AND deleted_at IS NULL
            ''',
            whereArgs: [
              schoolId,
              oldClassName.trim(),
            ],
          );

          for (final student
              in affectedStudents) {
            await _queueSync(
              txn,
              entityType:
                  'student',
              entitySyncId:
                  student['sync_id']
                      .toString(),
              operation:
                  'upsert',
              priority: 40,
            );
          }
        }

        final existingSections =
            await txn.query(
          'class_sections',
          where: 'class_id = ?',
          whereArgs: [
            classId,
          ],
        );

        final requested =
            <String, String>{};

        for (final section
            in sections) {
          final clean =
              section.trim();

          if (clean.isEmpty) {
            continue;
          }

          requested[
              clean.toLowerCase()] =
              clean;
        }

        final existingByName =
            <String,
                Map<String, Object?>>{};

        for (final existing
            in existingSections) {
          final name =
              existing[
                      'section_name']
                  .toString();

          existingByName[
              name.toLowerCase()] =
              existing;
        }

        for (final entry
            in requested.entries) {
          final existing =
              existingByName[
                  entry.key];

          if (existing == null) {
            final syncId =
                _uuid.v4();

            await txn.insert(
              'class_sections',
              {
                'sync_id':
                    syncId,
                'class_id':
                    classId,
                'section_name':
                    entry.value,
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
              entityType:
                  'class_section',
              entitySyncId:
                  syncId,
              operation:
                  'upsert',
              priority: 30,
            );
          } else {
            final deletedAt =
                existing[
                        'deleted_at']
                    ?.toString();

            if (deletedAt != null &&
                deletedAt.isNotEmpty) {
              await txn.update(
                'class_sections',
                {
                  'section_name':
                      entry.value,
                  'deleted_at':
                      null,
                  'updated_at':
                      now,
                  'sync_status':
                      'pending',
                },
                where: 'id = ?',
                whereArgs: [
                  existing['id'],
                ],
              );

              await _queueSync(
                txn,
                entityType:
                    'class_section',
                entitySyncId:
                    existing[
                            'sync_id']
                        .toString(),
                operation:
                    'upsert',
                priority: 30,
              );
            }
          }
        }

        for (final existing
            in existingSections) {
          final sectionName =
              existing[
                      'section_name']
                  .toString();

          final key =
              sectionName
                  .toLowerCase();

          final deletedAt =
              existing[
                      'deleted_at']
                  ?.toString();

          if (deletedAt != null &&
              deletedAt.isNotEmpty) {
            continue;
          }

          if (requested.containsKey(
            key,
          )) {
            continue;
          }

          final sectionId =
              existing['id'] as int;

          final studentUse =
              await txn.rawQuery(
            '''
            SELECT COUNT(*) AS total
            FROM students
            WHERE school_id = ?
            AND class_name = ?
            AND section = ?
            AND deleted_at IS NULL
            ''',
            [
              schoolId,
              cleanClassName,
              sectionName,
            ],
          );

          final classTeacherUse =
              await txn.rawQuery(
            '''
            SELECT COUNT(*) AS total
            FROM class_teacher_assignments
            WHERE section_id = ?
            AND deleted_at IS NULL
            ''',
            [
              sectionId,
            ],
          );

          final teachingUse =
              await txn.rawQuery(
            '''
            SELECT COUNT(*) AS total
            FROM teaching_assignments
            WHERE section_id = ?
            AND deleted_at IS NULL
            ''',
            [
              sectionId,
            ],
          );

          final totalUse =
              ((studentUse.first[
                          'total']
                      as int?) ??
                  0) +
              ((classTeacherUse
                          .first['total']
                      as int?) ??
                  0) +
              ((teachingUse.first[
                          'total']
                      as int?) ??
                  0);

          if (totalUse > 0) {
            throw Exception(
              'Section $sectionName cannot be removed because it is currently in use.',
            );
          }

          await txn.update(
            'class_sections',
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
              sectionId,
            ],
          );

          await _queueSync(
            txn,
            entityType:
                'class_section',
            entitySyncId:
                existing['sync_id']
                    .toString(),
            operation: 'delete',
            priority: 30,
          );
        }
      },
    );
  }

  Future<void> deleteClass({
    required int classId,
    required String className,
  }) async {
    final db = await database;

    final schoolId =
        await getSchoolId();

    if (schoolId == null) {
      throw Exception(
        'School has not been configured.',
      );
    }

    final students =
        await db.rawQuery(
      '''
      SELECT COUNT(*) AS total
      FROM students
      WHERE school_id = ?
      AND class_name = ?
      AND deleted_at IS NULL
      ''',
      [
        schoolId,
        className.trim(),
      ],
    );

    final subjects =
        await db.rawQuery(
      '''
      SELECT COUNT(*) AS total
      FROM class_subject_assignments
      WHERE class_id = ?
      AND deleted_at IS NULL
      ''',
      [
        classId,
      ],
    );

    final classTeachers =
        await db.rawQuery(
      '''
      SELECT COUNT(*) AS total
      FROM class_teacher_assignments
      WHERE class_id = ?
      AND deleted_at IS NULL
      ''',
      [
        classId,
      ],
    );

    final teaching =
        await db.rawQuery(
      '''
      SELECT COUNT(*) AS total
      FROM teaching_assignments
      WHERE class_id = ?
      AND deleted_at IS NULL
      ''',
      [
        classId,
      ],
    );

    final usage =
        ((students.first['total']
                    as int?) ??
                0) +
            ((subjects.first['total']
                    as int?) ??
                0) +
            ((classTeachers.first[
                        'total']
                    as int?) ??
                0) +
            ((teaching.first['total']
                    as int?) ??
                0);

    if (usage > 0) {
      throw Exception(
        'This class cannot be deleted because students, subjects or teachers are assigned to it.',
      );
    }

    await db.transaction(
      (txn) async {
        final now =
            DateTime.now()
                .toIso8601String();

        final classRows =
            await txn.query(
          'school_classes',
          columns: [
            'sync_id',
          ],
          where: 'id = ?',
          whereArgs: [
            classId,
          ],
          limit: 1,
        );

        if (classRows.isEmpty) {
          return;
        }

        final sections =
            await txn.query(
          'class_sections',
          columns: [
            'id',
            'sync_id',
          ],
          where: '''
            class_id = ?
            AND deleted_at IS NULL
          ''',
          whereArgs: [
            classId,
          ],
        );

        for (final section
            in sections) {
          await txn.update(
            'class_sections',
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
              section['id'],
            ],
          );

          await _queueSync(
            txn,
            entityType:
                'class_section',
            entitySyncId:
                section['sync_id']
                    .toString(),
            operation: 'delete',
            priority: 30,
          );
        }

        await txn.update(
          'school_classes',
          {
            'deleted_at': now,
            'updated_at': now,
            'sync_status':
                'pending',
          },
          where: 'id = ?',
          whereArgs: [
            classId,
          ],
        );

        await _queueSync(
          txn,
          entityType:
              'school_class',
          entitySyncId:
              classRows.first[
                      'sync_id']
                  .toString(),
          operation: 'delete',
          priority: 20,
        );
      },
    );
  }

  // =====================================================
  // TEACHERS
  // =====================================================

  Future<int> addTeacher({
    required String employeeNo,
    required String firstName,
    String lastName = '',
    String fatherFirstName = '',
    String fatherLastName = '',
    String gender = '',
    String dateOfBirth = '',
    String cnicId = '',
    String phone = '',
    String whatsappNumber = '',
    String emergencyPhone = '',
    String email = '',
    String address = '',
    String qualification = '',
    String mainSubject = '',
    String joiningDate = '',
    double monthlySalary = 0,
    String status = 'active',
    String photoPath = '',
    int? classTeacherClassId,
    int? classTeacherSectionId,
    bool isClassTeacher = false,
  }) async {
    final db = await database;

    final schoolId =
        await getSchoolId();

    if (schoolId == null) {
      throw Exception(
        'School has not been configured.',
      );
    }

    final now =
        DateTime.now()
            .toIso8601String();

    final teacherSyncId =
        _uuid.v4();

    return db.transaction<int>(
      (txn) async {
        final teacherId =
            await txn.insert(
          'teachers',
          {
            'sync_id':
                teacherSyncId,
            'school_id':
                schoolId,
            'employee_no':
                employeeNo.trim(),
            'first_name':
                firstName.trim(),
            'last_name':
                lastName.trim(),
            'father_first_name':
                fatherFirstName
                    .trim(),
            'father_last_name':
                fatherLastName
                    .trim(),
            'gender':
                gender.trim(),
            'date_of_birth':
                dateOfBirth.trim(),
            'cnic_id':
                cnicId.trim(),
            'phone':
                phone.trim(),
            'whatsapp_number':
                whatsappNumber
                    .trim(),
            'emergency_phone':
                emergencyPhone
                    .trim(),
            'email':
                email.trim(),
            'address':
                address.trim(),
            'qualification':
                qualification
                    .trim(),
            'main_subject':
                mainSubject.trim(),
            'joining_date':
                joiningDate.trim(),
            'monthly_salary':
                monthlySalary,
            'status': status,
            'photo_path':
                photoPath.trim(),

            'sync_status':
                'pending',
            'last_synced_at':
                null,
            'deleted_at':
                null,

            'created_at': now,
            'updated_at': now,
          },
        );

        await _queueSync(
          txn,
          entityType: 'teacher',
          entitySyncId:
              teacherSyncId,
          operation: 'upsert',
          priority: 40,
        );

        if (isClassTeacher &&
            classTeacherClassId !=
                null) {
          final assignmentSyncId =
              _uuid.v4();

          await txn.insert(
            'class_teacher_assignments',
            {
              'sync_id':
                  assignmentSyncId,
              'teacher_id':
                  teacherId,
              'class_id':
                  classTeacherClassId,
              'section_id':
                  classTeacherSectionId ??
                      0,
              'is_class_teacher':
                  1,

              'sync_status':
                  'pending',
              'last_synced_at':
                  null,
              'deleted_at':
                  null,

              'created_at': now,
              'updated_at': now,
            },
          );

          await _queueSync(
            txn,
            entityType:
                'class_teacher_assignment',
            entitySyncId:
                assignmentSyncId,
            operation:
                'upsert',
            priority: 50,
          );
        }

        return teacherId;
      },
    );
  }

  Future<List<Map<String, Object?>>>
      getTeachers({
    String search = '',
  }) async {
    final db = await database;

    final schoolId =
        await getSchoolId();

    if (schoolId == null) {
      return [];
    }

    final clean =
        search.trim();

    final baseSelect = '''
      SELECT
        t.*,

        sc.class_name
          AS assigned_class_name,

        cs.section_name
          AS assigned_section_name,

        cta.class_id
          AS assigned_class_id,

        cta.section_id
          AS assigned_section_id,

        cta.is_class_teacher
          AS is_class_teacher

      FROM teachers t

      LEFT JOIN class_teacher_assignments cta
        ON cta.teacher_id = t.id
        AND cta.deleted_at IS NULL

      LEFT JOIN school_classes sc
        ON sc.id = cta.class_id
        AND sc.deleted_at IS NULL

      LEFT JOIN class_sections cs
        ON cs.id = cta.section_id
        AND cs.deleted_at IS NULL
    ''';

    if (clean.isEmpty) {
      return db.rawQuery(
        '''
        $baseSelect

        WHERE t.school_id = ?
        AND t.deleted_at IS NULL

        ORDER BY
          t.first_name COLLATE NOCASE ASC,
          t.last_name COLLATE NOCASE ASC
        ''',
        [
          schoolId,
        ],
      );
    }

    final text =
        '%$clean%';

    return db.rawQuery(
      '''
      $baseSelect

      WHERE t.school_id = ?
      AND t.deleted_at IS NULL

      AND (
        t.employee_no LIKE ?
        OR t.first_name LIKE ?
        OR t.last_name LIKE ?
        OR t.father_first_name LIKE ?
        OR t.father_last_name LIKE ?
        OR t.phone LIKE ?
        OR t.whatsapp_number LIKE ?
        OR t.cnic_id LIKE ?
        OR t.main_subject LIKE ?
        OR sc.class_name LIKE ?
      )

      ORDER BY
        t.first_name COLLATE NOCASE ASC,
        t.last_name COLLATE NOCASE ASC
      ''',
      [
        schoolId,
        text,
        text,
        text,
        text,
        text,
        text,
        text,
        text,
        text,
        text,
      ],
    );
  }

  Future<int> getTeacherCount() async {
    final db = await database;

    final schoolId =
        await getSchoolId();

    if (schoolId == null) {
      return 0;
    }

    final result =
        await db.rawQuery(
      '''
      SELECT COUNT(*) AS total
      FROM teachers
      WHERE school_id = ?
      AND status = 'active'
      AND deleted_at IS NULL
      ''',
      [
        schoolId,
      ],
    );

    return (result.first['total']
            as int?) ??
        0;
  }

  Future<void> updateTeacher({
    required int teacherId,
    required String employeeNo,
    required String firstName,
    String lastName = '',
    String fatherFirstName = '',
    String fatherLastName = '',
    String gender = '',
    String dateOfBirth = '',
    String cnicId = '',
    String phone = '',
    String whatsappNumber = '',
    String emergencyPhone = '',
    String email = '',
    String address = '',
    String qualification = '',
    String mainSubject = '',
    String joiningDate = '',
    double monthlySalary = 0,
    String status = 'active',
    String photoPath = '',
    int? classTeacherClassId,
    int? classTeacherSectionId,
    bool isClassTeacher = false,
  }) async {
    final db = await database;

    await db.transaction(
      (txn) async {
        final now =
            DateTime.now()
                .toIso8601String();

        final teacherRows =
            await txn.query(
          'teachers',
          columns: [
            'sync_id',
          ],
          where: 'id = ?',
          whereArgs: [
            teacherId,
          ],
          limit: 1,
        );

        if (teacherRows.isEmpty) {
          throw Exception(
            'Teacher not found.',
          );
        }

        final teacherSyncId =
            teacherRows.first[
                    'sync_id']
                .toString();

        await txn.update(
          'teachers',
          {
            'employee_no':
                employeeNo.trim(),
            'first_name':
                firstName.trim(),
            'last_name':
                lastName.trim(),
            'father_first_name':
                fatherFirstName
                    .trim(),
            'father_last_name':
                fatherLastName
                    .trim(),
            'gender':
                gender.trim(),
            'date_of_birth':
                dateOfBirth.trim(),
            'cnic_id':
                cnicId.trim(),
            'phone':
                phone.trim(),
            'whatsapp_number':
                whatsappNumber
                    .trim(),
            'emergency_phone':
                emergencyPhone
                    .trim(),
            'email':
                email.trim(),
            'address':
                address.trim(),
            'qualification':
                qualification
                    .trim(),
            'main_subject':
                mainSubject.trim(),
            'joining_date':
                joiningDate.trim(),
            'monthly_salary':
                monthlySalary,
            'status': status,
            'photo_path':
                photoPath.trim(),
            'updated_at': now,
            'sync_status':
                'pending',
          },
          where: 'id = ?',
          whereArgs: [
            teacherId,
          ],
        );

        await _queueSync(
          txn,
          entityType: 'teacher',
          entitySyncId:
              teacherSyncId,
          operation: 'upsert',
          priority: 40,
        );

        final currentAssignments =
            await txn.query(
          'class_teacher_assignments',
          where: 'teacher_id = ?',
          whereArgs: [
            teacherId,
          ],
        );

        Map<String, Object?>?
            currentAssignment;

        if (currentAssignments
            .isNotEmpty) {
          currentAssignment =
              currentAssignments.first;
        }

        if (isClassTeacher &&
            classTeacherClassId !=
                null) {
          if (currentAssignment ==
              null) {
            final syncId =
                _uuid.v4();

            await txn.insert(
              'class_teacher_assignments',
              {
                'sync_id':
                    syncId,
                'teacher_id':
                    teacherId,
                'class_id':
                    classTeacherClassId,
                'section_id':
                    classTeacherSectionId ??
                        0,
                'is_class_teacher':
                    1,
                'sync_status':
                    'pending',
                'last_synced_at':
                    null,
                'deleted_at':
                    null,
                'created_at': now,
                'updated_at': now,
              },
            );

            await _queueSync(
              txn,
              entityType:
                  'class_teacher_assignment',
              entitySyncId:
                  syncId,
              operation:
                  'upsert',
              priority: 50,
            );
          } else {
            await txn.update(
              'class_teacher_assignments',
              {
                'class_id':
                    classTeacherClassId,
                'section_id':
                    classTeacherSectionId ??
                        0,
                'is_class_teacher':
                    1,
                'sync_status':
                    'pending',
                'deleted_at':
                    null,
                'updated_at': now,
              },
              where: 'id = ?',
              whereArgs: [
                currentAssignment[
                    'id'],
              ],
            );

            await _queueSync(
              txn,
              entityType:
                  'class_teacher_assignment',
              entitySyncId:
                  currentAssignment[
                          'sync_id']
                      .toString(),
              operation:
                  'upsert',
              priority: 50,
            );
          }
        } else if (currentAssignment !=
            null) {
          final assignmentSyncId =
              currentAssignment[
                      'sync_id']
                  .toString();

          await _queueSync(
            txn,
            entityType:
                'class_teacher_assignment',
            entitySyncId:
                assignmentSyncId,
            operation: 'delete',
            priority: 50,
          );

          await txn.delete(
            'class_teacher_assignments',
            where: 'id = ?',
            whereArgs: [
              currentAssignment[
                  'id'],
            ],
          );
        }
      },
    );
  }

  Future<void> deleteTeacher(
    int teacherId,
  ) async {
    final db = await database;

    final assignments =
        await db.rawQuery(
      '''
      SELECT COUNT(*) AS total
      FROM teaching_assignments
      WHERE teacher_id = ?
      AND deleted_at IS NULL
      ''',
      [
        teacherId,
      ],
    );

    final assignmentCount =
        (assignments.first['total']
                as int?) ??
            0;

    if (assignmentCount > 0) {
      throw Exception(
        'This teacher cannot be deleted because teaching assignments exist.',
      );
    }

    await db.transaction(
      (txn) async {
        final now =
            DateTime.now()
                .toIso8601String();

        final teacherRows =
            await txn.query(
          'teachers',
          columns: [
            'sync_id',
          ],
          where: 'id = ?',
          whereArgs: [
            teacherId,
          ],
          limit: 1,
        );

        if (teacherRows.isEmpty) {
          return;
        }

        final classTeacher =
            await txn.query(
          'class_teacher_assignments',
          where: 'teacher_id = ?',
          whereArgs: [
            teacherId,
          ],
          limit: 1,
        );

        if (classTeacher.isNotEmpty) {
          await _queueSync(
            txn,
            entityType:
                'class_teacher_assignment',
            entitySyncId:
                classTeacher.first[
                        'sync_id']
                    .toString(),
            operation: 'delete',
            priority: 50,
          );

          await txn.delete(
            'class_teacher_assignments',
            where: 'teacher_id = ?',
            whereArgs: [
              teacherId,
            ],
          );
        }

        await txn.update(
          'teachers',
          {
            'deleted_at': now,
            'updated_at': now,
            'sync_status':
                'pending',
          },
          where: 'id = ?',
          whereArgs: [
            teacherId,
          ],
        );

        await _queueSync(
          txn,
          entityType: 'teacher',
          entitySyncId:
              teacherRows.first[
                      'sync_id']
                  .toString(),
          operation: 'delete',
          priority: 40,
        );
      },
    );
  }

  // =====================================================
  // SUBJECTS
  // =====================================================

  Future<int> addSubject({
    required String subjectName,
    String subjectCode = '',
  }) async {
    final db = await database;

    final schoolId =
        await getSchoolId();

    if (schoolId == null) {
      throw Exception(
        'School has not been configured.',
      );
    }

    final cleanName =
        subjectName.trim();

    if (cleanName.isEmpty) {
      throw Exception(
        'Subject name is required.',
      );
    }

    final now =
        DateTime.now()
            .toIso8601String();

    final syncId =
        _uuid.v4();

    return db.transaction<int>(
      (txn) async {
        final id =
            await txn.insert(
          'subjects',
          {
            'sync_id': syncId,
            'school_id': schoolId,
            'subject_name':
                cleanName,
            'subject_code':
                subjectCode.trim(),
            'is_active': 1,

            'sync_status':
                'pending',
            'last_synced_at':
                null,
            'deleted_at':
                null,

            'created_at': now,
            'updated_at': now,
          },
        );

        await _queueSync(
          txn,
          entityType: 'subject',
          entitySyncId: syncId,
          operation: 'upsert',
          priority: 40,
        );

        return id;
      },
    );
  }

  Future<List<Map<String, Object?>>>
      getSubjects({
    String search = '',
  }) async {
    final db = await database;

    final schoolId =
        await getSchoolId();

    if (schoolId == null) {
      return [];
    }

    if (search.trim().isEmpty) {
      return db.query(
        'subjects',
        where: '''
          school_id = ?
          AND deleted_at IS NULL
        ''',
        whereArgs: [
          schoolId,
        ],
        orderBy: '''
          subject_name
          COLLATE NOCASE ASC
        ''',
      );
    }

    final text =
        '%${search.trim()}%';

    return db.query(
      'subjects',
      where: '''
        school_id = ?
        AND deleted_at IS NULL
        AND (
          subject_name LIKE ?
          OR subject_code LIKE ?
        )
      ''',
      whereArgs: [
        schoolId,
        text,
        text,
      ],
      orderBy: '''
        subject_name
        COLLATE NOCASE ASC
      ''',
    );
  }

  Future<int> getSubjectCount() async {
    final db = await database;

    final schoolId =
        await getSchoolId();

    if (schoolId == null) {
      return 0;
    }

    final result =
        await db.rawQuery(
      '''
      SELECT COUNT(*) AS total
      FROM subjects
      WHERE school_id = ?
      AND is_active = 1
      AND deleted_at IS NULL
      ''',
      [
        schoolId,
      ],
    );

    return (result.first['total']
            as int?) ??
        0;
  }

  Future<void> updateSubject({
    required int subjectId,
    required String subjectName,
    String subjectCode = '',
    bool isActive = true,
  }) async {
    final db = await database;

    final cleanName =
        subjectName.trim();

    if (cleanName.isEmpty) {
      throw Exception(
        'Subject name is required.',
      );
    }

    await db.transaction(
      (txn) async {
        final rows =
            await txn.query(
          'subjects',
          columns: [
            'sync_id',
          ],
          where: 'id = ?',
          whereArgs: [
            subjectId,
          ],
          limit: 1,
        );

        if (rows.isEmpty) {
          throw Exception(
            'Subject not found.',
          );
        }

        final now =
            DateTime.now()
                .toIso8601String();

        await txn.update(
          'subjects',
          {
            'subject_name':
                cleanName,
            'subject_code':
                subjectCode.trim(),
            'is_active':
                isActive ? 1 : 0,
            'updated_at': now,
            'sync_status':
                'pending',
          },
          where: 'id = ?',
          whereArgs: [
            subjectId,
          ],
        );

        await _queueSync(
          txn,
          entityType: 'subject',
          entitySyncId:
              rows.first[
                      'sync_id']
                  .toString(),
          operation: 'upsert',
          priority: 40,
        );
      },
    );
  }

  Future<void> deleteSubject(
    int subjectId,
  ) async {
    final db = await database;

    final classAssignments =
        await db.rawQuery(
      '''
      SELECT COUNT(*) AS total
      FROM class_subject_assignments
      WHERE subject_id = ?
      AND deleted_at IS NULL
      ''',
      [
        subjectId,
      ],
    );

    final teaching =
        await db.rawQuery(
      '''
      SELECT COUNT(*) AS total
      FROM teaching_assignments
      WHERE subject_id = ?
      AND deleted_at IS NULL
      ''',
      [
        subjectId,
      ],
    );

    final usage =
        ((classAssignments.first[
                    'total']
                as int?) ??
            0) +
        ((teaching.first['total']
                as int?) ??
            0);

    if (usage > 0) {
      throw Exception(
        'This subject cannot be deleted because it is already assigned.',
      );
    }

    await db.transaction(
      (txn) async {
        final rows =
            await txn.query(
          'subjects',
          columns: [
            'sync_id',
          ],
          where: 'id = ?',
          whereArgs: [
            subjectId,
          ],
          limit: 1,
        );

        if (rows.isEmpty) {
          return;
        }

        final now =
            DateTime.now()
                .toIso8601String();

        await txn.update(
          'subjects',
          {
            'deleted_at': now,
            'updated_at': now,
            'sync_status':
                'pending',
          },
          where: 'id = ?',
          whereArgs: [
            subjectId,
          ],
        );

        await _queueSync(
          txn,
          entityType: 'subject',
          entitySyncId:
              rows.first[
                      'sync_id']
                  .toString(),
          operation: 'delete',
          priority: 40,
        );
      },
    );
  }

  // =====================================================
  // CLASS SUBJECT ASSIGNMENTS
  // =====================================================

  Future<void> assignSubjectToClass({
    required int classId,
    required int subjectId,
  }) async {
    final db = await database;

    final now =
        DateTime.now()
            .toIso8601String();

    final syncId =
        _uuid.v4();

    await db.transaction(
      (txn) async {
        await txn.insert(
          'class_subject_assignments',
          {
            'sync_id': syncId,
            'class_id': classId,
            'subject_id': subjectId,

            'sync_status':
                'pending',
            'last_synced_at':
                null,
            'deleted_at':
                null,

            'created_at': now,
            'updated_at': now,
          },
        );

        await _queueSync(
          txn,
          entityType:
              'class_subject_assignment',
          entitySyncId:
              syncId,
          operation: 'upsert',
          priority: 50,
        );
      },
    );
  }

  Future<void> removeSubjectFromClass({
    required int classId,
    required int subjectId,
  }) async {
    final db = await database;

    final teaching =
        await db.rawQuery(
      '''
      SELECT COUNT(*) AS total
      FROM teaching_assignments
      WHERE class_id = ?
      AND subject_id = ?
      AND deleted_at IS NULL
      ''',
      [
        classId,
        subjectId,
      ],
    );

    final usage =
        (teaching.first['total']
                as int?) ??
            0;

    if (usage > 0) {
      throw Exception(
        'Remove the teacher assignment for this subject first.',
      );
    }

    await db.transaction(
      (txn) async {
        final rows =
            await txn.query(
          'class_subject_assignments',
          where: '''
            class_id = ?
            AND subject_id = ?
          ''',
          whereArgs: [
            classId,
            subjectId,
          ],
          limit: 1,
        );

        if (rows.isEmpty) {
          return;
        }

        final syncId =
            rows.first['sync_id']
                .toString();

        await _queueSync(
          txn,
          entityType:
              'class_subject_assignment',
          entitySyncId:
              syncId,
          operation: 'delete',
          priority: 50,
        );

        await txn.delete(
          'class_subject_assignments',
          where: 'id = ?',
          whereArgs: [
            rows.first['id'],
          ],
        );
      },
    );
  }

  Future<List<Map<String, Object?>>>
      getSubjectsForClass(
    int classId,
  ) async {
    final db = await database;

    return db.rawQuery(
      '''
      SELECT
        s.*

      FROM class_subject_assignments csa

      INNER JOIN subjects s
        ON s.id = csa.subject_id

      WHERE csa.class_id = ?
      AND csa.deleted_at IS NULL
      AND s.deleted_at IS NULL

      ORDER BY
        s.subject_name
        COLLATE NOCASE ASC
      ''',
      [
        classId,
      ],
    );
  }

  Future<List<Map<String, Object?>>>
      getClassesForSubject(
    int subjectId,
  ) async {
    final db = await database;

    return db.rawQuery(
      '''
      SELECT
        sc.*

      FROM class_subject_assignments csa

      INNER JOIN school_classes sc
        ON sc.id = csa.class_id

      WHERE csa.subject_id = ?
      AND csa.deleted_at IS NULL
      AND sc.deleted_at IS NULL

      ORDER BY
        sc.sort_order ASC,
        sc.class_name
        COLLATE NOCASE ASC
      ''',
      [
        subjectId,
      ],
    );
  }

  // =====================================================
  // TEACHING ASSIGNMENTS
  // =====================================================

  Future<void> assignTeacherToSubject({
    required int teacherId,
    required int subjectId,
    required int classId,
    int? sectionId,
  }) async {
    final db = await database;

    final classSubject =
        await db.query(
      'class_subject_assignments',
      where: '''
        class_id = ?
        AND subject_id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        classId,
        subjectId,
      ],
      limit: 1,
    );

    if (classSubject.isEmpty) {
      throw Exception(
        'This subject must first be assigned to the selected class.',
      );
    }

    final now =
        DateTime.now()
            .toIso8601String();

    final syncId =
        _uuid.v4();

    await db.transaction(
      (txn) async {
        await txn.insert(
          'teaching_assignments',
          {
            'sync_id': syncId,
            'teacher_id':
                teacherId,
            'subject_id':
                subjectId,
            'class_id':
                classId,
            'section_id':
                sectionId ?? 0,

            'sync_status':
                'pending',
            'last_synced_at':
                null,
            'deleted_at':
                null,

            'created_at': now,
            'updated_at': now,
          },
        );

        await _queueSync(
          txn,
          entityType:
              'teaching_assignment',
          entitySyncId:
              syncId,
          operation: 'upsert',
          priority: 60,
        );
      },
    );
  }

  Future<List<Map<String, Object?>>>
      getTeachingAssignments() async {
    final db = await database;

    final schoolId =
        await getSchoolId();

    if (schoolId == null) {
      return [];
    }

    return db.rawQuery(
      '''
      SELECT
        ta.id,
        ta.sync_id,

        t.id AS teacher_id,
        t.first_name,
        t.last_name,

        s.id AS subject_id,
        s.subject_name,
        s.subject_code,

        sc.id AS class_id,
        sc.class_name,

        cs.id AS section_id,
        cs.section_name

      FROM teaching_assignments ta

      INNER JOIN teachers t
        ON t.id = ta.teacher_id

      INNER JOIN subjects s
        ON s.id = ta.subject_id

      INNER JOIN school_classes sc
        ON sc.id = ta.class_id

      LEFT JOIN class_sections cs
        ON cs.id = ta.section_id

      WHERE t.school_id = ?

      AND ta.deleted_at IS NULL
      AND t.deleted_at IS NULL
      AND s.deleted_at IS NULL
      AND sc.deleted_at IS NULL

      ORDER BY
        sc.class_name
          COLLATE NOCASE ASC,
        s.subject_name
          COLLATE NOCASE ASC
      ''',
      [
        schoolId,
      ],
    );
  }

  Future<List<Map<String, Object?>>>
      getTeachingAssignmentsForTeacher(
    int teacherId,
  ) async {
    final db = await database;

    return db.rawQuery(
      '''
      SELECT
        ta.id,
        ta.sync_id,

        s.id AS subject_id,
        s.subject_name,
        s.subject_code,

        sc.id AS class_id,
        sc.class_name,

        cs.id AS section_id,
        cs.section_name

      FROM teaching_assignments ta

      INNER JOIN subjects s
        ON s.id = ta.subject_id

      INNER JOIN school_classes sc
        ON sc.id = ta.class_id

      LEFT JOIN class_sections cs
        ON cs.id = ta.section_id

      WHERE ta.teacher_id = ?

      AND ta.deleted_at IS NULL
      AND s.deleted_at IS NULL
      AND sc.deleted_at IS NULL

      ORDER BY
        sc.class_name
          COLLATE NOCASE ASC,
        s.subject_name
          COLLATE NOCASE ASC
      ''',
      [
        teacherId,
      ],
    );
  }

  Future<void> deleteTeachingAssignment(
    int assignmentId,
  ) async {
    final db = await database;

    await db.transaction(
      (txn) async {
        final rows =
            await txn.query(
          'teaching_assignments',
          where: 'id = ?',
          whereArgs: [
            assignmentId,
          ],
          limit: 1,
        );

        if (rows.isEmpty) {
          return;
        }

        final syncId =
            rows.first['sync_id']
                .toString();

        await _queueSync(
          txn,
          entityType:
              'teaching_assignment',
          entitySyncId:
              syncId,
          operation: 'delete',
          priority: 60,
        );

        await txn.delete(
          'teaching_assignments',
          where: 'id = ?',
          whereArgs: [
            assignmentId,
          ],
        );
      },
    );
  }
}