import 'dart:math' as math;

import '../database/app_database.dart';
import 'fee_service.dart';
import 'transport_fee_service.dart';

class FeeSlipMonth {
  const FeeSlipMonth(this.month, {this.tuitionPaid, this.tuitionDue,
    this.transportPaid, this.transportDue});

  final DateTime month;
  // Null indicates that this ledger has no charge for the month.
  final int? tuitionPaid;
  final int? tuitionDue;
  final int? transportPaid;
  final int? transportDue;
}

class FeeSlip {
  const FeeSlip({
    required this.school,
    required this.student,
    required this.issuedOn,
    required this.months,
    required this.arrears,
  });

  final Map<String, Object?> school;
  final Map<String, Object?> student;
  final DateTime issuedOn;
  final List<FeeSlipMonth> months;
  final List<FeeSlipMonth> arrears;

  int get tuitionPaid => _sum(months, (row) => row.tuitionPaid);
  int get transportPaid => _sum(months, (row) => row.transportPaid);
  int get tuitionDue => _sum(months, (row) => row.tuitionDue);
  int get transportDue => _sum(months, (row) => row.transportDue);
  int get overdueTuition => _sum(arrears, (row) => row.tuitionDue);
  int get overdueTransport => _sum(arrears, (row) => row.transportDue);
  int get totalDue => tuitionDue + transportDue + overdueTuition + overdueTransport;

  static int _sum(List<FeeSlipMonth> rows, int? Function(FeeSlipMonth) value) =>
      rows.fold(0, (total, row) => total + (value(row) ?? 0));
}

class FeeSlipService {
  FeeSlipService(this.database);

  final AppDatabase database;

  Future<FeeSlip> load({required int studentId, required DateTime through}) async {
    final schoolId = await database.getSchoolId();
    if (schoolId == null) throw StateError('Set up the school first.');

    await database.inScope(() => FeeService.instance.initialize());
    final db = await database.database;
    await TransportFeeService(db, schoolId).initialize();

    final issuedOn = DateTime.now();
    final lastMonth = DateTime(through.year, through.month);
    final firstMonth = DateTime(through.year, through.month - 11);
    final cutoff = TransportFeeService.monthKey(lastMonth);

    return db.transaction((tx) async {
      final school = (await tx.query('schools',
          where: 'id = ? AND deleted_at IS NULL', whereArgs: [schoolId])).single;
      final students = await tx.query('students',
          where: 'id = ? AND school_id = ? AND deleted_at IS NULL',
          whereArgs: [studentId, schoolId]);
      if (students.isEmpty) throw StateError('Student was not found in this school.');

      final tuitionRows = await tx.rawQuery('''
        SELECT c.fee_month, c.monthly_fee - c.discount_amount + c.other_charges AS billed,
          COALESCE((
            SELECT SUM(p.amount) FROM fee_payments p
            WHERE p.charge_id = c.id AND p.school_id = c.school_id
              AND p.student_id = c.student_id AND p.deleted_at IS NULL
          ), 0) AS paid
        FROM student_fee_charges c
        WHERE c.school_id = ? AND c.student_id = ? AND c.fee_month <= ?
          AND c.deleted_at IS NULL
      ''', [schoolId, studentId, cutoff]);

      final transportRows = await tx.rawQuery('''
        SELECT c.fee_month, c.amount_paisa AS billed,
          COALESCE((
            SELECT SUM(p.amount_paisa) FROM transport_payments p
            WHERE p.charge_id = c.id AND p.school_id = c.school_id
          ), 0) AS paid
        FROM transport_charges c
        WHERE c.school_id = ? AND c.student_id = ? AND c.fee_month <= ?
      ''', [schoolId, studentId, cutoff]);

      final tuition = {
        for (final row in tuitionRows)
          row['fee_month'] as String: _amounts(
            _toPaisa(row['billed'] as num), _toPaisa(row['paid'] as num),
          ),
      };
      final transport = {
        for (final row in transportRows)
          row['fee_month'] as String: _amounts(
            row['billed'] as int, row['paid'] as int,
          ),
      };

      FeeSlipMonth forMonth(DateTime month) {
        final key = TransportFeeService.monthKey(month);
        return FeeSlipMonth(month, tuitionPaid: tuition[key]?.paid,
          tuitionDue: tuition[key]?.due, transportPaid: transport[key]?.paid,
          transportDue: transport[key]?.due);
      }

      final arrearsKeys = {...tuition.keys, ...transport.keys}
          .where((key) => key.compareTo(TransportFeeService.monthKey(firstMonth)) < 0 &&
              ((tuition[key]?.due ?? 0) > 0 || (transport[key]?.due ?? 0) > 0))
          .toList()
        ..sort();

      return FeeSlip(
        school: school,
        student: students.single,
        issuedOn: issuedOn,
        months: [
          for (var index = 0; index < 12; index++)
            forMonth(DateTime(firstMonth.year, firstMonth.month + index)),
        ],
        arrears: [
          for (final key in arrearsKeys) forMonth(DateTime.parse('$key-01')),
        ],
      );
    });
  }

  static int _toPaisa(num rupees) =>
      (double.parse(rupees.toStringAsFixed(2)) * 100).round();

  static ({int paid, int due}) _amounts(int billed, int paid) =>
      (paid: paid, due: math.max(0, billed - paid));
}
