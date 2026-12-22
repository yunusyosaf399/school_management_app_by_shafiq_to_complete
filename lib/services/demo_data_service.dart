import 'package:uuid/uuid.dart';

import '../database/app_database.dart';
import 'fee_service.dart';
import 'exam_service.dart';
import 'exam_schedule_service.dart';
import 'exam_marks_service.dart';
import 'transport_fee_service.dart';

/// Explicitly opt-in, local-only sample data. No records are queued for upload.
class DemoDataService {
  static const approvalMetadataKey = 'demo_school_id';

  static bool isDemoSchool(String name) =>
      RegExp(r'(^|\s)(demo|test|sample|training)(\s|$)', caseSensitive: false).hasMatch(name.trim());

  static bool canInstall(Map<String, Object?> school, {String? approvedSchoolId}) {
    final schoolId = school['sync_id'];
    return isDemoSchool(school['school_name'].toString()) ||
        (approvedSchoolId != null && approvedSchoolId.isNotEmpty && schoolId == approvedSchoolId);
  }

  static Future<void> seed({String? approvedSchoolId}) async {
    final app = AppDatabase.instance;
    final school = await app.getSchoolForSync();
    if (school == null || !canInstall(school, approvedSchoolId: approvedSchoolId)) {
      throw StateError('Demo data is available for demo schools and approved test accounts.');
    }
    final schoolId = school['id'] as int;
    final db = await app.database;
    await FeeService.instance.initialize();
    await TransportFeeService.open();
    await ExamService.instance.initialize();
    await ExamScheduleService.instance.initialize();
    await ExamMarksService.instance.initialize();

    final now = DateTime.now();
    final stamp = now.toUtc().toIso8601String();
    const uuid = Uuid();
    Map<String, Object?> timestamps() => {'sync_id': uuid.v4(), 'created_at': stamp, 'updated_at': stamp};
    Map<String, Object?> synced() => {...timestamps(), 'sync_status': 'synced'};
    String date(DateTime d) => d.toIso8601String().substring(0, 10);

    await db.transaction((tx) async {
      final marked = await tx.query('app_settings', where: 'setting_key=?', whereArgs: ['demo_seed_v1']);
      if (marked.isNotEmpty) throw StateError('Sample data is already installed.');
      for (final table in ['students','teachers','school_classes','subjects','student_attendance','student_fee_charges','transport_charges','exam_schedules','exam_marks']) {
        // Deleted classes may remain as sync tombstones. Keep them intact.
        final activeOnly = table == 'school_classes' ? ' AND deleted_at IS NULL' : '';
        final rows = await tx.rawQuery('SELECT COUNT(*) AS n FROM $table WHERE school_id=?$activeOnly', [schoolId]);
        final count = rows.single['n'] as num;
        if (count > 0) throw StateError('Demo data blocked by $count existing record(s) in $table. Existing records are preserved.');
      }

      final classIds = <int>[];
      final classNames = <String>[];
      final usedClassNames = (await tx.query('school_classes', columns: ['class_name'], where: 'school_id=?', whereArgs: [schoolId])).map((r) => r['class_name'].toString().trim().toLowerCase()).toSet();
      final sectionIds = <int>[];
      final subjectIds = <int>[];
      final teacherIds = <int>[];
      final studentIds = <int>[];
      const subjects = ['English', 'Mathematics', 'Science', 'Urdu'];
      for (var c = 0; c < 3; c++) {
        final baseName = 'Grade ${c+3}';
        var className = baseName;
        var suffix = 1;
        while (usedClassNames.contains(className.toLowerCase())) {
          className = '$baseName (Demo ${suffix++})';
        }
        usedClassNames.add(className.toLowerCase());
        classNames.add(className);
        final classId = await tx.insert('school_classes', {...synced(), 'school_id': schoolId, 'class_name': className, 'sort_order': c+3});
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
          'class_name': classNames[c], 'section': 'A', 'status': 'active',
          'admission_date': date(DateTime(now.year, now.month-5, 1))});
        studentIds.add(studentId);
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
            'student_id':studentId,'class_id':classIds[c],'class_name':classNames[c],'section_name':'A',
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
      final years = await tx.query('academic_years',where:'school_id=? AND is_active=1',whereArgs:[schoolId],limit:1);
      if(years.isEmpty) throw StateError('Set an active academic year first.');
      final yearId=years.first['id'] as int;
      for(var term=1;term<=3;term++){
        final start=term==1?DateTime(now.year,now.month-5,1):term==2?DateTime(now.year,now.month-2,1):null;
        final end=term==1?DateTime(now.year,now.month-2,0):term==2?DateTime(now.year,now.month+1,0):null;
        final existing=await tx.query('exam_terms',where:'school_id=? AND academic_year_id=? AND term_no=?',whereArgs:[schoolId,yearId,term],limit:1);
        int termId;
        if(existing.isEmpty){
          termId=await tx.insert('exam_terms',{...synced(),'school_id':schoolId,'academic_year_id':yearId,
            'term_no':term,'term_name':['1st Term','2nd Term','3rd Term'][term-1],'annual_weight':term==3?33.34:33.33,
            'start_date':start==null?null:date(start),'end_date':end==null?null:date(end),'status':term==1?'completed':term==2?'active':'draft'});
        }else{
          termId=existing.first['id'] as int;
          if(start!=null&&end!=null)await tx.update('exam_terms',{'start_date':date(start),'end_date':date(end),'updated_at':stamp},where:'id=?',whereArgs:[termId]);
        }
        if(term==3)continue;
        final examMonth=DateTime(now.year,now.month-(term==1?3:1),1);
        for(var ci=0;ci<classIds.length;ci++){
          for(var si=0;si<subjectIds.length;si++){
            final examDay=DateTime(examMonth.year,examMonth.month,10+si);
            final schedule=await tx.insert('exam_schedules',{...synced(),'school_id':schoolId,'term_id':termId,
              'class_id':classIds[ci],'section_id':sectionIds[ci],'subject_id':subjectIds[si],
              'exam_date':date(examDay),'start_time':'09:00','end_time':'10:00','total_marks':100.0,'pass_marks':40.0,
              'room':'Demo Room ${ci+1}','instructions':'Synthetic examination'});
            for(var i=ci*10;i<(ci+1)*10;i++){
              final marks=32+((i*13+si*11+term*7)%69);
              await tx.insert('exam_marks',{...synced(),'school_id':schoolId,'term_id':termId,
                'class_id':classIds[ci],'subject_id':subjectIds[si],'student_id':studentIds[i],
                'exam_schedule_id':schedule,'student_status':'present','obtained_marks':marks.toDouble(),
                'submission_status':'submitted','submitted_at':stamp,'remarks':'Synthetic marks'});
            }
          }
        }
      }
      await tx.insert('app_settings', {'setting_key':'demo_seed_v1','setting_value':stamp});
    });
  }
}
