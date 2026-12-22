import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:school_management/database/app_database.dart';
import 'package:school_management/services/demo_data_service.dart';
import 'package:school_management/widgets/adaptive_row.dart';
import 'package:school_management/features/teachers/teachers_page.dart';
import 'package:school_management/features/students/students_page.dart';
import 'package:school_management/features/fees/fees_page.dart';
import 'package:school_management/features/transport/transport_page.dart';
import 'package:school_management/features/reports/reports_page.dart';

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.path);
  final String path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  const approvedSchoolId = 'dc802520-a9e2-428f-941a-09812675ba82';
  setUpAll(() async {
    directory=await Directory.systemTemp.createTemp('school_demo_test_');
    PathProviderPlatform.instance=_TestPaths(directory.path);
    await AppDatabase.instance.createInitialSchool(existingSchoolSyncId: approvedSchoolId,
      schoolName:'Example Academy',academicYear:'2026-2027',
      address:'',phone:'',email:'',adminName:'Test',username:'demo',password:'test-only');
    final db = await AppDatabase.instance.database;
    final schoolId = await AppDatabase.instance.getSchoolId();
    await expectLater(DemoDataService.seed(), throwsStateError);
    await expectLater(
      DemoDataService.seed(approvedSchoolId: '439d67e2-85d8-4bd5-97c3-553b877db55f'),
      throwsStateError,
    );
    final stamp = DateTime.now().toIso8601String();
    final oldId = await db.insert('school_classes', {
      'sync_id':'test-deleted-class', 'school_id':schoolId, 'class_name':'Grade 3',
      'created_at':stamp, 'updated_at':stamp, 'sync_status':'synced',
    });
    await expectLater(
      DemoDataService.seed(approvedSchoolId: approvedSchoolId),
      throwsA(isA<StateError>().having((e) => e.message, 'message', contains('existing record'))),
    );
    await db.update('school_classes', {'deleted_at':stamp}, where:'id=?', whereArgs:[oldId]);
    await DemoDataService.seed(approvedSchoolId: approvedSchoolId);
  });
  tearDownAll(() async {
    await (await AppDatabase.instance.database).close();
    await directory.delete(recursive:true);
  });

  test('a named demo school can still install sample data', () {
    expect(DemoDataService.canInstall({'school_name': 'Sample Academy'}), isTrue);
  });

  test('demo data is scoped, internally linked and idempotence guarded', () async {
    final db=await AppDatabase.instance.database;
    Future<int> count(String table)async=>(await db.rawQuery('SELECT COUNT(*) AS n FROM $table')).single['n'] as int;
    expect(await count('students'),30);
    expect(await count('teachers'),4);
    expect(await count('school_classes'),4);
    expect((await db.rawQuery('SELECT COUNT(*) AS n FROM school_classes WHERE deleted_at IS NULL')).single['n'],3);
    expect((await db.rawQuery("SELECT COUNT(*) AS n FROM school_classes WHERE sync_id='test-deleted-class' AND deleted_at IS NOT NULL")).single['n'],1);
    expect((await db.rawQuery('SELECT COUNT(*) AS n FROM students s LEFT JOIN school_classes c ON c.school_id=s.school_id AND c.class_name=s.class_name AND c.deleted_at IS NULL WHERE c.id IS NULL')).single['n'],0);
    expect(await count('student_fee_charges'),180);
    expect(await count('transport_charges'),90);
    expect(await count('exam_schedules'),24);
    expect(await count('exam_marks'),240);
    expect(await count('student_attendance'),greaterThan(2500));
    expect((await db.rawQuery('SELECT COUNT(DISTINCT fee_month) AS n FROM student_fee_charges')).single['n'],6);
    expect((await db.rawQuery('SELECT COUNT(DISTINCT fee_month) AS n FROM transport_charges')).single['n'],6);
    expect((await db.rawQuery('SELECT COUNT(*) AS n FROM transport_charges c WHERE (SELECT COALESCE(SUM(amount_paisa),0) FROM transport_payments p WHERE p.charge_id=c.id) > c.amount_paisa')).single['n'],0);
    expect(await count('sync_queue'),1); // only initial school setup, no fictional rows queued
    await expectLater(
      DemoDataService.seed(approvedSchoolId: approvedSchoolId),
      throwsA(isA<StateError>().having((e) => e.message, 'message', contains('already installed'))),
    );
    expect(await count('students'),30);
  });

  for(final width in [320.0,390.0,1280.0]){
    testWidgets('adaptive row fits ${width.toInt()} logical pixels',(tester)async{
      await tester.binding.setSurfaceSize(Size(width,900));
      addTearDown(()=>tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(home:Scaffold(body:Padding(padding:const EdgeInsets.all(16),child:AdaptiveRow(
        children:[
          const Expanded(child:Text('Manage admissions and parent records')),
          FilledButton(onPressed:(){},child:const Text('Add student')),
          FilledButton(onPressed:(){},child:const Text('Generate monthly fees')),
        ],
      )))));
      await tester.pump();
      expect(tester.takeException(),isNull);
      final a=tester.getRect(find.text('Manage admissions and parent records'));
      final b=tester.getRect(find.text('Add student'));
      if(width<620){expect(b.top,greaterThan(a.bottom));}
      else {expect(b.left,greaterThan(a.left));}
    });
  }

  for(final size in [const Size(390,844), const Size(1280,900)]){
    for(final entry in <(String,Widget)>[
      ('Students', const StudentsPage()),('Teachers',const TeachersPage()),
      ('Tuition',const FeesPage()),('Transport',const TransportPage()),('Reports',const ReportsPage()),
    ]){
      testWidgets('${entry.$1} renders at ${size.width.toInt()}',(tester)async{
        await tester.binding.setSurfaceSize(size);
        addTearDown(()=>tester.binding.setSurfaceSize(null));
        await tester.runAsync(() async {
          await tester.pumpWidget(MaterialApp(home:Scaffold(body:entry.$2)));
          // Allow real SQLite I/O to complete before checking render layout.
          await Future<void>.delayed(const Duration(milliseconds:500));
          await tester.pump();
          await Future<void>.delayed(const Duration(milliseconds:500));
        });
        await tester.pump();
        expect(tester.takeException(),isNull);
        if(entry.$1=='Students'||entry.$1=='Teachers'){
          final action=find.text(entry.$1=='Students'?'Add Student':'Add Teacher');
          expect(action,findsOneWidget);
          await tester.tap(action);
          await tester.runAsync(()async{
            await tester.pump();
            await Future<void>.delayed(const Duration(milliseconds:300));
          });
          await tester.pumpAndSettle();
          expect(tester.takeException(),isNull);
          expect(find.byType(AlertDialog),findsOneWidget);
          expect(find.byType(TextFormField),findsWidgets);
        }
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
