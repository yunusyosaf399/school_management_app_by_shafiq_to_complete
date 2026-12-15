import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:school_management/services/transport_fee_service.dart';

void main() {
  late Database db;
  late TransportFeeService service;
  final month = DateTime.now();

  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('''
      CREATE TABLE students (
        id INTEGER PRIMARY KEY, school_id INTEGER, student_name TEXT,
        admission_no TEXT, class_name TEXT, section TEXT, status TEXT, deleted_at TEXT
      )
    ''');
    for (final id in [1,2,3]) {
      await db.insert('students', {
        'id': id, 'school_id': id == 3 ? 2 : 1,
        'student_name': 'Student $id', 'admission_no': 'A$id',
        'class_name': 'Grade 1', 'status': 'active'
      });
    }
    service = TransportFeeService(db, 1);
    await service.initialize();
  });
  tearDown(() async { await db.close(); });

  test('money parsing is exact and rejects invalid amounts', () {
    expect(TransportFeeService.parseMoney('1250.25'), 125025);
    expect(TransportFeeService.parseMoney('0.01'), 1);
    expect(TransportFeeService.parseMoney('-1'), isNull);
    expect(TransportFeeService.parseMoney('1.001'), isNull);
    expect(TransportFeeService.parseMoney('NaN'), isNull);
  });

  test('generation is idempotent and only bills active transport students', () async {
    await service.enroll(1, 'Route A', 200000, true);
    await service.enroll(2, 'Route B', 150000, false);
    await expectLater(service.enroll(3, 'Other school', 100, true), throwsStateError);
    expect(await service.generate(month), 1);
    expect(await service.generate(month), 0);
    await service.enroll(1, 'Changed route', 250000, true);
    expect(await service.generate(month), 0);
    final rows = await service.charges(month);
    expect(rows.single['amount_paisa'], 200000);
    expect(rows.single['route'], 'Route A');
    await expectLater(service.generate(DateTime(month.year, month.month-1)), throwsArgumentError);
  });

  test('partial and full payments update balance; overpayment is rejected', () async {
    await service.enroll(1, 'Route A', 200000, true);
    await service.generate(month);
    final id = (await service.charges(month)).single['id'] as int;
    final first = await service.collect(id, 50000, 'Cash', '');
    await expectLater(service.collect(id, 150001, 'Cash', ''), throwsArgumentError);
    final second = await service.collect(id, 150000, 'Bank transfer', 'REF');
    expect(first, isNot(second));
    expect((await service.charges(month)).single['paid_paisa'], 200000);
    expect((await service.history(id)).length, 2);
    await expectLater(service.collect(id, 1, 'Cash', ''), throwsArgumentError);
    final otherSchool = TransportFeeService(db, 2);
    expect(await otherSchool.charges(month), isEmpty);
    expect(await otherSchool.history(id), isEmpty);
    await expectLater(otherSchool.collect(id, 1, 'Cash', ''), throwsStateError);
  });
}
