import 'package:uuid/uuid.dart';

import '../database/app_database.dart';
import 'fee_service.dart';
import 'transport_fee_service.dart';

/// Explicitly opt-in, local-only sample data. No records are queued for upload.
class DemoDataService {
  static bool isDemoSchool(String name) =>
      RegExp(r'(^|\s)(demo|test|sample|training)(\s|$)', caseSensitive: false).hasMatch(name.trim());

  static Future<void> seed() async {
    final app = AppDatabase.instance;
    final school = await app.getSchoolForSync();
    if (school == null || !isDemoSchool(school['school_name'].toString())) {
      throw StateError('Only a school named Demo, Test, Sample or Training can receive sample data.');
    }
    final schoolId = school['id'] as int;
    final db = await app.database;
    await FeeService.instance.initialize();
    await (await TransportFeeService.open()).initialize();

    final now = DateTime.now();
    final stamp = now.toUtc().toIso8601String();
    const uuid = Uuid();
    Map<String, Object?> timestamps() => {'sync_id': uuid.v4(), 'created_at': stamp, 'updated_at': stamp};
    Map<String, Object?> synced() => {...timestamps(), 'sync_status': 'synced'};
    String date(DateTime d) => d.toIso8601String().substring(0, 10);

    await db.transaction((tx) async {
      final marked = await tx.query('app_settings', where: 'setting_key=?', whereArgs: ['demo_seed_v1']);
      if (marked.isNotEmpty) throw StateError('Sample data is already installed.');
      for (final table in ['students','teachers','school_classes','subjects','student_attendance','student_fee_charges','transport_charges']) {
        final rows = await tx.rawQuery('SELECT COUNT(*) AS n FROM $table WHERE school_id=?', [schoolId]);
        if ((rows.single['n'] as num) > 0) throw StateError('Demo data requires an empty school. Existing records are preserved.');
      }

      final classIds = <int>[];
      final sectionIds = <int>[];
      final subjectIds = <int>[];
      final teacherIds = <int>[];
      const subjects = ['English', 'Mathematics', 'Science', 'Urdu'];
      for (var c = 0; c < 3; c++) {
        final classId = await tx.insert('school_classes', {...synced(), 'school_id': schoolId, 'class_name': 'Grade ${c+3}', 'sort_order': c+3});
        classIds.add(classId);
        sectionIds.add(await tx.insert('class_sections', {...synced(), 'class_id': classId, 'section_name': 'A'}));
        await tx.insert('fee_structures', {...timestamps(), 'school_id': schoolId, 'class_id': classId,
          'monthly_fee': 2500.0 + c*500, 'default_discount_percentage': 0.0,
          'effective_from': date(DateTime(now.year, now.month-5, 1)), 'is_active': 1});
      }
      for (var s = 0; s < subjects.length; s++) {
        final subjectId = await tx.insert('subjects', {...synced(), 'school_id': schoolId,
          'subject_name': subjects[s], 'subject_code': 'DEMO-S${s+1}', 'is_active': 1});
        subjectIds.add(subjectId);
        final teacherId = await tx.insert('teachers', {...synced(), 'school_id': schoolId,
          'employee_no': 'DEMO-T${s+1}', 'first_name': 'Demo Teacher', 'last_name': '${s+1}',
          'qualification': 'Sample qualification', 'main_subject': subjects[s], 'monthly_salary': 35000.0 + 3000*s,
          'joining_date': date(DateTime(now.year, now.month-5, 1)), 'status': 'active'});
        teacherIds.add(teacherId);
        for (var c = 0; c < classIds.length; c++) {
          await tx.insert('class_subject_assignments', {...synced(), 'class_id': classIds[c], 'subject_id': subjectId});
          await tx.insert('teaching_assignments', {...synced(), 'teacher_id': teacherId, 'subject_id': subjectId,
            'class_id': classIds[c], 'section_id': sectionIds[c]});
        }
      }
      for (var c = 0; c < classIds.length; c++) {
        await tx.insert('class_teacher_assignments', {...synced(), 'teacher_id': teacherIds[c],
          'class_id': classIds[c], 'section_id': sectionIds[c], 'is_class_teacher': 1});
      }
      for (var i = 0; i < 30; i++) {
        final c = i ~/ 10;
        final name = 'Demo Student ${(i+1).toString().padLeft(2, '0')}';
        final admission = 'DEMO-A${(i+1).toString().padLeft(3,'0')}';
        final studentId = await tx.insert('students', {...synced(), 'school_id': schoolId,
          'admission_no': admission, 'roll_no': '${i%10+1}',
          'student_first_name': 'Demo Student', 'student_last_name': '${i+1}',
          'student_name': name, 'father_first_name': 'Demo Parent', 'father_name': 'Demo Parent ${i+1}',
          'class_name': 'Grade ${c+3}', 'section': 'A', 'status': 'active',
          'admission_date': date(DateTime(now.year, now.month-5, 1))});
        final usesTransport = i % 2 == 0;
        final transport = 120000 + c*20000;
        final route = 'Demo Route ${c+1}';
        if (usesTransport) await tx.insert('transport_enrollments', {'school_id': schoolId,'student_id':studentId,
          'route':route,'monthly_paisa':transport,'active':1});
        for (var m = 0; m < 6; m++) {
          final month = DateTime(now.year, now.month-5+m, 1);
          final key = TransportFeeService.monthKey(month);
          final paymentDay = DateTime(month.year,month.month, now.year == month.year && now.month == month.month && now.day < 5 ? now.day : 5);
          final amount = 2500.0+c*500;
          final paidFraction = (i+m)%7 == 0 ? 0.0 : (i+m)%5 == 0 ? 0.5 : 1.0;
          final charge = await tx.insert('student_fee_charges', {...timestamps(), 'school_id':schoolId,
            'student_id':studentId,'class_id':classIds[c],'class_name':'Grade ${c+3}','section_name':'A',
            'fee_month':key,'monthly_fee':amount,'notes':'Synthetic demo record'});
          if (paidFraction > 0) await tx.insert('fee_payments', {...timestamps(), 'school_id':schoolId,
            'charge_id':charge,'student_id':studentId,'receipt_no':'DEMO-F-${uuid.v4()}','amount':amount*paidFraction,
            'payment_date':date(paymentDay),'payment_method':'cash','notes':'Synthetic demo payment'});
          if (usesTransport) {
            final tr = await tx.insert('transport_charges', {'school_id':schoolId,'student_id':studentId,
              'fee_month':key,'student_name':name,'admission_no':admission,'route':route,'amount_paisa':transport});
            if (paidFraction > 0) await tx.insert('transport_payments', {'school_id':schoolId,'charge_id':tr,
              'receipt_no':'DEMO-TR-${uuid.v4()}','amount_paisa':(transport*paidFraction).round(),
              'paid_at':paymentDay.toUtc().toIso8601String(),'method':'Cash','reference':'Synthetic demo payment'});
          }
          final days = DateTime(month.year, month.month+1, 0).day;
          for (var day=1;day<=days;day++) {
            final d = DateTime(month.year,month.month,day);
            if (d.isAfter(now) || d.weekday > DateTime.friday) continue;
            final code = (i*3+day+m)%17;
            await tx.insert('student_attendance', {...synced(),'school_id':schoolId,'student_id':studentId,
              'class_id':classIds[c],'section_id':sectionIds[c],'attendance_date':date(d),
              'status':code==0?'absent':code==1?'late':code==2?'leave':'present','marked_at':d.toIso8601String(),
              'remarks':'Synthetic demo attendance'});
          }
        }
      }
      await tx.insert('app_settings', {'setting_key':'demo_seed_v1','setting_value':stamp});
    });
  }
}
