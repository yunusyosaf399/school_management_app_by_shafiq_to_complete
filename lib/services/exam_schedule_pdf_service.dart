import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../database/app_database.dart';
import 'exam_schedule_service.dart';

class ExamSchedulePdfService {
  ExamSchedulePdfService._();

  static final ExamSchedulePdfService instance =
      ExamSchedulePdfService._();

  // =====================================================
  // DOWNLOAD WHOLE SCHOOL SCHEDULE
  // =====================================================

  Future<String> saveWholeSchoolSchedulePdf({
    required int termId,
    required String academicYear,
    required String termName,
  }) async {
    final bytes =
        await buildSchedulePdf(
      termId: termId,
      academicYear: academicYear,
      termName: termName,
    );

    final directory =
        await _getDownloadDirectory();

    final safeTerm =
        _safeFileName(
      termName,
    );

    final safeYear =
        _safeFileName(
      academicYear,
    );

    final file =
        File(
      p.join(
        directory.path,
        'Exam_Schedule_${safeTerm}_$safeYear.pdf',
      ),
    );

    await file.writeAsBytes(
      bytes,
      flush: true,
    );

    return file.path;
  }

  // =====================================================
  // PRINT WHOLE SCHOOL SCHEDULE
  // =====================================================

  Future<void> printWholeSchoolSchedulePdf({
    required int termId,
    required String academicYear,
    required String termName,
  }) async {
    final bytes =
        await buildSchedulePdf(
      termId: termId,
      academicYear: academicYear,
      termName: termName,
    );

    await Printing.layoutPdf(
      name:
          '$termName Exam Schedule',
      onLayout:
          (format) async {
        return bytes;
      },
    );
  }

  // =====================================================
  // DOWNLOAD ONE CLASS
  // =====================================================

  Future<String> saveClassSchedulePdf({
    required int termId,
    required int classId,
    required String academicYear,
    required String termName,
    required String className,
  }) async {
    final bytes =
        await buildSchedulePdf(
      termId: termId,
      classId: classId,
      academicYear: academicYear,
      termName: termName,
      className: className,
    );

    final directory =
        await _getDownloadDirectory();

    final file =
        File(
      p.join(
        directory.path,
        'Exam_Schedule_'
        '${_safeFileName(termName)}_'
        '${_safeFileName(className)}_'
        '${_safeFileName(academicYear)}.pdf',
      ),
    );

    await file.writeAsBytes(
      bytes,
      flush: true,
    );

    return file.path;
  }

  // =====================================================
  // PRINT ONE CLASS
  // =====================================================

  Future<void> printClassSchedulePdf({
    required int termId,
    required int classId,
    required String academicYear,
    required String termName,
    required String className,
  }) async {
    final bytes =
        await buildSchedulePdf(
      termId: termId,
      classId: classId,
      academicYear: academicYear,
      termName: termName,
      className: className,
    );

    await Printing.layoutPdf(
      name:
          '$termName - $className Exam Schedule',
      onLayout:
          (format) async {
        return bytes;
      },
    );
  }

  // =====================================================
  // BUILD PDF
  // =====================================================

  Future<Uint8List> buildSchedulePdf({
    required int termId,
    required String academicYear,
    required String termName,
    int? classId,
    String? className,
  }) async {
    final school =
        await _getSchool();

    final schedules =
        await ExamScheduleService.instance
            .getSchedules(
      termId: termId,
      classId: classId,
    );

    if (schedules.isEmpty) {
      throw Exception(
        'No exam schedule records were found.',
      );
    }

    final document =
        pw.Document();

    final grouped =
        <String, List<Map<String, Object?>>>{};

    for (final row in schedules) {
      final currentClass =
          row['class_name']
                  ?.toString()
                  .trim() ??
              '';

      final section =
          row['section_name']
                  ?.toString()
                  .trim() ??
              '';

      final key =
          section.isEmpty
              ? currentClass
              : '$currentClass - $section';

      grouped.putIfAbsent(
        key,
        () => [],
      );

      grouped[key]!.add(
        row,
      );
    }

    document.addPage(
      pw.MultiPage(
        pageFormat:
            PdfPageFormat.a4.landscape,
        margin:
            const pw.EdgeInsets.all(
          24,
        ),
        header:
            (context) {
          if (context.pageNumber >
              1) {
            return pw.Container(
              margin:
                  const pw.EdgeInsets.only(
                bottom: 10,
              ),
              child:
                  pw.Row(
                mainAxisAlignment:
                    pw.MainAxisAlignment
                        .spaceBetween,
                children: [
                  pw.Text(
                    school[
                                'school_name']
                            ?.toString() ??
                        'School',
                    style:
                        pw.TextStyle(
                      fontSize: 9,
                      fontWeight:
                          pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    '$termName Exam Schedule',
                    style:
                        const pw.TextStyle(
                      fontSize: 9,
                    ),
                  ),
                ],
              ),
            );
          }

          return pw.SizedBox();
        },
        footer:
            (context) {
          return pw.Container(
            margin:
                const pw.EdgeInsets.only(
              top: 10,
            ),
            child:
                pw.Row(
              mainAxisAlignment:
                  pw.MainAxisAlignment
                      .spaceBetween,
              children: [
                pw.Text(
                  'Generated by School Management System',
                  style:
                      const pw.TextStyle(
                    fontSize: 8,
                    color:
                        PdfColors.grey700,
                  ),
                ),
                pw.Text(
                  'Page ${context.pageNumber} of '
                  '${context.pagesCount}',
                  style:
                      const pw.TextStyle(
                    fontSize: 8,
                    color:
                        PdfColors.grey700,
                  ),
                ),
              ],
            ),
          );
        },
        build:
            (context) {
          final widgets =
              <pw.Widget>[];

          widgets.add(
            _buildSchoolHeader(
              school: school,
              academicYear:
                  academicYear,
              termName:
                  termName,
              className:
                  className,
            ),
          );

          widgets.add(
            pw.SizedBox(
              height: 18,
            ),
          );

          for (final entry
              in grouped.entries) {
            widgets.add(
              _buildClassSchedule(
                classTitle:
                    entry.key,
                rows:
                    entry.value,
              ),
            );

            widgets.add(
              pw.SizedBox(
                height: 18,
              ),
            );
          }

          widgets.add(
            _buildSignatureSection(),
          );

          return widgets;
        },
      ),
    );

    return document.save();
  }

  // =====================================================
  // SCHOOL HEADER
  // =====================================================

  pw.Widget _buildSchoolHeader({
    required Map<String, Object?> school,
    required String academicYear,
    required String termName,
    String? className,
  }) {
    final schoolName =
        school['school_name']
                ?.toString()
                .trim() ??
            'School';

    final address =
        school['address']
                ?.toString()
                .trim() ??
            '';

    final phone =
        school['phone']
                ?.toString()
                .trim() ??
            '';

    final email =
        school['email']
                ?.toString()
                .trim() ??
            '';

    return pw.Column(
      crossAxisAlignment:
          pw.CrossAxisAlignment.center,
      children: [
        pw.Text(
          schoolName,
          textAlign:
              pw.TextAlign.center,
          style:
              pw.TextStyle(
            fontSize: 20,
            fontWeight:
                pw.FontWeight.bold,
          ),
        ),

        if (address.isNotEmpty)
          pw.Padding(
            padding:
                const pw.EdgeInsets.only(
              top: 3,
            ),
            child:
                pw.Text(
              address,
              style:
                  const pw.TextStyle(
                fontSize: 9,
              ),
            ),
          ),

        if (phone.isNotEmpty ||
            email.isNotEmpty)
          pw.Padding(
            padding:
                const pw.EdgeInsets.only(
              top: 3,
            ),
            child:
                pw.Text(
              [
                if (phone.isNotEmpty)
                  'Phone: $phone',
                if (email.isNotEmpty)
                  'Email: $email',
              ].join(
                '    |    ',
              ),
              style:
                  const pw.TextStyle(
                fontSize: 9,
              ),
            ),
          ),

        pw.SizedBox(
          height: 12,
        ),

        pw.Container(
          width:
              double.infinity,
          padding:
              const pw.EdgeInsets.symmetric(
            vertical: 8,
            horizontal: 12,
          ),
          decoration:
              pw.BoxDecoration(
            color:
                PdfColors.grey200,
            border:
                pw.Border.all(
              color:
                  PdfColors.grey500,
            ),
          ),
          child:
              pw.Column(
            children: [
              pw.Text(
                '$termName Examination Schedule',
                style:
                    pw.TextStyle(
                  fontSize: 15,
                  fontWeight:
                      pw.FontWeight.bold,
                ),
              ),

              pw.SizedBox(
                height: 4,
              ),

              pw.Text(
                className == null
                    ? 'Academic Year: $academicYear'
                    : 'Academic Year: $academicYear'
                        '    |    Class: $className',
                style:
                    const pw.TextStyle(
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // =====================================================
  // CLASS SCHEDULE
  // =====================================================

  pw.Widget _buildClassSchedule({
    required String classTitle,
    required List<Map<String, Object?>> rows,
  }) {
    rows.sort(
      (
        a,
        b,
      ) {
        final dateA =
            a['exam_date']
                    ?.toString() ??
                '';

        final dateB =
            b['exam_date']
                    ?.toString() ??
                '';

        final comparison =
            dateA.compareTo(
          dateB,
        );

        if (comparison !=
            0) {
          return comparison;
        }

        return (a['start_time']
                    ?.toString() ??
                '')
            .compareTo(
          b['start_time']
                  ?.toString() ??
              '',
        );
      },
    );

    return pw.Column(
      crossAxisAlignment:
          pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          width:
              double.infinity,
          padding:
              const pw.EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 7,
          ),
          color:
              PdfColors.blueGrey100,
          child:
              pw.Text(
            classTitle,
            style:
                pw.TextStyle(
              fontSize: 12,
              fontWeight:
                  pw.FontWeight.bold,
            ),
          ),
        ),

        pw.Table(
          border:
              pw.TableBorder.all(
            color:
                PdfColors.grey500,
            width:
                0.6,
          ),
          columnWidths:
              const {
            0: pw.FixedColumnWidth(
              28,
            ),
            1: pw.FlexColumnWidth(
              1.5,
            ),
            2: pw.FlexColumnWidth(
              2.2,
            ),
            3: pw.FlexColumnWidth(
              1.2,
            ),
            4: pw.FlexColumnWidth(
              1.2,
            ),
            5: pw.FlexColumnWidth(
              0.9,
            ),
            6: pw.FlexColumnWidth(
              0.9,
            ),
            7: pw.FlexColumnWidth(
              1,
            ),
          },
          children: [
            pw.TableRow(
              decoration:
                  const pw.BoxDecoration(
                color:
                    PdfColors.grey200,
              ),
              children: [
                _headerCell(
                  '#',
                ),
                _headerCell(
                  'Date',
                ),
                _headerCell(
                  'Subject',
                ),
                _headerCell(
                  'Start',
                ),
                _headerCell(
                  'End',
                ),
                _headerCell(
                  'Total',
                ),
                _headerCell(
                  'Pass',
                ),
                _headerCell(
                  'Room',
                ),
              ],
            ),

            ...List.generate(
              rows.length,
              (
                index,
              ) {
                final row =
                    rows[index];

                return pw.TableRow(
                  children: [
                    _bodyCell(
                      '${index + 1}',
                      center:
                          true,
                    ),
                    _bodyCell(
                      _displayDate(
                        row['exam_date'],
                      ),
                      center:
                          true,
                    ),
                    _bodyCell(
                      row['subject_name']
                              ?.toString() ??
                          '',
                    ),
                    _bodyCell(
                      _emptyDash(
                        row['start_time'],
                      ),
                      center:
                          true,
                    ),
                    _bodyCell(
                      _emptyDash(
                        row['end_time'],
                      ),
                      center:
                          true,
                    ),
                    _bodyCell(
                      _numberText(
                        row['total_marks'],
                      ),
                      center:
                          true,
                    ),
                    _bodyCell(
                      _numberText(
                        row['pass_marks'],
                      ),
                      center:
                          true,
                    ),
                    _bodyCell(
                      _emptyDash(
                        row['room'],
                      ),
                      center:
                          true,
                    ),
                  ],
                );
              },
            ),
          ],
        ),

        if (rows.any(
          (row) =>
              row['instructions']
                  ?.toString()
                  .trim()
                  .isNotEmpty ==
              true,
        ))
          pw.Container(
            width:
                double.infinity,
            padding:
                const pw.EdgeInsets.all(
              7,
            ),
            decoration:
                const pw.BoxDecoration(
              border:
                  pw.Border(
                left:
                    pw.BorderSide(
                  color:
                      PdfColors.grey500,
                  width:
                      0.6,
                ),
                right:
                    pw.BorderSide(
                  color:
                      PdfColors.grey500,
                  width:
                      0.6,
                ),
                bottom:
                    pw.BorderSide(
                  color:
                      PdfColors.grey500,
                  width:
                      0.6,
                ),
              ),
            ),
            child:
                pw.Column(
              crossAxisAlignment:
                  pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Instructions:',
                  style:
                      pw.TextStyle(
                    fontSize: 8,
                    fontWeight:
                        pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(
                  height: 2,
                ),
                ...rows
                    .where(
                      (row) =>
                          row['instructions']
                              ?.toString()
                              .trim()
                              .isNotEmpty ==
                          true,
                    )
                    .map(
                      (row) =>
                          pw.Text(
                        '• ${row['subject_name']}: '
                        '${row['instructions']}',
                        style:
                            const pw.TextStyle(
                          fontSize: 8,
                        ),
                      ),
                    ),
              ],
            ),
          ),
      ],
    );
  }

  // =====================================================
  // SIGNATURE SECTION
  // =====================================================

  pw.Widget _buildSignatureSection() {
    return pw.Padding(
      padding:
          const pw.EdgeInsets.only(
        top: 24,
      ),
      child:
          pw.Row(
        mainAxisAlignment:
            pw.MainAxisAlignment
                .spaceBetween,
        children: [
          _signature(
            'Exam In-charge',
          ),
          _signature(
            'Principal / Head',
          ),
          _signature(
            'School Stamp',
          ),
        ],
      ),
    );
  }

  pw.Widget _signature(
    String label,
  ) {
    return pw.SizedBox(
      width:
          150,
      child:
          pw.Column(
        children: [
          pw.Container(
            height:
                25,
          ),
          pw.Container(
            height:
                0.8,
            color:
                PdfColors.grey700,
          ),
          pw.SizedBox(
            height:
                4,
          ),
          pw.Text(
            label,
            style:
                const pw.TextStyle(
              fontSize: 8,
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // TABLE CELLS
  // =====================================================

  pw.Widget _headerCell(
    String text,
  ) {
    return pw.Padding(
      padding:
          const pw.EdgeInsets.all(
        5,
      ),
      child:
          pw.Text(
        text,
        textAlign:
            pw.TextAlign.center,
        style:
            pw.TextStyle(
          fontSize:
              8,
          fontWeight:
              pw.FontWeight.bold,
        ),
      ),
    );
  }

  pw.Widget _bodyCell(
    String text, {
    bool center = false,
  }) {
    return pw.Padding(
      padding:
          const pw.EdgeInsets.all(
        5,
      ),
      child:
          pw.Text(
        text,
        textAlign:
            center
                ? pw.TextAlign.center
                : pw.TextAlign.left,
        style:
            const pw.TextStyle(
          fontSize:
              8,
        ),
      ),
    );
  }

  // =====================================================
  // SCHOOL
  // =====================================================

  Future<Map<String, Object?>>
      _getSchool() async {
    final db =
        await AppDatabase.instance.database;

    final schoolId =
        await AppDatabase.instance
            .getSchoolId();

    if (schoolId == null) {
      throw Exception(
        'School has not been configured.',
      );
    }

    final result =
        await db.query(
      'schools',
      where: '''
        id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        schoolId,
      ],
      limit:
          1,
    );

    if (result.isEmpty) {
      throw Exception(
        'School information was not found.',
      );
    }

    return result.first;
  }

  // =====================================================
  // DOWNLOAD DIRECTORY
  // =====================================================

  Future<Directory>
      _getDownloadDirectory() async {
    final downloads =
        await getDownloadsDirectory();

    if (downloads !=
        null) {
      if (!downloads.existsSync()) {
        await downloads.create(
          recursive:
              true,
        );
      }

      return downloads;
    }

    final documents =
        await getApplicationDocumentsDirectory();

    final fallback =
        Directory(
      p.join(
        documents.path,
        'School Management',
        'Downloads',
      ),
    );

    if (!fallback.existsSync()) {
      await fallback.create(
        recursive:
            true,
      );
    }

    return fallback;
  }

  // =====================================================
  // HELPERS
  // =====================================================

  String _displayDate(
    Object? value,
  ) {
    final text =
        value
                ?.toString()
                .trim() ??
            '';

    if (text.isEmpty) {
      return '-';
    }

    final date =
        DateTime.tryParse(
      text,
    );

    if (date == null) {
      return text;
    }

    return '${date.day.toString().padLeft(2, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.year}';
  }

  String _emptyDash(
    Object? value,
  ) {
    final text =
        value
                ?.toString()
                .trim() ??
            '';

    return text.isEmpty
        ? '-'
        : text;
  }

  String _numberText(
    Object? value,
  ) {
    final number =
        double.tryParse(
      value?.toString() ??
          '',
    );

    if (number == null) {
      return '-';
    }

    if (number ==
        number.roundToDouble()) {
      return number
          .toInt()
          .toString();
    }

    return number.toStringAsFixed(
      2,
    );
  }

  String _safeFileName(
    String value,
  ) {
    return value
        .trim()
        .replaceAll(
          RegExp(
            r'[<>:"/\\|?*]',
          ),
          '_',
        )
        .replaceAll(
          ' ',
          '_',
        );
  }
}