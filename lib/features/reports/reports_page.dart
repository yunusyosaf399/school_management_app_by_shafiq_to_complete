import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../services/school_pdf_branding.dart';
import '../../database/app_database.dart';
import '../../services/fee_service.dart';
import '../../services/transport_fee_service.dart';

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  final _feeService = FeeService.instance;
  final schoolDatabase = AppDatabase.instance;
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  List<(String, String)> rows = [];
  bool busy = true;
  String? error;
  String get keyMonth => TransportFeeService.monthKey(month);
  double number(Object? x) => (x as num?)?.toDouble() ?? 0;
  String money(double x) => 'PKR ${x.toStringAsFixed(2)}';

  @override
  void initState() { super.initState(); load(); }

  Future<void> load() async {
    if (!mounted) return;
    setState(() { busy = true; error = null; });
    try {
      final app = schoolDatabase;
      final school = await app.getSchoolForSync();
      if (school == null) throw StateError('No school configured.');
      final schoolId = school['id'] as int;
      await _feeService.initialize();
      await TransportFeeService.open();
      final db = await app.database;
      final result = await db.transaction((tx) async {
        final tuition = (await tx.rawQuery('''
          SELECT COALESCE(SUM(c.monthly_fee-c.discount_amount+c.other_charges),0) AS due,
            COALESCE(SUM((SELECT COALESCE(SUM(p.amount),0) FROM fee_payments p
              WHERE p.charge_id=c.id AND p.school_id=c.school_id AND p.deleted_at IS NULL)),0) AS paid
          FROM student_fee_charges c WHERE c.school_id=? AND c.fee_month=? AND c.deleted_at IS NULL
        ''',[schoolId,keyMonth])).single;
        final transport = (await tx.rawQuery('''
          SELECT COALESCE(SUM(c.amount_paisa),0) AS due,
            COALESCE(SUM((SELECT COALESCE(SUM(p.amount_paisa),0) FROM transport_payments p
              WHERE p.charge_id=c.id AND p.school_id=c.school_id)),0) AS paid
          FROM transport_charges c WHERE c.school_id=? AND c.fee_month=?
        ''',[schoolId,keyMonth])).single;
        final attendance = await tx.rawQuery('''
          SELECT status,COUNT(*) AS n FROM student_attendance
          WHERE school_id=? AND attendance_date LIKE ? AND deleted_at IS NULL GROUP BY status
        ''',[schoolId,'$keyMonth-%']);
        final status = {for (final r in attendance) r['status'].toString(): number(r['n']).toInt()};
        final students = (await tx.rawQuery("SELECT COUNT(*) AS n FROM students WHERE school_id=? AND deleted_at IS NULL AND status='active'", [schoolId])).single;
        final teachers = (await tx.rawQuery("SELECT COUNT(*) AS n FROM teachers WHERE school_id=? AND deleted_at IS NULL AND status='active'", [schoolId])).single;
        final td = number(tuition['due']), tp = number(tuition['paid']);
        final rd = number(transport['due'])/100, rp = number(transport['paid'])/100;
        final totalMarks = status.values.fold<int>(0,(a,b)=>a+b);
        return <(String,String)>[
          ('Active students', '${students['n']}'), ('Active teachers', '${teachers['n']}'),
          ('Tuition billed',money(td)), ('Tuition received',money(tp)), ('Tuition balance',money(td-tp)),
          ('Transport billed',money(rd)), ('Transport received',money(rp)), ('Transport balance',money(rd-rp)),
          ('Combined billed',money(td+rd)), ('Combined received',money(tp+rp)), ('Combined balance',money(td+rd-tp-rp)),
          ('Attendance entries','$totalMarks'), ('Present','${status['present'] ?? 0}'),
          ('Absent','${status['absent'] ?? 0}'), ('Late','${status['late'] ?? 0}'), ('Leave','${status['leave'] ?? 0}'),
        ];
      });
      if (!mounted) return;
      setState(() { rows = result; });
    } catch (e) { if (mounted) setState(() => error = e.toString()); }
    finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> printReport() async {
    try {
      final branding = await SchoolPdfBranding.load(database: schoolDatabase);
      if (!mounted) return;
      final doc = pw.Document();
      doc.addPage(pw.MultiPage(header: (_) => branding.header(), build: (_) => [
        pw.SizedBox(height: 12),
        pw.Text('Monthly school report - $keyMonth'), pw.SizedBox(height: 12),
        pw.Text('Fees grouped by billed month, not payment date. Local ledger only.'),
        pw.SizedBox(height: 12),
        pw.TableHelper.fromTextArray(headers: ['Metric','Value'], data: rows.map((r)=>[r.$1,r.$2]).toList()),
      ]));
      await Printing.layoutPdf(onLayout: (_) => doc.save());
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Unable to print: $e')));
    }
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
    const Text('Reports',style: TextStyle(fontSize: 25,fontWeight: FontWeight.bold)),
    const Text('Monthly billing and attendance · Local device records'),
    const SizedBox(height: 12),
    Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
      IconButton(tooltip: 'Previous month',onPressed: busy?null:(){month=DateTime(month.year,month.month-1);load();},icon: const Icon(Icons.chevron_left)),
      Text(keyMonth),
      IconButton(tooltip: 'Next month',onPressed: busy?null:(){month=DateTime(month.year,month.month+1);load();},icon: const Icon(Icons.chevron_right)),
      OutlinedButton.icon(onPressed: busy?null:load,icon: const Icon(Icons.refresh),label: const Text('Refresh')),
      FilledButton.icon(onPressed: busy || error!=null || rows.isEmpty?null:printReport,icon: const Icon(Icons.print),label: const Text('Print / PDF')),
    ]),
    const SizedBox(height: 12),
    if (busy) const Center(child: CircularProgressIndicator())
    else if (error != null) Text(error!)
    else LayoutBuilder(builder: (context, c) {
      final width = c.maxWidth >= 900 ? (c.maxWidth-24)/3 : c.maxWidth >= 520 ? (c.maxWidth-12)/2 : c.maxWidth;
      return Wrap(spacing: 12, runSpacing: 12, children: [
        for (final r in rows) SizedBox(width: width,child: Card(child: Padding(padding: const EdgeInsets.all(14),child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,children: [Text(r.$1),const SizedBox(height: 4),Text(r.$2,style: const TextStyle(fontSize: 19,fontWeight: FontWeight.bold))],
        )))),
      ]);
    }),
    const SizedBox(height: 12),
    const Text('Paid amounts are applied to the selected billing month even if payment was received later. Attendance totals count marked student-days. Active student and teacher counts reflect the current roster.'),
  ]);
}
