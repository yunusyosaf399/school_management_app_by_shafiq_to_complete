import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'fee_slip_service.dart';
import 'school_pdf_branding.dart';

class FeeSlipPdf {
  static const _navy = PdfColor.fromInt(0xff173251);
  static const _pale = PdfColor.fromInt(0xffedf3f9);
  static const _line = PdfColor.fromInt(0xff9aabc0);
  static const _moneyColumns = {
    1: pw.Alignment.centerRight,
    2: pw.Alignment.centerRight,
    3: pw.Alignment.centerRight,
    4: pw.Alignment.centerRight,
  };

  static Future<Uint8List> build(FeeSlip slip) {
    final branding = SchoolPdfBranding.fromRow(slip.school);
    final admission = _value(slip.student['admission_no']);
    final month = slip.months.last.month;
    final reference = '$admission-${month.year}-${_twoDigits(month.month)}';
    final pdf = pw.Document(title: 'Monthly fee slip - $reference');

    pdf.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(21),
      footer: (context) => pw.Text(
        '$reference  |  Page ${context.pageNumber} of ${context.pagesCount}',
        style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
      ),
      build: (_) => [
        pw.Container(
          decoration: pw.BoxDecoration(border: pw.Border.all(color: _navy)),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(flex: 7, child: pw.Padding(
                padding: const pw.EdgeInsets.all(8),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    branding.header(compact: true),
                    pw.SizedBox(height: 5),
                    _title('MONTHLY FEE SLIP / STUDENT COPY'),
                    _studentDetails(slip, reference),
                    pw.SizedBox(height: 7),
                    _title('MONTHLY FEES (12 MONTHS)'),
                    pw.SizedBox(height: 3),
                    _table(
                      ['Month', 'Tuition paid', 'Tuition due', 'Transport paid', 'Transport due'],
                      [
                        for (final row in slip.months)
                          [monthLabel(row.month), _money(row.tuitionPaid), _money(row.tuitionDue),
                            _money(row.transportPaid), _money(row.transportDue)],
                        ['Subtotal', _money(slip.tuitionPaid), _money(slip.tuitionDue),
                          _money(slip.transportPaid), _money(slip.transportDue)],
                      ],
                    ),
                    pw.SizedBox(height: 5),
                    pw.Text('A dash indicates no charge was recorded. Tuition includes ledger extras.',
                        style: const pw.TextStyle(fontSize: 7.5)),
                    pw.SizedBox(height: 6),
                    _summaryRow('Older unpaid dues (detail below)',
                        _money(slip.overdueTuition + slip.overdueTransport)),
                    _total(slip.totalDue),
                    pw.SizedBox(height: 5),
                    pw.Text('Amount received: ________   Balance: ________   Signature: ________',
                        style: const pw.TextStyle(fontSize: 8)),
                  ],
                ),
              )),
              pw.Expanded(flex: 3, child: pw.Container(
                padding: const pw.EdgeInsets.all(8),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(left: pw.BorderSide(color: _line)),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    branding.header(compact: true),
                    pw.SizedBox(height: 5),
                    _title('OFFICE COPY'),
                    _studentDetails(slip, reference),
                    pw.SizedBox(height: 8),
                    _summaryRow('Tuition due (12 months)', _money(slip.tuitionDue)),
                    _summaryRow('Older tuition due', _money(slip.overdueTuition)),
                    _summaryRow('Transport due (12 months)', _money(slip.transportDue)),
                    _summaryRow('Older transport due', _money(slip.overdueTransport)),
                    pw.SizedBox(height: 5),
                    _total(slip.totalDue),
                    pw.SizedBox(height: 10),
                    for (final label in ['Amount received', 'Balance', 'Signature']) ...[
                      pw.Text('$label: ______________', style: const pw.TextStyle(fontSize: 8)),
                      pw.SizedBox(height: 7),
                    ],
                  ],
                ),
              )),
            ],
          ),
        ),
        pw.SizedBox(height: 10),
        _title('OLDER UNPAID DUES / STUDENT COPY'),
        pw.SizedBox(height: 4),
        if (slip.arrears.isEmpty)
          pw.Text('No unpaid charges before ${monthLabel(slip.months.first.month)}.',
              style: const pw.TextStyle(fontSize: 9))
        else
          _table(
            ['Billed month', 'Tuition due', 'Transport due', 'Total due'],
            [
              for (final row in slip.arrears)
                [monthLabel(row.month), _money(row.tuitionDue ?? 0), _money(row.transportDue ?? 0),
                  _money((row.tuitionDue ?? 0) + (row.transportDue ?? 0))],
              ['Subtotal', _money(slip.overdueTuition), _money(slip.overdueTransport),
                _money(slip.overdueTuition + slip.overdueTransport)],
            ],
          ),
      ],
    ));
    return pdf.save();
  }

  static pw.Widget _studentDetails(FeeSlip slip, String reference) {
    final student = slip.student;
    final name = _name(student, 'student');
    final guardian = _name(student, 'father');
    final grade = _value(student['class_name']);
    final section = _value(student['section']);
    final roll = _value(student['roll_no']);
    final dob = _value(student['date_of_birth']);
    final date = slip.issuedOn;
    return pw.Container(
      color: _pale,
      padding: const pw.EdgeInsets.all(5),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _title(name),
          pw.Text('Admission: ${_value(student['admission_no'])}', style: const pw.TextStyle(fontSize: 8)),
          pw.Text('Class: $grade${section.isEmpty ? '' : ' - $section'}', style: const pw.TextStyle(fontSize: 8)),
          if (guardian.isNotEmpty)
            pw.Text('Guardian: $guardian', style: const pw.TextStyle(fontSize: 8)),
          if (roll.isNotEmpty || dob.isNotEmpty)
            pw.Text([if (roll.isNotEmpty) 'Roll: $roll', if (dob.isNotEmpty) 'DOB: $dob'].join('  |  '),
                style: const pw.TextStyle(fontSize: 8)),
          pw.Text('Ref: $reference', style: const pw.TextStyle(fontSize: 8)),
          pw.Text('Issued: ${date.year}-${_twoDigits(date.month)}-${_twoDigits(date.day)}',
              style: const pw.TextStyle(fontSize: 8)),
          pw.Text('Billed through ${monthLabel(slip.months.last.month)}',
              style: const pw.TextStyle(fontSize: 8)),
        ],
      ),
    );
  }

  static pw.Widget _table(List<String> labels, List<List<String>> rows) =>
      pw.TableHelper.fromTextArray(
        headers: labels,
        data: rows,
        headerStyle: pw.TextStyle(
            color: PdfColors.white, fontSize: 8, fontWeight: pw.FontWeight.bold),
        headerDecoration: const pw.BoxDecoration(color: _navy),
        cellStyle: const pw.TextStyle(fontSize: 8.5),
        cellAlignments: _moneyColumns,
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        oddRowDecoration: const pw.BoxDecoration(color: _pale),
        border: pw.TableBorder.all(color: _line, width: 0.35),
      );

  static pw.Widget _summaryRow(String label, String value) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 2),
    child: pw.Row(children: [
      pw.Expanded(child: pw.Text(label, style: const pw.TextStyle(fontSize: 8))),
      pw.SizedBox(width: 4),
      pw.Text(value, style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
    ]),
  );

  static pw.Widget _total(int due) => pw.Container(
    color: _navy,
    padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 6),
    child: pw.Row(children: [
      pw.Expanded(child: pw.Text('TOTAL DUE',
          style: pw.TextStyle(color: PdfColors.white, fontSize: 8.5, fontWeight: pw.FontWeight.bold))),
      pw.Text('Rs ${_money(due)}',
          style: pw.TextStyle(color: PdfColors.white, fontSize: 10, fontWeight: pw.FontWeight.bold)),
    ]),
  );

  static pw.Widget _title(String label) => pw.Text(
    label, style: pw.TextStyle(color: _navy, fontSize: 9.5, fontWeight: pw.FontWeight.bold),
  );

  static String monthLabel(DateTime month) {
    const names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${names[month.month - 1]} ${month.year}';
  }

  static String _name(Map<String, Object?> student, String prefix) {
    final recorded = _value(student['${prefix}_name']);
    if (recorded.isNotEmpty) return recorded;
    return [_value(student['${prefix}_first_name']), _value(student['${prefix}_last_name'])]
        .where((part) => part.isNotEmpty).join(' ');
  }

  static String _value(Object? value) => value?.toString().trim() ?? '';
  static String _twoDigits(int value) => value.toString().padLeft(2, '0');

  static String _money(int? paisa) {
    if (paisa == null) return '-';
    final units = (paisa.abs() ~/ 100).toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',',
    );
    return '${paisa < 0 ? '-' : ''}$units.${_twoDigits(paisa.abs() % 100)}';
  }
}
