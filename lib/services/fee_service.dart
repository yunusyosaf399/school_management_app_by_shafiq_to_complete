import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';

class FeeService {
  FeeService._(this._appDatabase);

  static final _instances = Expando<FeeService>();

  static FeeService get instance {
    final app = AppDatabase.instance;
    return _instances[app] ??= FeeService._(app);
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

    final db = await _appDatabase.database;

    // ===================================================
    // CLASS FEE STRUCTURE
    // ===================================================

    await db.execute('''
      CREATE TABLE IF NOT EXISTS fee_structures (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        sync_id TEXT NOT NULL UNIQUE,

        school_id INTEGER NOT NULL,
        class_id INTEGER NOT NULL,

        monthly_fee REAL NOT NULL DEFAULT 0,

        default_discount_percentage
          REAL NOT NULL DEFAULT 0,

        effective_from TEXT,

        is_active INTEGER NOT NULL DEFAULT 1,

        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,

        UNIQUE(
          school_id,
          class_id
        )
      )
    ''');

    // ===================================================
    // STUDENT MONTHLY FEE
    // ===================================================

    await db.execute('''
      CREATE TABLE IF NOT EXISTS student_fee_charges (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        sync_id TEXT NOT NULL UNIQUE,

        school_id INTEGER NOT NULL,
        student_id INTEGER NOT NULL,
        class_id INTEGER NOT NULL,

        class_name TEXT NOT NULL,
        section_name TEXT,

        fee_month TEXT NOT NULL,

        monthly_fee REAL NOT NULL DEFAULT 0,

        discount_percentage
          REAL NOT NULL DEFAULT 0,

        discount_amount
          REAL NOT NULL DEFAULT 0,

        other_charges
          REAL NOT NULL DEFAULT 0,

        notes TEXT,

        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,

        UNIQUE(
          student_id,
          fee_month
        )
      )
    ''');

    // ===================================================
    // PAYMENTS
    // ===================================================

    await db.execute('''
      CREATE TABLE IF NOT EXISTS fee_payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        sync_id TEXT NOT NULL UNIQUE,

        school_id INTEGER NOT NULL,

        charge_id INTEGER NOT NULL,
        student_id INTEGER NOT NULL,

        receipt_no TEXT NOT NULL UNIQUE,

        amount REAL NOT NULL,

        payment_date TEXT NOT NULL,

        payment_method
          TEXT NOT NULL DEFAULT 'cash',

        reference_no TEXT,

        notes TEXT,

        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT
      )
    ''');

    // ===================================================
    // SAFE MIGRATION FOR EXISTING DATABASE
    // ===================================================

    await _addColumnIfMissing(
      db,
      table: 'fee_structures',
      column: 'default_discount_percentage',
      definition:
          'default_discount_percentage REAL NOT NULL DEFAULT 0',
    );

    await _addColumnIfMissing(
      db,
      table: 'student_fee_charges',
      column: 'discount_percentage',
      definition:
          'discount_percentage REAL NOT NULL DEFAULT 0',
    );

    // Convert any older fixed discount values
    // into a percentage so old records remain valid.
    await db.execute('''
      UPDATE student_fee_charges
      SET discount_percentage =
        CASE
          WHEN monthly_fee > 0
          THEN (
            discount_amount /
            monthly_fee
          ) * 100
          ELSE 0
        END
      WHERE discount_amount > 0
      AND (
        discount_percentage IS NULL
        OR discount_percentage = 0
      )
    ''');

    // ===================================================
    // INDEXES
    // ===================================================

    await db.execute('''
      CREATE INDEX IF NOT EXISTS
      idx_fee_structures_class
      ON fee_structures(
        school_id,
        class_id
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS
      idx_student_fee_month
      ON student_fee_charges(
        school_id,
        fee_month
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS
      idx_student_fee_student
      ON student_fee_charges(
        student_id,
        fee_month
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS
      idx_fee_payments_charge
      ON fee_payments(
        charge_id
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS
      idx_fee_payments_student
      ON fee_payments(
        student_id
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS
      idx_fee_payments_date
      ON fee_payments(
        payment_date
      )
    ''');

    _initialized = true;
  }

  // =====================================================
  // COLUMN MIGRATION
  // =====================================================

  Future<bool> _columnExists(
    Database db, {
    required String table,
    required String column,
  }) async {
    final columns = await db.rawQuery(
      'PRAGMA table_info($table)',
    );

    return columns.any(
      (row) =>
          row['name']?.toString() ==
          column,
    );
  }

  Future<void> _addColumnIfMissing(
    Database db, {
    required String table,
    required String column,
    required String definition,
  }) async {
    final exists = await _columnExists(
      db,
      table: table,
      column: column,
    );

    if (exists) {
      return;
    }

    await db.execute(
      'ALTER TABLE $table '
      'ADD COLUMN $definition',
    );
  }

  // =====================================================
  // SAVE CLASS FEE STRUCTURE
  // =====================================================

  Future<void> saveClassFeeStructure({
    required int classId,
    required double monthlyFee,
    required double discountPercentage,
  }) async {
    await initialize();

    if (monthlyFee < 0) {
      throw Exception(
        'Monthly fee cannot be negative.',
      );
    }

    if (discountPercentage < 0 ||
        discountPercentage > 100) {
      throw Exception(
        'Discount percentage must be between 0 and 100.',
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

    final db =
        await _appDatabase.database;

    final classRows = await db.query(
      'school_classes',
      columns: [
        'id',
      ],
      where: '''
        id = ?
        AND school_id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        classId,
        schoolId,
      ],
      limit: 1,
    );

    if (classRows.isEmpty) {
      throw Exception(
        'Selected class was not found.',
      );
    }

    final now =
        DateTime.now()
            .toIso8601String();

    final existing = await db.query(
      'fee_structures',
      where: '''
        school_id = ?
        AND class_id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        schoolId,
        classId,
      ],
      limit: 1,
    );

    if (existing.isEmpty) {
      await db.insert(
        'fee_structures',
        {
          'sync_id':
              _uuid.v4(),
          'school_id':
              schoolId,
          'class_id':
              classId,
          'monthly_fee':
              _roundMoney(
            monthlyFee,
          ),
          'default_discount_percentage':
              discountPercentage,
          'effective_from':
              _dateOnly(
            DateTime.now(),
          ),
          'is_active':
              1,
          'created_at':
              now,
          'updated_at':
              now,
          'deleted_at':
              null,
        },
      );
    } else {
      await db.update(
        'fee_structures',
        {
          'monthly_fee':
              _roundMoney(
            monthlyFee,
          ),
          'default_discount_percentage':
              discountPercentage,
          'is_active':
              1,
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
  // COMPATIBILITY METHOD
  // =====================================================

  Future<void> saveClassMonthlyFee({
    required int classId,
    required double monthlyFee,
    double discountPercentage = 0,
  }) async {
    await saveClassFeeStructure(
      classId: classId,
      monthlyFee: monthlyFee,
      discountPercentage:
          discountPercentage,
    );
  }

  // =====================================================
  // GET CLASS FEE STRUCTURE
  // =====================================================

  Future<Map<String, Object?>?>
      getClassFeeStructure(
    int classId,
  ) async {
    await initialize();

    final schoolId =
        await _appDatabase
            .getSchoolId();

    if (schoolId == null) {
      return null;
    }

    final db =
        await _appDatabase.database;

    final result = await db.query(
      'fee_structures',
      where: '''
        school_id = ?
        AND class_id = ?
        AND is_active = 1
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        schoolId,
        classId,
      ],
      limit: 1,
    );

    if (result.isEmpty) {
      return null;
    }

    return result.first;
  }

  // =====================================================
  // CLASS MONTHLY FEE
  // =====================================================

  Future<double?> getClassMonthlyFee(
    int classId,
  ) async {
    final structure =
        await getClassFeeStructure(
      classId,
    );

    if (structure == null) {
      return null;
    }

    return _toDouble(
      structure['monthly_fee'],
    );
  }

  // =====================================================
  // CLASS DEFAULT DISCOUNT
  // =====================================================

  Future<double>
      getClassDefaultDiscountPercentage(
    int classId,
  ) async {
    final structure =
        await getClassFeeStructure(
      classId,
    );

    if (structure == null) {
      return 0;
    }

    return _toDouble(
      structure[
          'default_discount_percentage'],
    );
  }

  // =====================================================
  // CLASS FEE STRUCTURES
  // =====================================================

  Future<List<Map<String, Object?>>>
      getClassFeeStructures() async {
    await initialize();

    final schoolId =
        await _appDatabase
            .getSchoolId();

    if (schoolId == null) {
      return [];
    }

    final db =
        await _appDatabase.database;

    return db.rawQuery(
      '''
      SELECT
        sc.id AS class_id,
        sc.class_name,

        fs.id AS fee_structure_id,
        fs.sync_id AS fee_sync_id,
        fs.monthly_fee,
        fs.default_discount_percentage,
        fs.effective_from,
        fs.is_active

      FROM school_classes sc

      LEFT JOIN fee_structures fs
        ON fs.class_id = sc.id
        AND fs.school_id = sc.school_id
        AND fs.deleted_at IS NULL

      WHERE sc.school_id = ?
      AND sc.deleted_at IS NULL

      ORDER BY
        sc.sort_order ASC,
        sc.class_name COLLATE NOCASE ASC
      ''',
      [
        schoolId,
      ],
    );
  }

  // =====================================================
  // GENERATE MONTHLY FEES
  // =====================================================

  Future<int> generateMonthlyFees({
    required int classId,
    int? sectionId,
    required int year,
    required int month,
  }) async {
    await initialize();

    if (month < 1 ||
        month > 12) {
      throw Exception(
        'Invalid month.',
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

    final db =
        await _appDatabase.database;

    // ===================================================
    // CLASS
    // ===================================================

    final classRows = await db.query(
      'school_classes',
      where: '''
        id = ?
        AND school_id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        classId,
        schoolId,
      ],
      limit: 1,
    );

    if (classRows.isEmpty) {
      throw Exception(
        'Selected class was not found.',
      );
    }

    final className =
        classRows.first['class_name']
                ?.toString()
                .trim() ??
            '';

    // ===================================================
    // FEE STRUCTURE
    // ===================================================

    final structure =
        await getClassFeeStructure(
      classId,
    );

    if (structure == null) {
      throw Exception(
        'Monthly fee has not been configured for $className.',
      );
    }

    final monthlyFee =
        _toDouble(
      structure['monthly_fee'],
    );

    final discountPercentage =
        _toDouble(
      structure[
          'default_discount_percentage'],
    );

    final discountAmount =
        _calculateDiscountAmount(
      monthlyFee:
          monthlyFee,
      percentage:
          discountPercentage,
    );

    // ===================================================
    // SECTION
    // ===================================================

    String? sectionName;

    if (sectionId != null &&
        sectionId > 0) {
      final sectionRows =
          await db.query(
        'class_sections',
        where: '''
          id = ?
          AND class_id = ?
          AND deleted_at IS NULL
        ''',
        whereArgs: [
          sectionId,
          classId,
        ],
        limit: 1,
      );

      if (sectionRows.isEmpty) {
        throw Exception(
          'Selected section was not found.',
        );
      }

      sectionName =
          sectionRows.first[
                      'section_name']
                  ?.toString()
                  .trim() ??
              '';
    }

    // ===================================================
    // STUDENTS
    // ===================================================

    final List<Map<String, Object?>>
        students;

    if (sectionName != null &&
        sectionName.isNotEmpty) {
      students = await db.query(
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
          student_first_name COLLATE NOCASE ASC,
          student_last_name COLLATE NOCASE ASC
        ''',
      );
    } else {
      students = await db.query(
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
          student_first_name COLLATE NOCASE ASC,
          student_last_name COLLATE NOCASE ASC
        ''',
      );
    }

    if (students.isEmpty) {
      throw Exception(
        'No active students were found for this class or section.',
      );
    }

    final feeMonth =
        _monthKey(
      year,
      month,
    );

    final now =
        DateTime.now()
            .toIso8601String();

    int created = 0;

    await db.transaction(
      (txn) async {
        for (final student in students) {
          final studentId =
              _toInt(
            student['id'],
          );

          if (studentId == null) {
            continue;
          }

          final studentSection =
              student['section']
                      ?.toString()
                      .trim() ??
                  '';

          final inserted =
              await txn.insert(
            'student_fee_charges',
            {
              'sync_id':
                  _uuid.v4(),
              'school_id':
                  schoolId,
              'student_id':
                  studentId,
              'class_id':
                  classId,
              'class_name':
                  className,
              'section_name':
                  studentSection,
              'fee_month':
                  feeMonth,
              'monthly_fee':
                  _roundMoney(
                monthlyFee,
              ),
              'discount_percentage':
                  discountPercentage,
              'discount_amount':
                  discountAmount,
              'other_charges':
                  0.0,
              'notes':
                  null,
              'created_at':
                  now,
              'updated_at':
                  now,
              'deleted_at':
                  null,
            },
            conflictAlgorithm:
                ConflictAlgorithm.ignore,
          );

          if (inserted > 0) {
            created++;
          }
        }
      },
    );

    return created;
  }

  // =====================================================
  // UPDATE INDIVIDUAL STUDENT FEE
  // =====================================================

  Future<void> updateFeeCharge({
    required int chargeId,
    required double discountPercentage,
    required double otherCharges,
    String notes = '',
  }) async {
    await initialize();

    if (discountPercentage < 0 ||
        discountPercentage > 100) {
      throw Exception(
        'Discount percentage must be between 0 and 100.',
      );
    }

    if (otherCharges < 0) {
      throw Exception(
        'Other charges cannot be negative.',
      );
    }

    final db =
        await _appDatabase.database;

    final chargeRows = await db.query(
      'student_fee_charges',
      where: '''
        id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        chargeId,
      ],
      limit: 1,
    );

    if (chargeRows.isEmpty) {
      throw Exception(
        'Fee record was not found.',
      );
    }

    final monthlyFee =
        _toDouble(
      chargeRows.first['monthly_fee'],
    );

    final discountAmount =
        _calculateDiscountAmount(
      monthlyFee:
          monthlyFee,
      percentage:
          discountPercentage,
    );

    await db.update(
      'student_fee_charges',
      {
        'discount_percentage':
            discountPercentage,
        'discount_amount':
            discountAmount,
        'other_charges':
            _roundMoney(
          otherCharges,
        ),
        'notes':
            notes.trim(),
        'updated_at':
            DateTime.now()
                .toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [
        chargeId,
      ],
    );
  }

  // =====================================================
  // GET MONTHLY RECORDS
  // =====================================================

  Future<List<Map<String, Object?>>>
      getMonthlyFeeRecords({
    required int classId,
    int? sectionId,
    required int year,
    required int month,
    String search = '',
  }) async {
    await initialize();

    final schoolId =
        await _appDatabase
            .getSchoolId();

    if (schoolId == null) {
      return [];
    }

    final db =
        await _appDatabase.database;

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
          AND class_id = ?
          AND deleted_at IS NULL
        ''',
        whereArgs: [
          sectionId,
          classId,
        ],
        limit: 1,
      );

      if (sectionRows.isNotEmpty) {
        sectionName =
            sectionRows.first[
                        'section_name']
                    ?.toString()
                    .trim() ??
                '';
      }
    }

    final feeMonth =
        _monthKey(
      year,
      month,
    );

    final args =
        <Object?>[
      schoolId,
      classId,
      feeMonth,
    ];

    String sectionSql = '';

    if (sectionName != null &&
        sectionName.isNotEmpty) {
      sectionSql = '''
        AND LOWER(fc.section_name)
          = LOWER(?)
      ''';

      args.add(
        sectionName,
      );
    }

    String searchSql = '';

    final cleanSearch =
        search.trim();

    if (cleanSearch.isNotEmpty) {
      searchSql = '''
        AND (
          s.student_name LIKE ?
          OR s.student_first_name LIKE ?
          OR s.student_last_name LIKE ?
          OR s.father_name LIKE ?
          OR s.admission_no LIKE ?
          OR s.roll_no LIKE ?
        )
      ''';

      final text =
          '%$cleanSearch%';

      args.addAll(
        [
          text,
          text,
          text,
          text,
          text,
          text,
        ],
      );
    }

    final rows =
        await db.rawQuery(
      '''
      SELECT
        fc.*,

        s.admission_no,
        s.roll_no,

        s.student_name,
        s.student_first_name,
        s.student_last_name,

        s.father_name,
        s.father_first_name,
        s.father_last_name,

        COALESCE(
          (
            SELECT SUM(fp.amount)
            FROM fee_payments fp
            WHERE fp.charge_id = fc.id
            AND fp.deleted_at IS NULL
          ),
          0
        ) AS amount_paid

      FROM student_fee_charges fc

      INNER JOIN students s
        ON s.id = fc.student_id

      WHERE fc.school_id = ?
      AND fc.class_id = ?
      AND fc.fee_month = ?

      $sectionSql
      $searchSql

      AND fc.deleted_at IS NULL
      AND s.deleted_at IS NULL

      ORDER BY
        s.student_first_name COLLATE NOCASE ASC,
        s.student_last_name COLLATE NOCASE ASC
      ''',
      args,
    );

    return rows.map(
      (row) {
        final item =
            Map<String, Object?>.from(
          row,
        );

        final monthlyFee =
            _toDouble(
          item['monthly_fee'],
        );

        final discount =
            _toDouble(
          item['discount_amount'],
        );

        final other =
            _toDouble(
          item['other_charges'],
        );

        final paid =
            _toDouble(
          item['amount_paid'],
        );

        final total =
            _roundMoney(
          monthlyFee -
              discount +
              other,
        );

        final rawBalance =
            total - paid;

        final balance =
            rawBalance < 0
                ? 0.0
                : _roundMoney(
                    rawBalance,
                  );

        item['total_fee'] =
            total;

        item['balance'] =
            balance;

        if (paid <= 0.005) {
          item['fee_status'] =
              'Unpaid';
        } else if (balance > 0.005) {
          item['fee_status'] =
              'Partial';
        } else {
          item['fee_status'] =
              'Paid';
        }

        return item;
      },
    ).toList();
  }

  // =====================================================
  // PAYMENT
  // =====================================================

  Future<Map<String, Object?>>
      recordPayment({
    required int chargeId,
    required double amount,
    required DateTime paymentDate,
    String paymentMethod = 'cash',
    String referenceNo = '',
    String notes = '',
  }) async {
    await initialize();

    if (amount <= 0) {
      throw Exception(
        'Payment amount must be greater than zero.',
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

    final db =
        await _appDatabase.database;

    final chargeRows = await db.query(
      'student_fee_charges',
      where: '''
        id = ?
        AND school_id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        chargeId,
        schoolId,
      ],
      limit: 1,
    );

    if (chargeRows.isEmpty) {
      throw Exception(
        'Fee record was not found.',
      );
    }

    final charge =
        chargeRows.first;

    final studentId =
        _toInt(
      charge['student_id'],
    );

    if (studentId == null) {
      throw Exception(
        'Student record is invalid.',
      );
    }

    final monthlyFee =
        _toDouble(
      charge['monthly_fee'],
    );

    final discount =
        _toDouble(
      charge['discount_amount'],
    );

    final otherCharges =
        _toDouble(
      charge['other_charges'],
    );

    final totalFee =
        _roundMoney(
      monthlyFee -
          discount +
          otherCharges,
    );

    final paidResult =
        await db.rawQuery(
      '''
      SELECT
        COALESCE(
          SUM(amount),
          0
        ) AS total

      FROM fee_payments

      WHERE charge_id = ?
      AND deleted_at IS NULL
      ''',
      [
        chargeId,
      ],
    );

    final alreadyPaid =
        _toDouble(
      paidResult.first['total'],
    );

    final balance =
        _roundMoney(
      totalFee - alreadyPaid,
    );

    if (balance <= 0.005) {
      throw Exception(
        'This fee has already been paid in full.',
      );
    }

    if (amount >
        balance + 0.005) {
      throw Exception(
        'Payment amount cannot be greater than the remaining balance.',
      );
    }

    final now =
        DateTime.now()
            .toIso8601String();

    final syncId =
        _uuid.v4();

    final receiptNo =
        _createReceiptNumber();

    final paymentId =
        await db.insert(
      'fee_payments',
      {
        'sync_id':
            syncId,
        'school_id':
            schoolId,
        'charge_id':
            chargeId,
        'student_id':
            studentId,
        'receipt_no':
            receiptNo,
        'amount':
            _roundMoney(
          amount,
        ),
        'payment_date':
            _dateOnly(
          paymentDate,
        ),
        'payment_method':
            paymentMethod
                .trim()
                .toLowerCase(),
        'reference_no':
            referenceNo.trim(),
        'notes':
            notes.trim(),
        'created_at':
            now,
        'updated_at':
            now,
        'deleted_at':
            null,
      },
    );

    return {
      'payment_id':
          paymentId,
      'receipt_no':
          receiptNo,
      'amount':
          amount,
      'remaining_balance':
          _roundMoney(
        balance - amount,
      ),
    };
  }

  // =====================================================
  // PAYMENT HISTORY
  // =====================================================

  Future<List<Map<String, Object?>>>
      getPaymentHistory(
    int chargeId,
  ) async {
    await initialize();

    final db =
        await _appDatabase.database;

    return db.query(
      'fee_payments',
      where: '''
        charge_id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        chargeId,
      ],
      orderBy: '''
        payment_date DESC,
        id DESC
      ''',
    );
  }

  // =====================================================
  // STUDENT FEE HISTORY
  // =====================================================

  Future<List<Map<String, Object?>>>
      getStudentFeeHistory(
    int studentId,
  ) async {
    await initialize();

    final db =
        await _appDatabase.database;

    final rows =
        await db.rawQuery(
      '''
      SELECT
        fc.*,

        COALESCE(
          (
            SELECT SUM(fp.amount)
            FROM fee_payments fp
            WHERE fp.charge_id = fc.id
            AND fp.deleted_at IS NULL
          ),
          0
        ) AS amount_paid

      FROM student_fee_charges fc

      WHERE fc.student_id = ?
      AND fc.deleted_at IS NULL

      ORDER BY
        fc.fee_month DESC
      ''',
      [
        studentId,
      ],
    );

    return rows.map(
      (row) {
        final item =
            Map<String, Object?>.from(
          row,
        );

        final total =
            _roundMoney(
          _toDouble(
                item['monthly_fee'],
              ) -
              _toDouble(
                item['discount_amount'],
              ) +
              _toDouble(
                item['other_charges'],
              ),
        );

        final paid =
            _toDouble(
          item['amount_paid'],
        );

        final rawBalance =
            total - paid;

        final balance =
            rawBalance < 0
                ? 0.0
                : _roundMoney(
                    rawBalance,
                  );

        item['total_fee'] =
            total;

        item['balance'] =
            balance;

        if (paid <= 0.005) {
          item['fee_status'] =
              'Unpaid';
        } else if (balance > 0.005) {
          item['fee_status'] =
              'Partial';
        } else {
          item['fee_status'] =
              'Paid';
        }

        return item;
      },
    ).toList();
  }

  // =====================================================
  // MONTHLY SUMMARY
  // =====================================================

  Future<Map<String, double>>
      getMonthlySummary({
    required int classId,
    int? sectionId,
    required int year,
    required int month,
  }) async {
    final rows =
        await getMonthlyFeeRecords(
      classId: classId,
      sectionId: sectionId,
      year: year,
      month: month,
    );

    double totalGross = 0;
    double totalDiscount = 0;
    double totalOther = 0;
    double totalFee = 0;
    double totalPaid = 0;
    double totalBalance = 0;

    for (final row in rows) {
      totalGross +=
          _toDouble(
        row['monthly_fee'],
      );

      totalDiscount +=
          _toDouble(
        row['discount_amount'],
      );

      totalOther +=
          _toDouble(
        row['other_charges'],
      );

      totalFee +=
          _toDouble(
        row['total_fee'],
      );

      totalPaid +=
          _toDouble(
        row['amount_paid'],
      );

      totalBalance +=
          _toDouble(
        row['balance'],
      );
    }

    return {
      'total_gross':
          _roundMoney(
        totalGross,
      ),
      'total_discount':
          _roundMoney(
        totalDiscount,
      ),
      'total_other':
          _roundMoney(
        totalOther,
      ),
      'total_fee':
          _roundMoney(
        totalFee,
      ),
      'total_paid':
          _roundMoney(
        totalPaid,
      ),
      'total_balance':
          _roundMoney(
        totalBalance,
      ),
    };
  }

  // =====================================================
  // RECEIPT DETAILS
  // =====================================================

  Future<Map<String, Object?>?>
      getReceiptDetails(
    int paymentId,
  ) async {
    await initialize();

    final db =
        await _appDatabase.database;

    final rows =
        await db.rawQuery(
      '''
      SELECT
        fp.id AS payment_id,
        fp.receipt_no,
        fp.amount AS payment_amount,
        fp.payment_date,
        fp.payment_method,
        fp.reference_no,
        fp.notes AS payment_notes,

        fc.id AS charge_id,
        fc.fee_month,
        fc.monthly_fee,
        fc.discount_percentage,
        fc.discount_amount,
        fc.other_charges,
        fc.class_name,
        fc.section_name,

        s.id AS student_id,
        s.admission_no,
        s.roll_no,
        s.student_name,
        s.student_first_name,
        s.student_last_name,
        s.father_name,
        s.father_first_name,
        s.father_last_name,

        sch.school_name,
        sch.address AS school_address,
        sch.phone AS school_phone,
        sch.email AS school_email,
        sch.logo_base64 AS school_logo

      FROM fee_payments fp

      INNER JOIN student_fee_charges fc
        ON fc.id = fp.charge_id

      INNER JOIN students s
        ON s.id = fp.student_id

      INNER JOIN schools sch
        ON sch.id = fp.school_id

      WHERE fp.id = ?
      AND fp.deleted_at IS NULL
      AND fc.deleted_at IS NULL

      LIMIT 1
      ''',
      [
        paymentId,
      ],
    );

    if (rows.isEmpty) {
      return null;
    }

    final result =
        Map<String, Object?>.from(
      rows.first,
    );

    final chargeId =
        _toInt(
      result['charge_id'],
    );

    if (chargeId != null) {
      final payments =
          await db.rawQuery(
        '''
        SELECT
          COALESCE(
            SUM(amount),
            0
          ) AS total

        FROM fee_payments

        WHERE charge_id = ?
        AND deleted_at IS NULL
        ''',
        [
          chargeId,
        ],
      );

      final totalFee =
          _roundMoney(
        _toDouble(
              result['monthly_fee'],
            ) -
            _toDouble(
              result['discount_amount'],
            ) +
            _toDouble(
              result['other_charges'],
            ),
      );

      final totalPaid =
          _toDouble(
        payments.first['total'],
      );

      final rawBalance =
          totalFee - totalPaid;

      result['total_fee'] =
          totalFee;

      result['total_paid'] =
          _roundMoney(
        totalPaid,
      );

      result['balance'] =
          rawBalance < 0
              ? 0.0
              : _roundMoney(
                  rawBalance,
                );
    }

    return result;
  }

  // =====================================================
  // HELPERS
  // =====================================================

  double _calculateDiscountAmount({
    required double monthlyFee,
    required double percentage,
  }) {
    return _roundMoney(
      monthlyFee *
          percentage /
          100,
    );
  }

  double _roundMoney(
    double value,
  ) {
    return double.parse(
      value.toStringAsFixed(
        2,
      ),
    );
  }

  String _monthKey(
    int year,
    int month,
  ) {
    return '$year-'
        '${month.toString().padLeft(2, '0')}';
  }

  String _dateOnly(
    DateTime date,
  ) {
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  String _createReceiptNumber() {
    final now =
        DateTime.now();

    final date =
        '${now.year}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}';

    final time =
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}'
        '${now.second.toString().padLeft(2, '0')}';

    final shortId =
        _uuid
            .v4()
            .replaceAll(
              '-',
              '',
            )
            .substring(
              0,
              6,
            )
            .toUpperCase();

    return 'FEE-$date-$time-$shortId';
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

  double _toDouble(
    Object? value,
  ) {
    if (value is double) {
      return value;
    }

    if (value is int) {
      return value.toDouble();
    }

    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(
          value?.toString() ?? '',
        ) ??
        0;
  }
}