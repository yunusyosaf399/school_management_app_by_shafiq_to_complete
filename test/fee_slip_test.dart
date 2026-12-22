import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:school_management/database/app_database.dart';
import 'package:school_management/services/fee_service.dart';
import 'package:school_management/services/fee_slip_pdf.dart';
import 'package:school_management/services/fee_slip_service.dart';
import 'package:school_management/services/transport_fee_service.dart';

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('monthly fee slip keeps twelve months and only unpaid older charges', () async {
    final directory = await Directory.systemTemp.createTemp('school_fee_slip_');
    final originalPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPaths(directory.path);
    addTearDown(() async {
      PathProviderPlatform.instance = originalPaths;
      await directory.delete(recursive: true);
    });

    final workspace = AppDatabase.instance;
    final db = await workspace.database;
    addTearDown(db.close);
    await workspace.createInitialSchool(
      schoolName: 'Sample Academy', academicYear: '2025-2026', address: 'School Road',
      phone: '01234', email: 'office@example.org', adminName: 'Test',
      username: 'test', password: 'test-only',
    );
    final schoolId = (await workspace.getSchoolId())!;
    const stamp = '2026-01-20T08:00:00Z';
    final studentId = await db.insert('students', {
      'school_id': schoolId, 'sync_id': 'student', 'admission_no': 'A001',
      'student_name': 'Sample Student', 'father_name': 'Sample Guardian',
      'class_name': 'Grade 4', 'section': 'A', 'created_at': stamp, 'updated_at': stamp,
    });
    await FeeService.instance.initialize();
    await TransportFeeService(db, schoolId).initialize();

    Future<int> tuition(String month, double price, {double discount = 0,
        double extras = 0, bool deleted = false, int? school}) =>
        db.insert('student_fee_charges', {
          'sync_id': 'tuition-$month', 'school_id': school ?? schoolId, 'student_id': studentId,
          'class_id': 1, 'class_name': 'Grade 4', 'fee_month': month,
          'monthly_fee': price, 'discount_amount': discount, 'other_charges': extras,
          'created_at': stamp, 'updated_at': stamp, if (deleted) 'deleted_at': stamp,
        });

    var receiptSequence = 0;
    Future<void> tuitionPayment(int charge, double paid, {bool deleted = false, int? school}) async {
      final receipt = 'receipt-${++receiptSequence}';
      await db.insert('fee_payments', {
        'school_id': school ?? schoolId, 'student_id': studentId, 'charge_id': charge,
        'receipt_no': receipt, 'sync_id': receipt, 'amount': paid, 'payment_date': '2026-01-20',
        'created_at': stamp, 'updated_at': stamp, if (deleted) 'deleted_at': stamp,
      });
    }

    Future<void> transport(String month, int billed, int paid) async {
      final charge = await db.insert('transport_charges', {
        'school_id': schoolId, 'student_id': studentId, 'fee_month': month,
        'student_name': 'Sample Student', 'admission_no': 'A001', 'route': 'Route A',
        'amount_paisa': billed,
      });
      await db.insert('transport_payments', {
        'receipt_no': 'transport-$month', 'charge_id': charge, 'school_id': schoolId,
        'paid_at': stamp, 'method': 'Cash', 'amount_paisa': paid,
      });
    }

    final current = await tuition('2026-01', 1200, discount: 200, extras: 75.25);
    await tuitionPayment(current, 200);
    await tuitionPayment(current, 400.15);
    await tuitionPayment(current, 300, deleted: true);
    await tuitionPayment(current, 300, school: schoolId + 1);
    await transport('2026-01', 20000, 5000);

    await tuitionPayment(await tuition('2025-02', 300), 300);
    await tuitionPayment(await tuition('2025-01', 500), 100);
    await transport('2025-01', 10000, 2000);
    await tuitionPayment(await tuition('2024-12', 250), 250);
    await tuition('2025-12', 50);
    await tuitionPayment(await tuition('2025-11', 10), 30);
    await tuition('2026-02', 9999);
    await tuition('2025-05', 9999, deleted: true);
    await tuition('2025-06', 9999, school: schoolId + 1);

    final service = FeeSlipService(workspace);
    final slip = await service.load(studentId: studentId, through: DateTime(2026, 1));
    expect(slip.months, hasLength(12));
    expect(slip.months.first.month, DateTime(2025, 2));
    expect(slip.months.last.month, DateTime(2026, 1));
    expect(slip.months.first.tuitionPaid, 30000);
    expect(slip.months.first.tuitionDue, 0);
    expect(slip.months[3].tuitionDue, isNull);
    expect(slip.months[4].tuitionDue, isNull);
    expect(slip.months.last.tuitionPaid, 60015);
    expect(slip.months.last.tuitionDue, 47510);
    expect(slip.months.last.transportPaid, 5000);
    expect(slip.months.last.transportDue, 15000);
    expect(slip.arrears.map((row) => row.month), [DateTime(2025, 1)]);
    expect(slip.overdueTuition, 40000);
    expect(slip.overdueTransport, 8000);
    expect(slip.totalDue, 115510);
    expect(latin1.decode(await FeeSlipPdf.build(slip)), startsWith('%PDF-'));
    await expectLater(service.load(studentId: studentId + 1, through: DateTime(2026, 1)),
        throwsStateError);
  });

  test('fee slip prints a long list of earlier unpaid charges across pages', () async {
    final slip = FeeSlip(
      school: const {'school_name': 'Example Academy'},
      student: const {'student_name': 'Example Student', 'admission_no': 'A002'},
      issuedOn: DateTime(2026, 1, 21),
      months: [for (var index = 0; index < 12; index++) FeeSlipMonth(DateTime(2025, 2 + index))],
      arrears: [for (var index = 0; index < 60; index++)
        FeeSlipMonth(DateTime(2020, 1 + index), tuitionDue: 30500, transportDue: 9000)],
    );
    final pdf = latin1.decode(await FeeSlipPdf.build(slip));
    expect(RegExp(r'/Type\s*/Page\b').allMatches(pdf).length, greaterThan(1));
  });
}
