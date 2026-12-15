import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';

/// Local ledger, independent of tuition fees. All money is stored in paisa.
class TransportFeeService {
  TransportFeeService(this.db, this.schoolId);
  final Database db;
  final int schoolId;

  static Future<TransportFeeService> open() async {
    final school = await AppDatabase.instance.getSchoolId();
    if (school == null) throw StateError('Set up the school first.');
    final service = TransportFeeService(await AppDatabase.instance.database, school);
    await service.initialize();
    return service;
  }

  static int? parseMoney(String value) {
    final s = value.trim();
    if (!RegExp(r'^\d{1,8}(\.\d{1,2})?$').hasMatch(s)) return null;
    final parts = s.split('.');
    return int.parse(parts.first) * 100 +
        (parts.length == 2 ? int.parse(parts[1].padRight(2, '0')) : 0);
  }

  static String monthKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';

  Future<void> initialize() async {
    await db.transaction((tx) async {
      await tx.execute('''
        CREATE TABLE IF NOT EXISTS transport_enrollments (
          school_id INTEGER NOT NULL,
          student_id INTEGER NOT NULL,
          route TEXT NOT NULL,
          monthly_paisa INTEGER NOT NULL CHECK(monthly_paisa > 0),
          active INTEGER NOT NULL CHECK(active IN (0,1)),
          PRIMARY KEY(school_id, student_id)
        )
      ''');
      await tx.execute('''
        CREATE TABLE IF NOT EXISTS transport_charges (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          school_id INTEGER NOT NULL,
          student_id INTEGER NOT NULL,
          fee_month TEXT NOT NULL,
          student_name TEXT NOT NULL,
          admission_no TEXT NOT NULL,
          route TEXT NOT NULL,
          amount_paisa INTEGER NOT NULL CHECK(amount_paisa > 0),
          UNIQUE(school_id, student_id, fee_month)
        )
      ''');
      await tx.execute('''
        CREATE TABLE IF NOT EXISTS transport_payments (
          receipt_no TEXT PRIMARY KEY,
          school_id INTEGER NOT NULL,
          charge_id INTEGER NOT NULL,
          amount_paisa INTEGER NOT NULL CHECK(amount_paisa > 0),
          paid_at TEXT NOT NULL,
          method TEXT NOT NULL CHECK(method IN ('Cash','Bank transfer','Other')),
          reference TEXT NOT NULL DEFAULT ''
        )
      ''');
      await tx.execute('CREATE INDEX IF NOT EXISTS idx_transport_month ON transport_charges(school_id, fee_month)');
      await tx.execute('CREATE INDEX IF NOT EXISTS idx_transport_payment ON transport_payments(school_id, charge_id)');
    });
  }

  Future<List<Map<String, Object?>>> students() => db.rawQuery('''
    SELECT s.id, s.student_name, s.admission_no, s.class_name, s.section,
           e.route, e.monthly_paisa, COALESCE(e.active,0) AS active
    FROM students s LEFT JOIN transport_enrollments e
      ON e.student_id=s.id AND e.school_id=s.school_id
    WHERE s.school_id=? AND s.deleted_at IS NULL AND s.status='active'
    ORDER BY s.student_name COLLATE NOCASE
  ''', [schoolId]);

  Future<void> enroll(int studentId, String route, int paisa, bool active) async {
    if (route.trim().isEmpty || paisa <= 0 || paisa > 9999999999) {
      throw ArgumentError('Enter a route and a valid positive monthly fee.');
    }
    await db.transaction((tx) async {
      final rows = await tx.query('students', columns: ['id'],
          where: "id=? AND school_id=? AND deleted_at IS NULL AND status='active'",
          whereArgs: [studentId, schoolId]);
      if (rows.isEmpty) throw StateError('Student is not active in this school.');
      await tx.insert('transport_enrollments', {
        'school_id': schoolId, 'student_id': studentId, 'route': route.trim(),
        'monthly_paisa': paisa, 'active': active ? 1 : 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  /// Explicitly generates this month's charges from current active assignments.
  /// Already generated charges are immutable, even when rates change.
  Future<int> generate(DateTime month) async {
    final key = monthKey(month);
    if (key != monthKey(DateTime.now())) {
      throw ArgumentError('Generate charges for the current month only.');
    }
    return db.transaction((tx) async {
      await tx.rawInsert('''
        INSERT OR IGNORE INTO transport_charges
          (school_id,student_id,fee_month,student_name,admission_no,route,amount_paisa)
        SELECT e.school_id,e.student_id,?,s.student_name,s.admission_no,e.route,e.monthly_paisa
        FROM transport_enrollments e JOIN students s
          ON s.id=e.student_id AND s.school_id=e.school_id
        WHERE e.school_id=? AND e.active=1 AND s.deleted_at IS NULL AND s.status='active'
      ''', [key, schoolId]);
      final result = await tx.rawQuery('SELECT changes() AS n');
      return result.single['n'] as int;
    });
  }

  Future<List<Map<String, Object?>>> charges(DateTime month) => db.rawQuery('''
    SELECT c.*, COALESCE(SUM(p.amount_paisa),0) AS paid_paisa
    FROM transport_charges c LEFT JOIN transport_payments p
      ON p.charge_id=c.id AND p.school_id=c.school_id
    WHERE c.school_id=? AND c.fee_month=?
    GROUP BY c.id ORDER BY c.student_name COLLATE NOCASE
  ''', [schoolId, monthKey(month)]);

  Future<List<Map<String, Object?>>> history(int chargeId) => db.query(
    'transport_payments', where: 'school_id=? AND charge_id=?',
    whereArgs: [schoolId, chargeId], orderBy: 'paid_at DESC, receipt_no DESC');

  /// Transaction serializes the balance check and insertion.
  Future<String> collect(int chargeId, int paisa, String method, String reference) async {
    if (paisa <= 0) throw ArgumentError('Payment must be positive.');
    if (!['Cash','Bank transfer','Other'].contains(method)) {
      throw ArgumentError('Invalid payment method.');
    }
    return db.transaction((tx) async {
      final rows = await tx.rawQuery('''
        SELECT c.amount_paisa - COALESCE(SUM(p.amount_paisa),0) AS balance
        FROM transport_charges c LEFT JOIN transport_payments p
          ON p.charge_id=c.id AND p.school_id=c.school_id
        WHERE c.school_id=? AND c.id=? GROUP BY c.id
      ''', [schoolId, chargeId]);
      if (rows.isEmpty) throw StateError('Charge not found.');
      if (paisa > (rows.single['balance'] as int)) {
        throw ArgumentError('Payment exceeds outstanding balance.');
      }
      final receipt = 'TR-${const Uuid().v4()}';
      await tx.insert('transport_payments', {
        'receipt_no': receipt, 'school_id': schoolId, 'charge_id': chargeId,
        'amount_paisa': paisa, 'paid_at': DateTime.now().toUtc().toIso8601String(),
        'method': method, 'reference': reference.trim(),
      });
      return receipt;
    });
  }
}
