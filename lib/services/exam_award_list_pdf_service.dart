import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../database/app_database.dart';
import 'exam_result_service.dart';

class ExamAwardListPdfService {
  ExamAwardListPdfService._();

  static final ExamAwardListPdfService instance =
      ExamAwardListPdfService._();

  // =====================================================
  // COLORS
  // =====================================================

  static const PdfColor navy =
      PdfColor.fromInt(0xFF0C2D48);

  static const PdfColor darkGreen =
      PdfColor.fromInt(0xFF214D2E);

  static const PdfColor gold =
      PdfColor.fromInt(0xFFD9A423);

  static const PdfColor lightGold =
      PdfColor.fromInt(0xFFFFF8E8);

  static const PdfColor lightGreen =
      PdfColor.fromInt(0xFFF2F7F3);

  static const PdfColor lightGrey =
      PdfColor.fromInt(0xFFF5F6F8);

  // =====================================================
  // LOGO
  // =====================================================

  Future<pw.MemoryImage?> _loadLogo() async {
    try {
      final ByteData data =
          await rootBundle.load(
        'assets/images/logo.png',
      );

      return pw.MemoryImage(
        data.buffer.asUint8List(),
      );
    } catch (_) {
      return null;
    }
  }

  // =====================================================
  // BUILD PDF
  // =====================================================

  Future<Uint8List> buildAwardListPdf({
    required String academicYear,
    required String termName,
    required String className,
    String sectionName = '',
    required List<StudentTermResult> results,
  }) async {
    final school =
        await _getSchool();

    final logo =
        await _loadLogo();

    final schoolName =
        school?['school_name']
                ?.toString()
                .trim()
                .isNotEmpty ==
            true
            ? school!['school_name']
                .toString()
                .trim()
            : 'THE QUANTUM SCHOLARS SCHOOL';

    final address =
        school?['address']
                ?.toString()
                .trim()
                .isNotEmpty ==
            true
            ? school!['address']
                .toString()
                .trim()
            : 'Qalangi Totakan, District Malakand';

    final phone =
        school?['phone']
                ?.toString()
                .trim() ??
            '';

    final email =
        school?['email']
                ?.toString()
                .trim()
                .isNotEmpty ==
            true
            ? school!['email']
                .toString()
                .trim()
            : 'qss.edu.pk@gmail.com';

    final document =
        pw.Document();

    final generatedAt =
        DateTime.now();

    final sortedResults =
        [...results];

    sortedResults.sort(
      (
        a,
        b,
      ) {
        final aPosition =
            a.position ?? 999999;

        final bPosition =
            b.position ?? 999999;

        final positionCompare =
            aPosition.compareTo(
          bPosition,
        );

        if (positionCompare != 0) {
          return positionCompare;
        }

        return b.percentage.compareTo(
          a.percentage,
        );
      },
    );

    final pageTheme =
        pw.PageTheme(
      pageFormat:
          PdfPageFormat.a4.landscape,
      margin:
          const pw.EdgeInsets.fromLTRB(
        24,
        22,
        24,
        24,
      ),

      // =================================================
      // WATERMARK BACKGROUND
      // =================================================

      buildBackground:
          (
            context,
          ) {
        if (logo == null) {
          return pw.SizedBox();
        }

        return pw.FullPage(
          ignoreMargins:
              true,
          child:
              pw.Center(
            child:
                pw.Opacity(
              opacity:
                  0.055,
              child:
                  pw.Image(
                logo,
                width:
                    350,
                height:
                    350,
                fit:
                    pw.BoxFit.contain,
              ),
            ),
          ),
        );
      },
    );

    document.addPage(
      pw.MultiPage(
        pageTheme:
            pageTheme,

        header:
            (
              context,
            ) {
          return _buildHeader(
            logo:
                logo,
            schoolName:
                schoolName,
            address:
                address,
            phone:
                phone,
            email:
                email,
          );
        },

        footer:
            (
              context,
            ) {
          return _buildFooter(
            context:
                context,
            generatedAt:
                generatedAt,
          );
        },

        build:
            (
              context,
            ) {
          return [
            pw.SizedBox(
              height:
                  8,
            ),

            _buildTitle(
              termName:
                  termName,
            ),

            pw.SizedBox(
              height:
                  10,
            ),

            _buildExamInfo(
              academicYear:
                  academicYear,
              termName:
                  termName,
              className:
                  className,
              sectionName:
                  sectionName,
            ),

            pw.SizedBox(
              height:
                  12,
            ),

            if (sortedResults.isNotEmpty)
              _buildTopPositions(
                sortedResults,
              ),

            if (sortedResults.isNotEmpty)
              pw.SizedBox(
                height:
                    12,
              ),

            _buildAwardTable(
              sortedResults,
            ),

            pw.SizedBox(
              height:
                  26,
            ),

            _buildSignaturesAndStamp(),
          ];
        },
      ),
    );

    return document.save();
  }

  // =====================================================
  // SAVE PDF
  // =====================================================

  Future<String> saveAwardListPdf({
    required String academicYear,
    required String termName,
    required String className,
    String sectionName = '',
    required List<StudentTermResult> results,
  }) async {
    final bytes =
        await buildAwardListPdf(
      academicYear:
          academicYear,
      termName:
          termName,
      className:
          className,
      sectionName:
          sectionName,
      results:
          results,
    );

    Directory? directory =
        await getDownloadsDirectory();

    directory ??=
        await getApplicationDocumentsDirectory();

    final folder =
        Directory(
      p.join(
        directory.path,
        'School Management',
        'Exam Reports',
        'Award Lists',
      ),
    );

    if (!await folder.exists()) {
      await folder.create(
        recursive:
            true,
      );
    }

    final sectionText =
        sectionName.trim().isEmpty
            ? ''
            : '_Section_${_safeFileName(sectionName)}';

    final fileName =
        '${_safeFileName(termName)}'
        '_${_safeFileName(className)}'
        '$sectionText'
        '_Award_List.pdf';

    final file =
        File(
      p.join(
        folder.path,
        fileName,
      ),
    );

    await file.writeAsBytes(
      bytes,
      flush:
          true,
    );

    return file.path;
  }

  // =====================================================
  // PRINT PDF
  // =====================================================

  Future<void> printAwardListPdf({
    required String academicYear,
    required String termName,
    required String className,
    String sectionName = '',
    required List<StudentTermResult> results,
  }) async {
    final bytes =
        await buildAwardListPdf(
      academicYear:
          academicYear,
      termName:
          termName,
      className:
          className,
      sectionName:
          sectionName,
      results:
          results,
    );

    await Printing.layoutPdf(
      name:
          '$termName - $className Award List',
      format:
          PdfPageFormat.a4.landscape,
      onLayout:
          (
            format,
          ) async {
        return bytes;
      },
    );
  }

  // =====================================================
  // SCHOOL
  // =====================================================

  Future<Map<String, Object?>?>
      _getSchool() async {
    final db =
        await AppDatabase.instance.database;

    try {
      final rows =
          await db.query(
        'schools',
        where:
            'deleted_at IS NULL',
        limit:
            1,
      );

      if (rows.isEmpty) {
        return null;
      }

      return rows.first;
    } catch (_) {
      return null;
    }
  }

  // =====================================================
  // OFFICIAL HEADER
  // =====================================================

  pw.Widget _buildHeader({
    required pw.MemoryImage? logo,
    required String schoolName,
    required String address,
    required String phone,
    required String email,
  }) {
    final contactParts =
        <String>[];

    if (address.isNotEmpty) {
      contactParts.add(
        address,
      );
    }

    if (phone.isNotEmpty) {
      contactParts.add(
        'Phone: $phone',
      );
    }

    if (email.isNotEmpty) {
      contactParts.add(
        email,
      );
    }

    return pw.Container(
      padding:
          const pw.EdgeInsets.only(
        bottom:
            8,
      ),
      decoration:
          const pw.BoxDecoration(
        border:
            pw.Border(
          bottom:
              pw.BorderSide(
            color:
                gold,
            width:
                1.6,
          ),
        ),
      ),
      child:
          pw.Row(
        crossAxisAlignment:
            pw.CrossAxisAlignment.center,
        children: [
          // =============================================
          // LOGO AT TOP
          // =============================================

          pw.Container(
            width:
                76,
            height:
                76,
            padding:
                const pw.EdgeInsets.all(
              3,
            ),
            decoration:
                pw.BoxDecoration(
              border:
                  pw.Border.all(
                color:
                    gold,
                width:
                    1.1,
              ),
              borderRadius:
                  pw.BorderRadius.circular(
                6,
              ),
            ),
            child:
                logo == null
                    ? pw.Center(
                        child:
                            pw.Text(
                          'QSS',
                          style:
                              pw.TextStyle(
                            color:
                                navy,
                            fontSize:
                                18,
                            fontWeight:
                                pw.FontWeight.bold,
                          ),
                        ),
                      )
                    : pw.Image(
                        logo,
                        fit:
                            pw.BoxFit.contain,
                      ),
          ),

          pw.SizedBox(
            width:
                14,
          ),

          pw.Expanded(
            child:
                pw.Column(
              crossAxisAlignment:
                  pw.CrossAxisAlignment.center,
              children: [
                pw.Text(
                  schoolName.toUpperCase(),
                  textAlign:
                      pw.TextAlign.center,
                  style:
                      pw.TextStyle(
                    color:
                        navy,
                    fontSize:
                        19,
                    fontWeight:
                        pw.FontWeight.bold,
                  ),
                ),

                pw.SizedBox(
                  height:
                      3,
                ),

                pw.Text(
                  'FUTURE SCHOLARS BEGIN HERE',
                  style:
                      pw.TextStyle(
                    color:
                        gold,
                    fontSize:
                        9.5,
                    fontWeight:
                        pw.FontWeight.bold,
                    letterSpacing:
                        1.2,
                  ),
                ),

                if (contactParts.isNotEmpty) ...[
                  pw.SizedBox(
                    height:
                        5,
                  ),

                  pw.Text(
                    contactParts.join(
                      '   |   ',
                    ),
                    textAlign:
                        pw.TextAlign.center,
                    style:
                        const pw.TextStyle(
                      fontSize:
                          8,
                      color:
                          navy,
                    ),
                  ),
                ],
              ],
            ),
          ),

          pw.SizedBox(
            width:
                76,
          ),
        ],
      ),
    );
  }

  // =====================================================
  // TITLE
  // =====================================================

  pw.Widget _buildTitle({
    required String termName,
  }) {
    return pw.Center(
      child:
          pw.Container(
        padding:
            const pw.EdgeInsets.symmetric(
          horizontal:
              30,
          vertical:
              8,
        ),
        decoration:
            pw.BoxDecoration(
          color:
              navy,
          borderRadius:
              pw.BorderRadius.circular(
            5,
          ),
          border:
              pw.Border.all(
            color:
                gold,
            width:
                1,
          ),
        ),
        child:
            pw.Column(
          children: [
            pw.Text(
              'OFFICIAL TERM AWARD LIST',
              style:
                  pw.TextStyle(
                color:
                    PdfColors.white,
                fontSize:
                    15,
                fontWeight:
                    pw.FontWeight.bold,
              ),
            ),

            pw.SizedBox(
              height:
                  2,
            ),

            pw.Text(
              termName,
              style:
                  pw.TextStyle(
                color:
                    gold,
                fontSize:
                    9,
                fontWeight:
                    pw.FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =====================================================
  // EXAM INFORMATION
  // =====================================================

  pw.Widget _buildExamInfo({
    required String academicYear,
    required String termName,
    required String className,
    required String sectionName,
  }) {
    final section =
        sectionName.trim().isEmpty
            ? 'All Sections'
            : sectionName;

    return pw.Container(
      width:
          double.infinity,
      padding:
          const pw.EdgeInsets.symmetric(
        horizontal:
            12,
        vertical:
            9,
      ),
      decoration:
          pw.BoxDecoration(
        color:
            lightGreen,
        border:
            pw.Border.all(
          color:
              darkGreen,
          width:
              0.8,
        ),
        borderRadius:
            pw.BorderRadius.circular(
          4,
        ),
      ),
      child:
          pw.Row(
        mainAxisAlignment:
            pw.MainAxisAlignment.spaceBetween,
        children: [
          _infoItem(
            'Academic Year',
            academicYear,
          ),
          _infoItem(
            'Term',
            termName,
          ),
          _infoItem(
            'Class',
            className,
          ),
          _infoItem(
            'Section',
            section,
          ),
        ],
      ),
    );
  }

  pw.Widget _infoItem(
    String label,
    String value,
  ) {
    return pw.Row(
      children: [
        pw.Text(
          '$label: ',
          style:
              pw.TextStyle(
            color:
                darkGreen,
            fontSize:
                9,
            fontWeight:
                pw.FontWeight.bold,
          ),
        ),
        pw.Text(
          value,
          style:
              const pw.TextStyle(
            fontSize:
                9,
            color:
                navy,
          ),
        ),
      ],
    );
  }

  // =====================================================
  // TOP 3 POSITIONS
  // =====================================================

  pw.Widget _buildTopPositions(
    List<StudentTermResult> results,
  ) {
    final top =
        results.where(
      (
        result,
      ) {
        final position =
            result.position;

        return position != null &&
            position >= 1 &&
            position <= 3;
      },
    ).toList();

    if (top.isEmpty) {
      return pw.SizedBox();
    }

    top.sort(
      (
        a,
        b,
      ) =>
          (a.position ?? 999)
              .compareTo(
        b.position ?? 999,
      ),
    );

    return pw.Container(
      width:
          double.infinity,
      padding:
          const pw.EdgeInsets.all(
        9,
      ),
      decoration:
          pw.BoxDecoration(
        color:
            lightGold,
        border:
            pw.Border.all(
          color:
              gold,
          width:
              0.8,
        ),
        borderRadius:
            pw.BorderRadius.circular(
          4,
        ),
      ),
      child:
          pw.Column(
        children: [
          pw.Text(
            'TOP POSITIONS',
            style:
                pw.TextStyle(
              color:
                  navy,
              fontSize:
                  10,
              fontWeight:
                  pw.FontWeight.bold,
            ),
          ),

          pw.SizedBox(
            height:
                7,
          ),

          pw.Row(
            mainAxisAlignment:
                pw.MainAxisAlignment.spaceAround,
            children:
                top.map(
              (
                result,
              ) {
                return pw.Expanded(
                  child:
                      pw.Container(
                    margin:
                        const pw.EdgeInsets.symmetric(
                      horizontal:
                          5,
                    ),
                    padding:
                        const pw.EdgeInsets.all(
                      6,
                    ),
                    decoration:
                        pw.BoxDecoration(
                      color:
                          PdfColors.white,
                      border:
                          pw.Border.all(
                        color:
                            gold,
                        width:
                            0.5,
                      ),
                      borderRadius:
                          pw.BorderRadius.circular(
                        3,
                      ),
                    ),
                    child:
                        pw.Column(
                      children: [
                        pw.Text(
                          _positionText(
                            result.position,
                          ),
                          style:
                              pw.TextStyle(
                            color:
                                gold,
                            fontSize:
                                11,
                            fontWeight:
                                pw.FontWeight.bold,
                          ),
                        ),

                        pw.SizedBox(
                          height:
                              2,
                        ),

                        pw.Text(
                          result.studentName,
                          textAlign:
                              pw.TextAlign.center,
                          style:
                              pw.TextStyle(
                            color:
                                navy,
                            fontSize:
                                9,
                            fontWeight:
                                pw.FontWeight.bold,
                          ),
                        ),

                        pw.SizedBox(
                          height:
                              2,
                        ),

                        pw.Text(
                          '${result.percentage.toStringAsFixed(2)}%',
                          style:
                              const pw.TextStyle(
                            fontSize:
                                8,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ).toList(),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // AWARD TABLE
  // =====================================================

  pw.Widget _buildAwardTable(
    List<StudentTermResult> results,
  ) {
    if (results.isEmpty) {
      return pw.Container(
        width:
            double.infinity,
        padding:
            const pw.EdgeInsets.all(
          20,
        ),
        decoration:
            pw.BoxDecoration(
          border:
              pw.Border.all(
            color:
                navy,
          ),
        ),
        child:
            pw.Text(
          'No result records available.',
          textAlign:
              pw.TextAlign.center,
        ),
      );
    }

    final data =
        <List<String>>[];

    for (int i = 0;
        i < results.length;
        i++) {
      final result =
          results[i];

      data.add(
        [
          '${i + 1}',
          _positionText(
            result.position,
          ),
          result.rollNo.trim().isEmpty
              ? '-'
              : result.rollNo,
          result.studentName,
          result.fatherName.trim().isEmpty
              ? '-'
              : result.fatherName,
          _numberText(
            result.totalMarks,
          ),
          _numberText(
            result.obtainedMarks,
          ),
          '${result.percentage.toStringAsFixed(2)}%',
          result.grade,
          _resultText(
            result.resultStatus,
          ),
          result.attendance.totalMarkedDays == 0
              ? '-'
              : '${result.attendance.attendancePercentage.toStringAsFixed(1)}%',
        ],
      );
    }

    return pw.TableHelper.fromTextArray(
      headers:
          const [
        'S.No',
        'Position',
        'Roll No',
        'Student Name',
        'Father Name',
        'Total',
        'Obtained',
        '%',
        'Grade',
        'Result',
        'Attendance',
      ],
      data:
          data,
      border:
          pw.TableBorder.all(
        color:
            navy,
        width:
            0.45,
      ),
      headerDecoration:
          const pw.BoxDecoration(
        color:
            darkGreen,
      ),
      headerStyle:
          pw.TextStyle(
        color:
            PdfColors.white,
        fontSize:
            7.5,
        fontWeight:
            pw.FontWeight.bold,
      ),
      cellStyle:
          const pw.TextStyle(
        color:
            navy,
        fontSize:
            7,
      ),
      oddRowDecoration:
          const pw.BoxDecoration(
        color:
            lightGrey,
      ),
      headerAlignment:
          pw.Alignment.center,
      cellAlignment:
          pw.Alignment.center,
      cellPadding:
          const pw.EdgeInsets.symmetric(
        horizontal:
            3,
        vertical:
            4,
      ),
      columnWidths:
          {
        0:
            const pw.FixedColumnWidth(
          30,
        ),
        1:
            const pw.FixedColumnWidth(
          45,
        ),
        2:
            const pw.FixedColumnWidth(
          45,
        ),
        3:
            const pw.FlexColumnWidth(
          1.4,
        ),
        4:
            const pw.FlexColumnWidth(
          1.4,
        ),
        5:
            const pw.FixedColumnWidth(
          40,
        ),
        6:
            const pw.FixedColumnWidth(
          48,
        ),
        7:
            const pw.FixedColumnWidth(
          45,
        ),
        8:
            const pw.FixedColumnWidth(
          38,
        ),
        9:
            const pw.FixedColumnWidth(
          52,
        ),
        10:
            const pw.FixedColumnWidth(
          58,
        ),
      },
    );
  }

  // =====================================================
  // PHYSICAL SIGNATURE + STAMP AREA
  // =====================================================

  pw.Widget _buildSignaturesAndStamp() {
    return pw.Container(
      width:
          double.infinity,
      padding:
          const pw.EdgeInsets.only(
        top:
            8,
      ),
      child:
          pw.Row(
        crossAxisAlignment:
            pw.CrossAxisAlignment.end,
        mainAxisAlignment:
            pw.MainAxisAlignment.spaceBetween,
        children: [
          _signatureBox(
            'Class Teacher',
          ),

          _signatureBox(
            'Examination Incharge',
          ),

          pw.Column(
            children: [
              pw.Container(
                width:
                    115,
                height:
                    48,
                decoration:
                    pw.BoxDecoration(
                  border:
                      pw.Border.all(
                    color:
                        PdfColors.grey600,
                    width:
                        0.7,
                  ),
                  borderRadius:
                      pw.BorderRadius.circular(
                    25,
                  ),
                ),
                child:
                    pw.Center(
                  child:
                      pw.Text(
                    'OFFICIAL\nSTAMP / SEAL',
                    textAlign:
                        pw.TextAlign.center,
                    style:
                        const pw.TextStyle(
                      fontSize:
                          7,
                      color:
                          PdfColors.grey600,
                    ),
                  ),
                ),
              ),

              pw.SizedBox(
                height:
                    18,
              ),

              pw.Container(
                width:
                    150,
                height:
                    0.7,
                color:
                    navy,
              ),

              pw.SizedBox(
                height:
                    4,
              ),

              pw.Text(
                'Principal',
                style:
                    pw.TextStyle(
                  color:
                      navy,
                  fontSize:
                      9,
                  fontWeight:
                      pw.FontWeight.bold,
                ),
              ),

              pw.Text(
                'Signature',
                style:
                    const pw.TextStyle(
                  fontSize:
                      7,
                  color:
                      PdfColors.grey600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget _signatureBox(
    String title,
  ) {
    return pw.SizedBox(
      width:
          150,
      child:
          pw.Column(
        children: [
          pw.SizedBox(
            height:
                48,
          ),

          pw.Container(
            height:
                0.7,
            color:
                navy,
          ),

          pw.SizedBox(
            height:
                4,
          ),

          pw.Text(
            title,
            style:
                pw.TextStyle(
              color:
                  navy,
              fontSize:
                  9,
              fontWeight:
                  pw.FontWeight.bold,
            ),
          ),

          pw.Text(
            'Signature',
            style:
                const pw.TextStyle(
              fontSize:
                  7,
              color:
                  PdfColors.grey600,
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // FOOTER
  // =====================================================

  pw.Widget _buildFooter({
    required pw.Context context,
    required DateTime generatedAt,
  }) {
    return pw.Container(
      margin:
          const pw.EdgeInsets.only(
        top:
            8,
      ),
      padding:
          const pw.EdgeInsets.only(
        top:
            5,
      ),
      decoration:
          const pw.BoxDecoration(
        border:
            pw.Border(
          top:
              pw.BorderSide(
            color:
                gold,
            width:
                0.7,
          ),
        ),
      ),
      child:
          pw.Row(
        mainAxisAlignment:
            pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Computer-generated school record • Valid after authorized signatures and official seal',
            style:
                const pw.TextStyle(
              fontSize:
                  6.8,
              color:
                  PdfColors.grey700,
            ),
          ),

          pw.Text(
            'Generated: ${_dateTimeText(generatedAt)}',
            style:
                const pw.TextStyle(
              fontSize:
                  6.8,
              color:
                  PdfColors.grey700,
            ),
          ),

          pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style:
                const pw.TextStyle(
              fontSize:
                  6.8,
              color:
                  PdfColors.grey700,
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // HELPERS
  // =====================================================

  String _positionText(
    int? position,
  ) {
    if (position == null ||
        position <= 0) {
      return '-';
    }

    final mod100 =
        position % 100;

    if (mod100 >= 11 &&
        mod100 <= 13) {
      return '${position}th';
    }

    switch (position % 10) {
      case 1:
        return '${position}st';

      case 2:
        return '${position}nd';

      case 3:
        return '${position}rd';

      default:
        return '${position}th';
    }
  }

  String _resultText(
    String status,
  ) {
    switch (status) {
      case 'pass':
        return 'Pass';

      case 'fail':
        return 'Fail';

      case 'incomplete':
        return 'Incomplete';

      default:
        return status;
    }
  }

  String _numberText(
    double value,
  ) {
    if (value ==
        value.roundToDouble()) {
      return value.toInt().toString();
    }

    return value.toStringAsFixed(
      2,
    );
  }

  String _dateTimeText(
    DateTime value,
  ) {
    final day =
        value.day
            .toString()
            .padLeft(
              2,
              '0',
            );

    final month =
        value.month
            .toString()
            .padLeft(
              2,
              '0',
            );

    final hour =
        value.hour
            .toString()
            .padLeft(
              2,
              '0',
            );

    final minute =
        value.minute
            .toString()
            .padLeft(
              2,
              '0',
            );

    return '$day-$month-${value.year} $hour:$minute';
  }

  String _safeFileName(
    String value,
  ) {
    var result =
        value.trim();

    if (result.isEmpty) {
      return 'Unknown';
    }

    result =
        result.replaceAll(
      RegExp(
        r'[<>:"/\\|?*]',
      ),
      '_',
    );

    result =
        result.replaceAll(
      RegExp(
        r'\s+',
      ),
      '_',
    );

    return result;
  }
}