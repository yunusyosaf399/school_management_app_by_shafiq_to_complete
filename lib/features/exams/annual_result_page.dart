import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../database/app_database.dart';
import '../../services/school_pdf_branding.dart';
import '../../services/exam_service.dart';
import '../../services/exam_result_service.dart';
import '../../services/exam_schedule_service.dart';
import '../../services/exam_marks_service.dart';

/// Weighted annual result. Missing terms are never silently counted as zero.
class AnnualResultPage extends StatefulWidget {
  const AnnualResultPage({super.key, this.academicYearId});
  final int? academicYearId;
  @override
  State<AnnualResultPage> createState() => _AnnualResultPageState();
}

class _AnnualResultPageState extends State<AnnualResultPage> {
  final _examScheduleService = ExamScheduleService.instance;
  final _examMarksService = ExamMarksService.instance;
  final schoolDatabase = AppDatabase.instance;
  final exams=ExamService.instance;
  final service=ExamResultService.instance;
  List<Map<String,Object?>> terms=[], classes=[], sections=[];
  List<(String,String,List<double?>,double?,String)> rows=[];
  int? classId;
  int sectionId=0;
  bool loading=true;
  String? error;
  String year='';
  double numValue(Object? v)=>(v as num?)?.toDouble()??0;
  String percent(double? value)=>value==null?'—':'${value.toStringAsFixed(2)}%';
  bool get validWeights => terms.length==3 && terms.every((t)=>numValue(t['annual_weight'])>=0) &&
      (terms.fold<double>(0,(sum,t)=>sum+numValue(t['annual_weight']))-100).abs()<0.01;

  @override
  void initState(){super.initState();initialize();}
  @override
  void didUpdateWidget(covariant AnnualResultPage oldWidget){
    super.didUpdateWidget(oldWidget);
    if(oldWidget.academicYearId!=widget.academicYearId)initialize();
  }
  Future<void> initialize()async{
    if(!mounted)return;
    setState((){loading=true;error=null;rows=[];});
    try{
      await exams.initialize();
      await _examScheduleService.initialize();
      await _examMarksService.initialize();
      final years=await exams.getAcademicYears();
      final active=await exams.getActiveAcademicYear();
      final id=widget.academicYearId??active?['id'] as int?;
      final ts=id==null?<Map<String,Object?>>[]:await exams.getTerms(academicYearId:id);
      final cs=await service.getClasses();
      if(!mounted)return;
      setState((){
        terms=ts;classes=cs;classId=cs.isEmpty?null:cs.first['id'] as int;sectionId=0;
        year='';
        for(final y in years){if(y['id']==id){year=y['academic_year'].toString();break;}}
      });
      await loadClass();
    }catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>loading=false);}
  }

  Future<void> loadClass()async{
    final id=classId;
    if(id==null){if(mounted)setState((){rows=[];sections=[];loading=false;});return;}
    try{
      final ss=await service.getSectionsForClass(id);
      if(!mounted)return;
      setState((){sections=ss;sectionId=0;});
      await calculate();
    }catch(e){if(mounted)setState((){error=e.toString();loading=false;});}
  }

  Future<void> calculate()async{
    if(!mounted||classId==null)return;
    setState((){loading=true;error=null;rows=[];});
    try{
      final id=classId!;
      final section=sectionId==0?null:sectionId;
      final students=await service.getStudentsForClass(classId:id,sectionId:section);
      final byTerm=<Map<int,StudentTermResult>>[];
      for(final term in terms){
        final tid=term['id'] as int;
        final subjects=await service.getTermSubjects(termId:tid,classId:id);
        if(subjects.isEmpty){byTerm.add({});continue;}
        final rs=await service.getClassTermResults(termId:tid,classId:id,sectionId:section);
        byTerm.add({for(final r in rs)r.studentId:r});
      }
      final output=<(String,String,List<double?>,double?,String)>[];
      for(final student in students){
        final sid=student['id'] as int;
        final values=<double?>[];
        var complete=validWeights;
        var allFinal=true;
        var weighted=0.0;
        for(var i=0;i<terms.length;i++){
          final t=terms[i];
          final r=byTerm[i][sid];
          final weight=numValue(t['annual_weight']);
          final value=r==null||r.resultStatus=='incomplete'||r.totalMarks<=0?null:r.percentage;
          values.add(value);
          if(weight>0){
            if(value==null)complete=false;
            else weighted+=value*weight/100;
            if(t['result_finalized']!=1)allFinal=false;
          }
        }
        output.add((student['student_name']?.toString()??'Student',student['admission_no']?.toString()??'',values,
          complete?weighted:null,complete?(allFinal?'Finalized terms':'Provisional'):'Incomplete'));
      }
      if(!mounted)return;
      setState(()=>rows=output);
    }catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>loading=false);}
  }

  Future<void> printReport()async{
    try{
      final branding = await SchoolPdfBranding.load(database: schoolDatabase);
      if (!mounted) return;
      final doc=pw.Document();
      doc.addPage(pw.MultiPage(header: (_) => branding.header(), build:(_)=>[
        pw.SizedBox(height: 12),
        pw.Text('Annual results - $year',style:pw.TextStyle(fontSize:20,fontWeight:pw.FontWeight.bold)),
        pw.Text('Weighted term percentages; missing results remain incomplete.'),
        pw.SizedBox(height:10),
        pw.TableHelper.fromTextArray(headers:['Student','Admission',for(final t in terms)t['term_name'].toString(),'Annual','Status'],
          data:[for(final r in rows)[r.$1,r.$2,...r.$3.map(percent),percent(r.$4),r.$5]]),
      ]));
      await Printing.layoutPdf(onLayout:(_)=>doc.save());
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could not print: $e')));}
  }

  @override
  Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(14),children:[
    const Text('Annual Results',style:TextStyle(fontSize:23,fontWeight:FontWeight.bold)),
    Text('Academic year: $year'),
    const Text('The three term percentages are multiplied by their configured weights. Annual results are not calculated when a required term is missing.'),
    const SizedBox(height:12),
    if(terms.isNotEmpty)Wrap(spacing:8,runSpacing:8,children:[
      for(final term in terms)Chip(label:Text('${term['term_name']}: ${term['annual_weight']}%')),
    ]),
    if(!validWeights&&!loading)const Text('Configure three term weights totaling 100% in Exam Setup.'),
    const SizedBox(height:12),
    if(classes.isNotEmpty)Wrap(spacing:12,runSpacing:12,children:[
      SizedBox(width:250,child:DropdownButtonFormField<int>(key:ValueKey(classId),initialValue:classId,isExpanded:true,
        decoration:const InputDecoration(labelText:'Class'),items:[for(final c in classes)DropdownMenuItem(value:c['id'] as int,child:Text(c['class_name'].toString()))],
        onChanged:loading?null:(v){setState((){classId=v;loading=true;});loadClass();})),
      SizedBox(width:250,child:DropdownButtonFormField<int>(key:ValueKey('$classId-$sectionId'),initialValue:sectionId,isExpanded:true,
        decoration:const InputDecoration(labelText:'Section'),items:[const DropdownMenuItem(value:0,child:Text('All sections')),
          for(final s in sections)DropdownMenuItem(value:s['id'] as int,child:Text(s['section_name'].toString()))],
        onChanged:loading?null:(v){setState(()=>sectionId=v??0);calculate();})),
      OutlinedButton.icon(onPressed:loading?null:calculate,icon:const Icon(Icons.refresh),label:const Text('Refresh')),
      FilledButton.icon(onPressed:loading||rows.isEmpty?null:printReport,icon:const Icon(Icons.print),label:const Text('Print / PDF')),
    ]),
    const SizedBox(height:12),
    if(loading)const Center(child:CircularProgressIndicator())
    else if(error!=null)Text(error!)
    else if(rows.isEmpty)const Text('No students or examination records found.')
    else if(MediaQuery.sizeOf(context).width<1000)
      for(final r in rows)Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(r.$1,style:const TextStyle(fontWeight:FontWeight.bold)),Text('Admission: ${r.$2}'),
        Wrap(spacing:12,runSpacing:6,children:[for(var i=0;i<r.$3.length;i++)Text('${terms[i]['term_name']}: ${percent(r.$3[i])}')]),
        Text('Annual: ${percent(r.$4)} • ${r.$5}',style:const TextStyle(fontWeight:FontWeight.bold)),
      ])))
    else SingleChildScrollView(scrollDirection:Axis.horizontal,child:DataTable(
      columns:[const DataColumn(label:Text('Student')),const DataColumn(label:Text('Admission')),
        for(final t in terms)DataColumn(label:Text(t['term_name'].toString())),
        const DataColumn(label:Text('Annual')),const DataColumn(label:Text('Status'))],
      rows:[for(final r in rows)DataRow(cells:[DataCell(Text(r.$1)),DataCell(Text(r.$2)),
        for(final v in r.$3)DataCell(Text(percent(v))),DataCell(Text(percent(r.$4))),DataCell(Text(r.$5))])],
    )),
  ]);
}
