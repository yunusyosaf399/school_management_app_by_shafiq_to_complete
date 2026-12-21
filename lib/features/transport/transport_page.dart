import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../database/app_database.dart';
import '../../services/school_pdf_branding.dart';
import '../../services/transport_fee_service.dart';

class TransportPage extends StatefulWidget {
  const TransportPage({super.key});

  @override
  State<TransportPage> createState() => _TransportPageState();
}

class _TransportPageState extends State<TransportPage> {
  final schoolDatabase = AppDatabase.instance;
  TransportFeeService? service;
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  List<Map<String, Object?>> students = [];
  List<Map<String, Object?>> charges = [];
  bool busy = true;
  String? error;
  String search = '';
  bool assignments = false;

  int number(Object? value) => (value as num?)?.toInt() ?? 0;
  String money(int paisa) => 'Rs. ${(paisa / 100).toStringAsFixed(2)}';
  String name(Map<String, Object?> row) => '${row['student_name'] ?? ''}';
  String monthLabel(DateTime date) => TransportFeeService.monthKey(date);

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (!mounted) return;
    setState(() { busy = true; error = null; });
    try {
      final s = service ?? await schoolDatabase.inScope<Future<TransportFeeService>>(TransportFeeService.open);
      final a = await s.students();
      final c = await s.charges(month);
      if (!mounted) return;
      setState(() { service = s; students = a; charges = c; });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void message(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
      await load();
    } catch (e) {
      message(e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit(Map<String, Object?> row) async {
    String route = row['route']?.toString() ?? '';
    String rate = row['monthly_paisa'] == null ? '' :
        (number(row['monthly_paisa']) / 100).toStringAsFixed(2);
    bool active = row['route'] == null || number(row['active']) == 1;
    final result = await showDialog<(String,int,bool)>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, update) {
        final amount = TransportFeeService.parseMoney(rate);
        return AlertDialog(
          title: Text('Transport: ${name(row)}'),
          content: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(initialValue: route, decoration: const InputDecoration(labelText: 'Route / pickup point'), onChanged: (v) => update(() => route = v)),
              const SizedBox(height: 12),
              TextFormField(initialValue: rate, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Monthly fee (PKR)'), onChanged: (v) => update(() => rate = v)),
              SwitchListTile(title: const Text('Uses transport'), value: active, onChanged: (v) => update(() => active = v)),
              const Text('Changes apply only to charges not yet generated. Previous balances remain unchanged.'),
            ],
          )),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: route.trim().isEmpty || amount == null || amount <= 0 ? null :
                () => Navigator.pop(ctx, (route, amount, active)), child: const Text('Save')),
          ],
        );
      }),
    );
    if (result == null || !mounted) return;
    await run(() async {
      await service!.enroll(number(row['id']), result.$1, result.$2, result.$3);
      message('Transport assignment saved.');
    });
  }

  Future<void> generate() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Generate ${monthLabel(month)} charges?'),
        content: const Text('Create one charge for each active transport student. Existing charges will not be overwritten.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Generate')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await run(() async {
      final n = await service!.generate(month);
      message('$n new transport charge(s) generated.');
    });
  }

  Future<void> collect(Map<String, Object?> row) async {
    final balance = number(row['amount_paisa']) - number(row['paid_paisa']);
    String amountText = (balance / 100).toStringAsFixed(2);
    String method = 'Cash';
    String reference = '';
    final result = await showDialog<(int,String,String)>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, update) {
        final amount = TransportFeeService.parseMoney(amountText);
        return AlertDialog(
          title: Text('Collect: ${name(row)}'),
          content: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Outstanding: ${money(balance)}'),
              const SizedBox(height: 12),
              TextFormField(initialValue: amountText, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Payment (PKR)'), onChanged: (v) => update(() => amountText = v)),
              const SizedBox(height: 12),
              DropdownButton<String>(value: method, isExpanded: true,
                items: ['Cash','Bank transfer','Other'].map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
                onChanged: (m) => update(() => method = m!)),
              TextFormField(decoration: const InputDecoration(labelText: 'Reference (optional)'), onChanged: (v) => reference = v),
            ],
          )),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: amount == null || amount <= 0 || amount > balance ? null :
                () => Navigator.pop(ctx, (amount, method, reference)), child: const Text('Record payment')),
          ],
        );
      }),
    );
    if (result == null || !mounted) return;
    await run(() async {
      final receipt = await service!.collect(number(row['id']), result.$1, result.$2, result.$3);
      message('Payment saved. Receipt: $receipt');
    });
  }

  Future<void> printReceipt(Map<String, Object?> charge, Map<String, Object?> payment) async {
    try {
      final branding = await SchoolPdfBranding.load(database: schoolDatabase);
      if (!mounted) return;
      final document = pw.Document();
      document.addPage(pw.Page(build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          branding.header(),
          pw.SizedBox(height: 12),
          pw.Text('TRANSPORT FEE RECEIPT', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 20),
          for (final line in [
            'Receipt: ${payment['receipt_no']}',
            'Student: ${name(charge)}',
            'Admission: ${charge['admission_no']}',
            'Route: ${charge['route']}',
            'Month: ${charge['fee_month']}',
            'Received: ${money(number(payment['amount_paisa']))}',
            'Method: ${payment['method']}',
            'Date: ${DateTime.parse(payment['paid_at'].toString()).toLocal()}',
            'Reference: ${payment['reference'] ?? ''}',
          ]) pw.Padding(padding: const pw.EdgeInsets.only(bottom: 8), child: pw.Text(line)),
        ],
      )));
      await Printing.layoutPdf(onLayout: (_) => document.save());
    } catch (e) {
      message('Receipt printing failed: $e');
    }
  }

  Future<void> history(Map<String, Object?> row) async {
    try {
      final payments = await service!.history(number(row['id']));
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Payments: ${name(row)}'),
          content: SizedBox(width: 420, height: payments.isEmpty ? 80 : 300, child: payments.isEmpty
            ? const Text('No payments recorded.')
            : ListView(shrinkWrap: true, children: [
              for (final p in payments) ListTile(
                title: Text(money(number(p['amount_paisa']))),
                subtitle: Text('${p['method']} · ${p['paid_at']}\n${p['receipt_no']}'),
                trailing: IconButton(tooltip: 'Print receipt', icon: const Icon(Icons.print), onPressed: () => printReceipt(row, p)),
              ),
            ])),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
        ),
      );
    } catch (e) {
      message(e.toString());
    }
  }

  bool matches(Map<String, Object?> row) =>
      [row['student_name'],row['admission_no'],row['route'],row['class_name']]
          .any((v) => (v?.toString() ?? '').toLowerCase().contains(search.toLowerCase().trim()));

  @override
  Widget build(BuildContext context) {
    final total = charges.fold<int>(0, (v, r) => v + number(r['amount_paisa']));
    final paid = charges.fold<int>(0, (v, r) => v + number(r['paid_paisa']));
    final visible = (assignments ? students : charges).where(matches).toList();
    final current = monthLabel(month) == monthLabel(DateTime.now());
    return Column(
      children: [
        Expanded(child: busy ? const Center(child: CircularProgressIndicator()) :
          error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(error!), TextButton(onPressed: load, child: const Text('Retry')),
          ])) : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Transport Fees', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
              const Text('Local device ledger · separate from tuition fees'),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                ChoiceChip(label: const Text('Monthly fees'), selected: !assignments, onSelected: (_) => setState(() { assignments = false; search = ''; })),
                ChoiceChip(label: const Text('Student assignments'), selected: assignments, onSelected: (_) => setState(() { assignments = true; search = ''; })),
              ]),
              if (!assignments) ...[
                Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                  IconButton(tooltip: 'Previous month', onPressed: () { month = DateTime(month.year, month.month - 1); load(); }, icon: const Icon(Icons.chevron_left)),
                  Text(monthLabel(month)),
                  IconButton(tooltip: 'Next month', onPressed: current ? null : () { month = DateTime(month.year, month.month + 1); load(); }, icon: const Icon(Icons.chevron_right)),
                  FilledButton(onPressed: current ? generate : null, child: const Text('Generate charges')),
                ]),
                Card(child: Padding(padding: const EdgeInsets.all(12), child: Wrap(spacing: 20, runSpacing: 8, children: [
                  Text('Due: ${money(total)}'), Text('Collected: ${money(paid)}'), Text('Balance: ${money(total-paid)}'),
                ]))),
              ],
              const SizedBox(height: 8),
              TextFormField(key: ValueKey(assignments), initialValue: search, decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'Search name, admission or route'), onChanged: (v) => setState(() => search = v)),
              const SizedBox(height: 8),
              if (visible.isEmpty) Text(assignments ? 'No matching active students. Add students first.' : 'No charges found. Assign students and generate current-month charges.'),
              for (final row in visible) Card(child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name(row), style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text('Admission: ${row['admission_no']} · ${row['route'] ?? 'No route'}'),
                  if (assignments) ...[
                    Text(number(row['active']) == 1 ? 'Active · ${money(number(row['monthly_paisa']))}/month' : 'Not using transport'),
                    TextButton(onPressed: () => edit(row), child: const Text('Edit assignment')),
                  ] else ...[
                    Text('Due ${money(number(row['amount_paisa']))} · Paid ${money(number(row['paid_paisa']))}'),
                    Text('Balance: ${money(number(row['amount_paisa']) - number(row['paid_paisa']))} · ${number(row['paid_paisa']) >= number(row['amount_paisa']) ? 'Paid' : number(row['paid_paisa']) > 0 ? 'Partial' : 'Unpaid'}'),
                    Wrap(spacing: 8, children: [
                      FilledButton(onPressed: number(row['paid_paisa']) >= number(row['amount_paisa']) ? null : () => collect(row), child: const Text('Collect')),
                      TextButton(onPressed: () => history(row), child: const Text('History / receipt')),
                    ]),
                  ],
                ]),
              )),
            ],
          ),
        ),
      ],
    );
  }
}
