import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';

class ExamService {
  ExamService._(this._appDatabase);

  static final _instances = Expando<ExamService>();

  static ExamService get instance {
    final app = AppDatabase.instance;
    return _instances[app] ??= ExamService._(app);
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

    await _createExamTermsTable(
      db,
    );

    await _createIndexes(
      db,
    );

    _initialized = true;
  }

  // =====================================================
  // EXAM TERMS TABLE
  // =====================================================

  Future<void> _createExamTermsTable(
    Database db,
  ) async {
    await db.execute(
      '''
      CREATE TABLE IF NOT EXISTS exam_terms (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        sync_id TEXT NOT NULL UNIQUE,

        school_id INTEGER NOT NULL,
        academic_year_id INTEGER NOT NULL,

        term_no INTEGER NOT NULL,
        term_name TEXT NOT NULL,

        start_date TEXT,
        end_date TEXT,

        status TEXT NOT NULL DEFAULT 'draft',

        annual_weight REAL NOT NULL DEFAULT 0,

        marks_locked INTEGER NOT NULL DEFAULT 0,
        result_finalized INTEGER NOT NULL DEFAULT 0,

        sync_status TEXT NOT NULL DEFAULT 'pending',
        last_synced_at TEXT,

        deleted_at TEXT,

        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,

        UNIQUE(
          school_id,
          academic_year_id,
          term_no
        ),

        CHECK(
          term_no IN (1, 2, 3)
        ),

        CHECK(
          status IN (
            'draft',
            'active',
            'completed'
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
      idx_exam_terms_school_year
      ON exam_terms(
        school_id,
        academic_year_id
      )
      ''',
    );

    await db.execute(
      '''
      CREATE INDEX IF NOT EXISTS
      idx_exam_terms_status
      ON exam_terms(
        status
      )
      ''',
    );
  }

  // =====================================================
  // GET ACADEMIC YEARS
  // =====================================================

  Future<List<Map<String, Object?>>>
      getAcademicYears() async {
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
      'academic_years',
      where: 'school_id = ?',
      whereArgs: [
        schoolId,
      ],
      orderBy:
          'is_active DESC, id DESC',
    );
  }

  // =====================================================
  // GET ACTIVE ACADEMIC YEAR
  // =====================================================

  Future<Map<String, Object?>?>
      getActiveAcademicYear() async {
    await initialize();

    final db =
        await _appDatabase.database;

    final schoolId =
        await _appDatabase
            .getSchoolId();

    if (schoolId == null) {
      return null;
    }

    final result =
        await db.query(
      'academic_years',
      where:
          'school_id = ? AND is_active = 1',
      whereArgs: [
        schoolId,
      ],
      orderBy: 'id DESC',
      limit: 1,
    );

    if (result.isNotEmpty) {
      return result.first;
    }

    final fallback =
        await db.query(
      'academic_years',
      where: 'school_id = ?',
      whereArgs: [
        schoolId,
      ],
      orderBy: 'id DESC',
      limit: 1,
    );

    if (fallback.isEmpty) {
      return null;
    }

    return fallback.first;
  }

  // =====================================================
  // ENSURE THREE TERMS
  // =====================================================

  Future<void> ensureThreeTerms({
    required int academicYearId,
  }) async {
    await initialize();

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

    final now =
        DateTime.now().toIso8601String();

    final terms = [
      {
        'term_no': 1,
        'term_name': '1st Term',
        'annual_weight': 33.33,
      },
      {
        'term_no': 2,
        'term_name': '2nd Term',
        'annual_weight': 33.33,
      },
      {
        'term_no': 3,
        'term_name': '3rd Term',
        'annual_weight': 33.34,
      },
    ];

    for (final term in terms) {
      await db.insert(
        'exam_terms',
        {
          'sync_id':
              _uuid.v4(),
          'school_id':
              schoolId,
          'academic_year_id':
              academicYearId,
          'term_no':
              term['term_no'],
          'term_name':
              term['term_name'],
          'start_date':
              null,
          'end_date':
              null,
          'status':
              'draft',
          'annual_weight':
              term[
                  'annual_weight'],
          'marks_locked':
              0,
          'result_finalized':
              0,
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
        conflictAlgorithm:
            ConflictAlgorithm.ignore,
      );
    }
  }

  // =====================================================
  // GET TERMS
  // =====================================================

  Future<List<Map<String, Object?>>>
      getTerms({
    required int academicYearId,
  }) async {
    await ensureThreeTerms(
      academicYearId:
          academicYearId,
    );

    final db =
        await _appDatabase.database;

    final schoolId =
        await _appDatabase
            .getSchoolId();

    if (schoolId == null) {
      return [];
    }

    return db.query(
      'exam_terms',
      where: '''
        school_id = ?
        AND academic_year_id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        schoolId,
        academicYearId,
      ],
      orderBy:
          'term_no ASC',
    );
  }

  // =====================================================
  // GET TERM
  // =====================================================

  Future<Map<String, Object?>?>
      getTerm(
    int termId,
  ) async {
    await initialize();

    final db =
        await _appDatabase.database;

    final result =
        await db.query(
      'exam_terms',
      where: '''
        id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        termId,
      ],
      limit: 1,
    );

    if (result.isEmpty) {
      return null;
    }

    return result.first;
  }

  // =====================================================
  // UPDATE TERM SETUP
  // =====================================================

  Future<void> updateTerm({
    required int termId,
    DateTime? startDate,
    DateTime? endDate,
    required String status,
    required double annualWeight,
  }) async {
    await initialize();

    if (![
      'draft',
      'active',
      'completed',
    ].contains(status)) {
      throw Exception(
        'Invalid exam status.',
      );
    }

    if (annualWeight < 0 ||
        annualWeight > 100) {
      throw Exception(
        'Annual weight must be between 0 and 100.',
      );
    }

    if (startDate != null &&
        endDate != null &&
        endDate.isBefore(
          startDate,
        )) {
      throw Exception(
        'End date cannot be before start date.',
      );
    }

    final db =
        await _appDatabase.database;

    await db.update(
      'exam_terms',
      {
        'start_date':
            startDate == null
                ? null
                : _dateOnly(
                    startDate,
                  ),
        'end_date':
            endDate == null
                ? null
                : _dateOnly(
                    endDate,
                  ),
        'status':
            status,
        'annual_weight':
            annualWeight,
        'sync_status':
            'pending',
        'updated_at':
            DateTime.now()
                .toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [
        termId,
      ],
    );
  }

  // =====================================================
  // SET MARKS LOCK
  // =====================================================

  Future<void> setMarksLocked({
    required int termId,
    required bool locked,
  }) async {
    await initialize();

    final db =
        await _appDatabase.database;

    await db.update(
      'exam_terms',
      {
        'marks_locked':
            locked ? 1 : 0,
        'sync_status':
            'pending',
        'updated_at':
            DateTime.now()
                .toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [
        termId,
      ],
    );
  }

  // =====================================================
  // SET RESULT FINALIZED
  // =====================================================

  Future<void> setResultFinalized({
    required int termId,
    required bool finalized,
  }) async {
    await initialize();

    final db =
        await _appDatabase.database;

    await db.update(
      'exam_terms',
      {
        'result_finalized':
            finalized ? 1 : 0,
        'sync_status':
            'pending',
        'updated_at':
            DateTime.now()
                .toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [
        termId,
      ],
    );
  }

  // =====================================================
  // TOTAL ANNUAL WEIGHT
  // =====================================================

  Future<double> getTotalAnnualWeight({
    required int academicYearId,
  }) async {
    await initialize();

    final db =
        await _appDatabase.database;

    final schoolId =
        await _appDatabase
            .getSchoolId();

    if (schoolId == null) {
      return 0;
    }

    final result =
        await db.rawQuery(
      '''
      SELECT
        COALESCE(
          SUM(annual_weight),
          0
        ) AS total_weight

      FROM exam_terms

      WHERE school_id = ?
      AND academic_year_id = ?
      AND deleted_at IS NULL
      ''',
      [
        schoolId,
        academicYearId,
      ],
    );

    if (result.isEmpty) {
      return 0;
    }

    final value =
        result.first[
            'total_weight'];

    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(
          value?.toString() ??
              '',
        ) ??
        0;
  }

  // =====================================================
  // CHECK ANNUAL WEIGHTS
  // =====================================================

  Future<bool> annualWeightsAreValid({
    required int academicYearId,
  }) async {
    final total =
        await getTotalAnnualWeight(
      academicYearId:
          academicYearId,
    );

    return (total - 100).abs() <
        0.01;
  }

  // =====================================================
  // FORMAT DATE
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
}