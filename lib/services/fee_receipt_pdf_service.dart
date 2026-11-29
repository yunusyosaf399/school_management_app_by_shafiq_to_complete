import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'fee_service.dart';

class FeeReceiptPdfService {
  FeeReceiptPdfService._();

  static final FeeReceiptPdfService instance =
      FeeReceiptPdfService._();

  // =====================================================
  // GENERATE RECEIPT PDF
  // =====================================================

  Future<Uint8List> generateFeeReceiptPdf({
    required int paymentId,
  }) async {
    final receipt =
        await FeeService.instance.getReceiptDetails(
      paymentId,
    );

    if (receipt == null) {
      throw Exception(
        'Fee payment receipt was not found.',
      );
    }

    final pdf = pw.Document();

    final regularFont = pw.Font.helvetica();
    final boldFont = pw.Font.helveticaBold();

    final schoolName = _text(
      receipt['school_name'],
      fallback: 'School',
    );

    final schoolAddress = _text(
      receipt['school_address'],
    );

    final schoolPhone = _text(
      receipt['school_phone'],
    );

    final schoolEmail = _text(
      receipt['school_email'],
    );

    final receiptNo = _text(
      receipt['receipt_no'],
      fallback: '-',
    );

    final studentName = _studentName(
      receipt,
    );

    final fatherName = _fatherName(
      receipt,
    );

    final admissionNo = _text(
      receipt['admission_no'],
      fallback: '-',
    );

    final rollNo = _text(
      receipt['roll_no'],
      fallback: '-',
    );

    final className = _text(
      receipt['class_name'],
      fallback: '-',
    );

    final sectionName = _text(
      receipt['section_name'],
    );

    final feeMonth = _formatFeeMonth(
      _text(
        receipt['fee_month'],
      ),
    );

    final monthlyFee = _toDouble(
      receipt['monthly_fee'],
    );

    final discountPercentage = _toDouble(
      receipt['discount_percentage'],
    );

    final discountAmount = _toDouble(
      receipt['discount_amount'],
    );

    final otherCharges = _toDouble(
      receipt['other_charges'],
    );

    final totalFee = _toDouble(
      receipt['total_fee'],
    );

    final paymentAmount = _toDouble(
      receipt['payment_amount'],
    );

    final totalPaid = _toDouble(
      receipt['total_paid'],
    );

    final previousPaid =
        totalPaid - paymentAmount;

    final balance = _toDouble(
      receipt['balance'],
    );

    final paymentDate = _text(
      receipt['payment_date'],
      fallback: '-',
    );

    final paymentMethod = _capitalise(
      _text(
        receipt['payment_method'],
        fallback: 'cash',
      ),
    );

    final referenceNo = _text(
      receipt['reference_no'],
    );

    final notes = _text(
      receipt['payment_notes'],
    );

    final paymentStatus =
        balance <= 0.005
            ? 'PAID'
            : 'PARTIAL';

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        margin: const pw.EdgeInsets.all(
          24,
        ),
        build: (context) {
          return pw.Column(
            crossAxisAlignment:
                pw.CrossAxisAlignment.start,
            children: [
              // ===========================================
              // SCHOOL HEADER
              // ===========================================

              pw.Row(
                crossAxisAlignment:
                    pw.CrossAxisAlignment.start,
                children: [
                  pw.Container(
                    width: 52,
                    height: 52,
                    alignment:
                        pw.Alignment.center,
                    decoration:
                        pw.BoxDecoration(
                      border:
                          pw.Border.all(
                        width: 1,
                      ),
                      borderRadius:
                          pw.BorderRadius.circular(
                        6,
                      ),
                    ),
                    child: pw.Text(
                      'SCHOOL',
                      textAlign:
                          pw.TextAlign.center,
                      style:
                          pw.TextStyle(
                        font:
                            boldFont,
                        fontSize:
                            8,
                      ),
                    ),
                  ),

                  pw.SizedBox(
                    width: 12,
                  ),

                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment:
                          pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          schoolName,
                          style:
                              pw.TextStyle(
                            font:
                                boldFont,
                            fontSize:
                                17,
                          ),
                        ),

                        if (schoolAddress.isNotEmpty)
                          pw.Padding(
                            padding:
                                const pw.EdgeInsets.only(
                              top: 3,
                            ),
                            child:
                                pw.Text(
                              schoolAddress,
                              style:
                                  pw.TextStyle(
                                font:
                                    regularFont,
                                fontSize:
                                    8.5,
                              ),
                            ),
                          ),

                        if (schoolPhone.isNotEmpty ||
                            schoolEmail.isNotEmpty)
                          pw.Padding(
                            padding:
                                const pw.EdgeInsets.only(
                              top: 3,
                            ),
                            child:
                                pw.Text(
                              [
                                if (schoolPhone.isNotEmpty)
                                  'Phone: $schoolPhone',
                                if (schoolEmail.isNotEmpty)
                                  'Email: $schoolEmail',
                              ].join(
                                '   ',
                              ),
                              style:
                                  pw.TextStyle(
                                font:
                                    regularFont,
                                fontSize:
                                    8,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),

              pw.SizedBox(
                height: 12,
              ),

              pw.Divider(
                thickness: 1.2,
              ),

              pw.SizedBox(
                height: 8,
              ),

              // ===========================================
              // RECEIPT TITLE
              // ===========================================

              pw.Row(
                mainAxisAlignment:
                    pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment:
                    pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'FEE RECEIPT',
                    style:
                        pw.TextStyle(
                      font:
                          boldFont,
                      fontSize:
                          18,
                    ),
                  ),

                  pw.Container(
                    padding:
                        const pw.EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration:
                        pw.BoxDecoration(
                      border:
                          pw.Border.all(),
                      borderRadius:
                          pw.BorderRadius.circular(
                        4,
                      ),
                    ),
                    child:
                        pw.Text(
                      paymentStatus,
                      style:
                          pw.TextStyle(
                        font:
                            boldFont,
                        fontSize:
                            9,
                      ),
                    ),
                  ),
                ],
              ),

              pw.SizedBox(
                height: 6,
              ),

              pw.Row(
                children: [
                  pw.Expanded(
                    child:
                        _labelValue(
                      label:
                          'Receipt No.',
                      value:
                          receiptNo,
                      regularFont:
                          regularFont,
                      boldFont:
                          boldFont,
                    ),
                  ),

                  pw.SizedBox(
                    width: 10,
                  ),

                  pw.Expanded(
                    child:
                        _labelValue(
                      label:
                          'Payment Date',
                      value:
                          paymentDate,
                      regularFont:
                          regularFont,
                      boldFont:
                          boldFont,
                    ),
                  ),
                ],
              ),

              pw.SizedBox(
                height: 14,
              ),

              // ===========================================
              // STUDENT INFORMATION
              // ===========================================

              _sectionTitle(
                'Student Information',
                boldFont,
              ),

              pw.SizedBox(
                height: 6,
              ),

              _infoBox(
                children: [
                  _infoRow(
                    leftLabel:
                        'Student',
                    leftValue:
                        studentName,
                    rightLabel:
                        'Father',
                    rightValue:
                        fatherName.isEmpty
                            ? '-'
                            : fatherName,
                    regularFont:
                        regularFont,
                    boldFont:
                        boldFont,
                  ),

                  pw.SizedBox(
                    height: 7,
                  ),

                  _infoRow(
                    leftLabel:
                        'Admission No.',
                    leftValue:
                        admissionNo,
                    rightLabel:
                        'Roll No.',
                    rightValue:
                        rollNo,
                    regularFont:
                        regularFont,
                    boldFont:
                        boldFont,
                  ),

                  pw.SizedBox(
                    height: 7,
                  ),

                  _infoRow(
                    leftLabel:
                        'Class',
                    leftValue:
                        className,
                    rightLabel:
                        'Section',
                    rightValue:
                        sectionName.isEmpty
                            ? '-'
                            : sectionName,
                    regularFont:
                        regularFont,
                    boldFont:
                        boldFont,
                  ),

                  pw.SizedBox(
                    height: 7,
                  ),

                  _infoRow(
                    leftLabel:
                        'Fee Month',
                    leftValue:
                        feeMonth,
                    rightLabel:
                        '',
                    rightValue:
                        '',
                    regularFont:
                        regularFont,
                    boldFont:
                        boldFont,
                  ),
                ],
              ),

              pw.SizedBox(
                height: 14,
              ),

              // ===========================================
              // FEE DETAILS
              // ===========================================

              _sectionTitle(
                'Fee Details',
                boldFont,
              ),

              pw.SizedBox(
                height: 6,
              ),

              pw.Table(
                border:
                    pw.TableBorder.all(
                  width: 0.6,
                ),
                columnWidths: const {
                  0:
                      pw.FlexColumnWidth(
                    2.2,
                  ),
                  1:
                      pw.FlexColumnWidth(
                    1,
                  ),
                },
                children: [
                  _amountRow(
                    'Monthly Fee',
                    monthlyFee,
                    regularFont,
                    boldFont,
                  ),

                  _amountTextRow(
                    'Discount',
                    '${_formatPercentage(discountPercentage)} '
                    '(${_formatAmount(discountAmount)})',
                    regularFont,
                    boldFont,
                  ),

                  _amountRow(
                    'Other Charges',
                    otherCharges,
                    regularFont,
                    boldFont,
                  ),

                  _amountRow(
                    'Net Fee',
                    totalFee,
                    regularFont,
                    boldFont,
                    bold:
                        true,
                  ),
                ],
              ),

              pw.SizedBox(
                height: 14,
              ),

              // ===========================================
              // PAYMENT DETAILS
              // ===========================================

              _sectionTitle(
                'Payment Details',
                boldFont,
              ),

              pw.SizedBox(
                height: 6,
              ),

              pw.Table(
                border:
                    pw.TableBorder.all(
                  width: 0.6,
                ),
                columnWidths: const {
                  0:
                      pw.FlexColumnWidth(
                    2.2,
                  ),
                  1:
                      pw.FlexColumnWidth(
                    1,
                  ),
                },
                children: [
                  _amountRow(
                    'Previous Paid',
                    previousPaid < 0
                        ? 0
                        : previousPaid,
                    regularFont,
                    boldFont,
                  ),

                  _amountRow(
                    'This Payment',
                    paymentAmount,
                    regularFont,
                    boldFont,
                    bold:
                        true,
                  ),

                  _amountRow(
                    'Total Paid',
                    totalPaid,
                    regularFont,
                    boldFont,
                  ),

                  _amountRow(
                    'Remaining Balance',
                    balance,
                    regularFont,
                    boldFont,
                    bold:
                        true,
                  ),
                ],
              ),

              pw.SizedBox(
                height: 12,
              ),

              // ===========================================
              // METHOD / REFERENCE
              // ===========================================

              _infoBox(
                children: [
                  _infoRow(
                    leftLabel:
                        'Payment Method',
                    leftValue:
                        paymentMethod,
                    rightLabel:
                        'Reference No.',
                    rightValue:
                        referenceNo.isEmpty
                            ? '-'
                            : referenceNo,
                    regularFont:
                        regularFont,
                    boldFont:
                        boldFont,
                  ),

                  if (notes.isNotEmpty) ...[
                    pw.SizedBox(
                      height: 8,
                    ),

                    pw.Text(
                      'Notes',
                      style:
                          pw.TextStyle(
                        font:
                            boldFont,
                        fontSize:
                            8.5,
                      ),
                    ),

                    pw.SizedBox(
                      height: 2,
                    ),

                    pw.Text(
                      notes,
                      style:
                          pw.TextStyle(
                        font:
                            regularFont,
                        fontSize:
                            8.5,
                      ),
                    ),
                  ],
                ],
              ),

              pw.Spacer(),

              // ===========================================
              // SIGNATURES
              // ===========================================

              pw.Row(
                children: [
                  pw.Expanded(
                    child:
                        _signatureBox(
                      'Received By',
                      regularFont,
                    ),
                  ),

                  pw.SizedBox(
                    width: 30,
                  ),

                  pw.Expanded(
                    child:
                        _signatureBox(
                      'Parent / Student',
                      regularFont,
                    ),
                  ),
                ],
              ),

              pw.SizedBox(
                height: 13,
              ),

              pw.Divider(
                thickness: 0.6,
              ),

              pw.Row(
                mainAxisAlignment:
                    pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Computer-generated fee receipt',
                    style:
                        pw.TextStyle(
                      font:
                          regularFont,
                      fontSize:
                          7,
                    ),
                  ),

                  pw.Text(
                    'Generated: ${_dateTimeText(DateTime.now())}',
                    style:
                        pw.TextStyle(
                      font:
                          regularFont,
                      fontSize:
                          7,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  // =====================================================
  // SAVE TO DOWNLOADS
  // =====================================================

  Future<String> saveFeeReceiptPdf({
    required int paymentId,
  }) async {
    final receipt =
        await FeeService.instance
            .getReceiptDetails(
      paymentId,
    );

    if (receipt == null) {
      throw Exception(
        'Fee payment receipt was not found.',
      );
    }

    final bytes =
        await generateFeeReceiptPdf(
      paymentId:
          paymentId,
    );

    final downloads =
        await getDownloadsDirectory();

    final directory =
        downloads ??
        await getApplicationDocumentsDirectory();

    final receiptNo =
        _safeFileName(
      _text(
        receipt['receipt_no'],
        fallback:
            'Fee_Receipt_$paymentId',
      ),
    );

    final studentName =
        _safeFileName(
      _studentName(
        receipt,
      ),
    );

    final file =
        File(
      '${directory.path}'
      '${Platform.pathSeparator}'
      '${receiptNo}_$studentName.pdf',
    );

    await file.writeAsBytes(
      bytes,
      flush:
          true,
    );

    return file.path;
  }

  // =====================================================
  // PRINT
  // =====================================================

  Future<void> printFeeReceiptPdf({
    required int paymentId,
  }) async {
    final bytes =
        await generateFeeReceiptPdf(
      paymentId:
          paymentId,
    );

    await Printing.layoutPdf(
      name:
          'Fee Receipt',
      format:
          PdfPageFormat.a5,
      onLayout:
          (
        format,
      ) async {
        return bytes;
      },
    );
  }

  // =====================================================
  // SHARE
  // =====================================================

  Future<void> shareFeeReceiptPdf({
    required int paymentId,
  }) async {
    final receipt =
        await FeeService.instance
            .getReceiptDetails(
      paymentId,
    );

    if (receipt == null) {
      throw Exception(
        'Fee payment receipt was not found.',
      );
    }

    final bytes =
        await generateFeeReceiptPdf(
      paymentId:
          paymentId,
    );

    final receiptNo =
        _safeFileName(
      _text(
        receipt['receipt_no'],
        fallback:
            'Fee_Receipt_$paymentId',
      ),
    );

    await Printing.sharePdf(
      bytes:
          bytes,
      filename:
          '$receiptNo.pdf',
    );
  }

  // =====================================================
  // PDF WIDGET HELPERS
  // =====================================================

  pw.Widget _sectionTitle(
    String title,
    pw.Font boldFont,
  ) {
    return pw.Container(
      width:
          double.infinity,
      padding:
          const pw.EdgeInsets.symmetric(
        horizontal:
            8,
        vertical:
            5,
      ),
      decoration:
          pw.BoxDecoration(
        color:
            PdfColors.grey200,
        borderRadius:
            pw.BorderRadius.circular(
          3,
        ),
      ),
      child:
          pw.Text(
        title,
        style:
            pw.TextStyle(
          font:
              boldFont,
          fontSize:
              9.5,
        ),
      ),
    );
  }

  pw.Widget _infoBox({
    required List<pw.Widget> children,
  }) {
    return pw.Container(
      width:
          double.infinity,
      padding:
          const pw.EdgeInsets.all(
        9,
      ),
      decoration:
          pw.BoxDecoration(
        border:
            pw.Border.all(
          width:
              0.6,
        ),
        borderRadius:
            pw.BorderRadius.circular(
          4,
        ),
      ),
      child:
          pw.Column(
        crossAxisAlignment:
            pw.CrossAxisAlignment.start,
        children:
            children,
      ),
    );
  }

  pw.Widget _infoRow({
    required String leftLabel,
    required String leftValue,
    required String rightLabel,
    required String rightValue,
    required pw.Font regularFont,
    required pw.Font boldFont,
  }) {
    return pw.Row(
      crossAxisAlignment:
          pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child:
              _labelValue(
            label:
                leftLabel,
            value:
                leftValue,
            regularFont:
                regularFont,
            boldFont:
                boldFont,
          ),
        ),

        pw.SizedBox(
          width:
              12,
        ),

        pw.Expanded(
          child:
              rightLabel.isEmpty
                  ? pw.SizedBox()
                  : _labelValue(
                      label:
                          rightLabel,
                      value:
                          rightValue,
                      regularFont:
                          regularFont,
                      boldFont:
                          boldFont,
                    ),
        ),
      ],
    );
  }

  pw.Widget _labelValue({
    required String label,
    required String value,
    required pw.Font regularFont,
    required pw.Font boldFont,
  }) {
    return pw.Column(
      crossAxisAlignment:
          pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label,
          style:
              pw.TextStyle(
            font:
                regularFont,
            fontSize:
                7.5,
            color:
                PdfColors.grey700,
          ),
        ),

        pw.SizedBox(
          height:
              2,
        ),

        pw.Text(
          value.isEmpty
              ? '-'
              : value,
          style:
              pw.TextStyle(
            font:
                boldFont,
            fontSize:
                9,
          ),
        ),
      ],
    );
  }

  pw.TableRow _amountRow(
    String title,
    double amount,
    pw.Font regularFont,
    pw.Font boldFont, {
    bool bold = false,
  }) {
    return _amountTextRow(
      title,
      _formatAmount(
        amount,
      ),
      regularFont,
      boldFont,
      bold:
          bold,
    );
  }

  pw.TableRow _amountTextRow(
    String title,
    String value,
    pw.Font regularFont,
    pw.Font boldFont, {
    bool bold = false,
  }) {
    return pw.TableRow(
      children: [
        pw.Padding(
          padding:
              const pw.EdgeInsets.symmetric(
            horizontal:
                8,
            vertical:
                6,
          ),
          child:
              pw.Text(
            title,
            style:
                pw.TextStyle(
              font:
                  bold
                      ? boldFont
                      : regularFont,
              fontSize:
                  8.5,
            ),
          ),
        ),

        pw.Padding(
          padding:
              const pw.EdgeInsets.symmetric(
            horizontal:
                8,
            vertical:
                6,
          ),
          child:
              pw.Text(
            value,
            textAlign:
                pw.TextAlign.right,
            style:
                pw.TextStyle(
              font:
                  bold
                      ? boldFont
                      : regularFont,
              fontSize:
                  8.5,
            ),
          ),
        ),
      ],
    );
  }

  pw.Widget _signatureBox(
    String title,
    pw.Font regularFont,
  ) {
    return pw.Column(
      children: [
        pw.SizedBox(
          height:
              24,
        ),

        pw.Container(
          height:
              0.5,
          color:
              PdfColors.black,
        ),

        pw.SizedBox(
          height:
              4,
        ),

        pw.Text(
          title,
          style:
              pw.TextStyle(
            font:
                regularFont,
            fontSize:
                8,
          ),
        ),
      ],
    );
  }

  // =====================================================
  // DATA HELPERS
  // =====================================================

  String _studentName(
    Map<String, Object?> row,
  ) {
    final full =
        _text(
      row['student_name'],
    );

    if (full.isNotEmpty) {
      return full;
    }

    return [
      _text(
        row['student_first_name'],
      ),
      _text(
        row['student_last_name'],
      ),
    ].where(
      (
        value,
      ) =>
          value.isNotEmpty,
    ).join(
      ' ',
    );
  }

  String _fatherName(
    Map<String, Object?> row,
  ) {
    final full =
        _text(
      row['father_name'],
    );

    if (full.isNotEmpty) {
      return full;
    }

    return [
      _text(
        row['father_first_name'],
      ),
      _text(
        row['father_last_name'],
      ),
    ].where(
      (
        value,
      ) =>
          value.isNotEmpty,
    ).join(
      ' ',
    );
  }

  String _text(
    Object? value, {
    String fallback = '',
  }) {
    final text =
        value
                ?.toString()
                .trim() ??
            '';

    if (text.isEmpty) {
      return fallback;
    }

    return text;
  }

  double _toDouble(
    Object? value,
  ) {
    if (value is double) {
      return value;
    }

    if (value is int) {
      return value.toDouble();
    }

    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(
          value?.toString() ?? '',
        ) ??
        0;
  }

  String _formatAmount(
    double amount,
  ) {
    return amount.toStringAsFixed(
      2,
    );
  }

  String _formatPercentage(
    double percentage,
  ) {
    if (percentage ==
        percentage.roundToDouble()) {
      return '${percentage.toStringAsFixed(0)}%';
    }

    return '${percentage.toStringAsFixed(2)}%';
  }

  String _capitalise(
    String value,
  ) {
    final clean =
        value.trim();

    if (clean.isEmpty) {
      return '-';
    }

    return '${clean[0].toUpperCase()}'
        '${clean.substring(1)}';
  }

  String _formatFeeMonth(
    String value,
  ) {
    if (value.isEmpty) {
      return '-';
    }

    final parts =
        value.split(
      '-',
    );

    if (parts.length != 2) {
      return value;
    }

    final year =
        int.tryParse(
      parts[0],
    );

    final month =
        int.tryParse(
      parts[1],
    );

    if (year == null ||
        month == null ||
        month < 1 ||
        month > 12) {
      return value;
    }

    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];

    return '${months[month - 1]} $year';
  }

  String _dateTimeText(
    DateTime date,
  ) {
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }

  String _safeFileName(
    String value,
  ) {
    final clean =
        value.replaceAll(
      RegExp(
        r'[<>:"/\\|?*]',
      ),
      '_',
    );

    if (clean.trim().isEmpty) {
      return 'Fee_Receipt';
    }

    return clean.trim();
  }
}