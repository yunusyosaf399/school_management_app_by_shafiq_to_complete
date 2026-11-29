import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../database/app_database.dart';
import 'attendance_service.dart';

class AttendancePdfService {
  AttendancePdfService._();

  static final AttendancePdfService instance =
      AttendancePdfService._();

  // =====================================================
  // GENERATE DAILY ATTENDANCE PDF
  // =====================================================

  Future<Uint8List> generateDailyAttendancePdf({
    required int classId,
    int? sectionId,
    required DateTime date,
  }) async {
    final db =
        await AppDatabase.instance.database;

    final schoolId =
        await AppDatabase.instance.getSchoolId();

    if (schoolId == null) {
      throw Exception(
        'School has not been configured.',
      );
    }

    // ===================================================
    // SCHOOL INFORMATION
    // ===================================================

    final schoolRows =
        await db.query(
      'schools',
      where: 'id = ?',
      whereArgs: [
        schoolId,
      ],
      limit: 1,
    );

    Map<String, Object?> school = {};

    if (schoolRows.isNotEmpty) {
      school =
          schoolRows.first;
    }

    final schoolName =
        _firstAvailableText(
      school,
      [
        'school_name',
        'name',
      ],
      fallback:
          'School Management System',
    );

    final schoolAddress =
        _firstAvailableText(
      school,
      [
        'address',
        'school_address',
      ],
      fallback: '',
    );

    final schoolPhone =
        _firstAvailableText(
      school,
      [
        'phone',
        'contact',
        'contact_no',
        'school_phone',
      ],
      fallback: '',
    );

    // ===================================================
    // CLASS INFORMATION
    // ===================================================

    final classRows =
        await db.query(
      'school_classes',
      where: '''
        id = ?
        AND deleted_at IS NULL
      ''',
      whereArgs: [
        classId,
      ],
      limit: 1,
    );

    if (classRows.isEmpty) {
      throw Exception(
        'Selected class was not found.',
      );
    }

    final className =
        classRows.first['class_name']
                ?.toString()
                .trim() ??
            '';

    if (className.isEmpty) {
      throw Exception(
        'Class name is missing.',
      );
    }

    // ===================================================
    // SECTION INFORMATION
    // ===================================================

    String sectionName =
        'All Sections';

    if (sectionId != null &&
        sectionId > 0) {
      final sectionRows =
          await db.query(
        'class_sections',
        where: '''
          id = ?
          AND deleted_at IS NULL
        ''',
        whereArgs: [
          sectionId,
        ],
        limit: 1,
      );

      if (sectionRows.isNotEmpty) {
        final value =
            sectionRows.first[
                        'section_name']
                    ?.toString()
                    .trim() ??
                '';

        if (value.isNotEmpty) {
          sectionName =
              value;
        }
      }
    }

    // ===================================================
    // ATTENDANCE RECORDS
    // ===================================================

    final attendanceRows =
        await AttendanceService.instance
            .getAttendanceHistory(
      fromDate: date,
      toDate: date,
      classId: classId,
      sectionId:
          sectionId != null &&
                  sectionId > 0
              ? sectionId
              : null,
    );

    if (attendanceRows.isEmpty) {
      throw Exception(
        'No attendance records were found for '
        '${AttendanceService.instance.formatDate(date)}.',
      );
    }

    // ===================================================
    // SUMMARY
    // ===================================================

    int present = 0;
    int absent = 0;
    int late = 0;
    int leave = 0;

    for (final row
        in attendanceRows) {
      final status =
          row['status']
                  ?.toString()
                  .trim()
                  .toLowerCase() ??
              '';

      switch (status) {
        case 'present':
          present++;
          break;

        case 'absent':
          absent++;
          break;

        case 'late':
          late++;
          break;

        case 'leave':
          leave++;
          break;
      }
    }

    final total =
        attendanceRows.length;

    final attendancePercentage =
        total == 0
            ? 0.0
            : ((present + late) /
                    total) *
                100;

    // ===================================================
    // PDF DOCUMENT
    // ===================================================

    final pdf =
        pw.Document(
      title:
          'Attendance Sheet - $className',
      author:
          schoolName,
      subject:
          'Student Attendance',
      creator:
          'School Management System',
    );

    final tableData =
        <List<String>>[];

    for (int i = 0;
        i < attendanceRows.length;
        i++) {
      final row =
          attendanceRows[i];

      final studentName =
          _studentName(
        row,
      );

      final admissionNo =
          row['admission_no']
                  ?.toString()
                  .trim() ??
              '';

      final rollNo =
          row['roll_no']
                  ?.toString()
                  .trim() ??
              '';

      final status =
          _statusLabel(
        row['status']
                ?.toString() ??
            '',
      );

      final remarks =
          row['remarks']
                  ?.toString()
                  .trim() ??
              '';

      tableData.add(
        [
          '${i + 1}',
          admissionNo.isEmpty
              ? '-'
              : admissionNo,
          rollNo.isEmpty
              ? '-'
              : rollNo,
          studentName,
          status,
          remarks.isEmpty
              ? '-'
              : remarks,
        ],
      );
    }

    pdf.addPage(
      pw.MultiPage(
        pageTheme:
            pw.PageTheme(
          pageFormat:
              PdfPageFormat
                  .a4
                  .landscape,
          margin:
              const pw.EdgeInsets
                  .fromLTRB(
            24,
            24,
            24,
            28,
          ),
        ),

        header: (
          context,
        ) {
          return _buildPdfHeader(
            schoolName:
                schoolName,
            schoolAddress:
                schoolAddress,
            schoolPhone:
                schoolPhone,
            className:
                className,
            sectionName:
                sectionName,
            date:
                date,
          );
        },

        footer: (
          context,
        ) {
          return _buildPdfFooter(
            context,
          );
        },

        build: (
          context,
        ) {
          return [
            pw.SizedBox(
              height: 10,
            ),

            // ==========================================
            // SUMMARY
            // ==========================================

            pw.Container(
              padding:
                  const pw.EdgeInsets
                      .all(
                10,
              ),
              decoration:
                  pw.BoxDecoration(
                color:
                    PdfColors.grey100,
                border:
                    pw.Border.all(
                  color:
                      PdfColors.grey300,
                ),
                borderRadius:
                    const pw.BorderRadius
                        .all(
                  pw.Radius.circular(
                    4,
                  ),
                ),
              ),
              child:
                  pw.Row(
                mainAxisAlignment:
                    pw.MainAxisAlignment
                        .spaceBetween,
                children: [
                  _summaryItem(
                    'Total',
                    '$total',
                  ),

                  _summaryItem(
                    'Present',
                    '$present',
                  ),

                  _summaryItem(
                    'Absent',
                    '$absent',
                  ),

                  _summaryItem(
                    'Late',
                    '$late',
                  ),

                  _summaryItem(
                    'Leave',
                    '$leave',
                  ),

                  _summaryItem(
                    'Attendance',
                    '${attendancePercentage.toStringAsFixed(1)}%',
                  ),
                ],
              ),
            ),

            pw.SizedBox(
              height: 14,
            ),

            // ==========================================
            // ATTENDANCE TABLE
            // ==========================================

            pw.TableHelper
                .fromTextArray(
              headers: const [
                'S.No',
                'Admission No.',
                'Roll No.',
                'Student Name',
                'Status',
                'Remarks',
              ],

              data:
                  tableData,

              headerDecoration:
                  const pw.BoxDecoration(
                color:
                    PdfColors.grey300,
              ),

              headerStyle:
                  pw.TextStyle(
                fontSize: 9,
                fontWeight:
                    pw.FontWeight.bold,
              ),

              cellStyle:
                  const pw.TextStyle(
                fontSize: 8,
              ),

              cellPadding:
                  const pw.EdgeInsets
                      .symmetric(
                horizontal: 5,
                vertical: 5,
              ),

              border:
                  pw.TableBorder.all(
                color:
                    PdfColors.grey400,
                width: 0.5,
              ),

              columnWidths: {
                0:
                    const pw.FixedColumnWidth(
                  35,
                ),

                1:
                    const pw.FlexColumnWidth(
                  1.25,
                ),

                2:
                    const pw.FlexColumnWidth(
                  0.9,
                ),

                3:
                    const pw.FlexColumnWidth(
                  2.2,
                ),

                4:
                    const pw.FlexColumnWidth(
                  1.0,
                ),

                5:
                    const pw.FlexColumnWidth(
                  2.5,
                ),
              },

              cellAlignments: {
                0:
                    pw.Alignment
                        .center,
                1:
                    pw.Alignment
                        .centerLeft,
                2:
                    pw.Alignment
                        .center,
                3:
                    pw.Alignment
                        .centerLeft,
                4:
                    pw.Alignment
                        .center,
                5:
                    pw.Alignment
                        .centerLeft,
              },

              headerAlignments: {
                0:
                    pw.Alignment
                        .center,
                1:
                    pw.Alignment
                        .centerLeft,
                2:
                    pw.Alignment
                        .center,
                3:
                    pw.Alignment
                        .centerLeft,
                4:
                    pw.Alignment
                        .center,
                5:
                    pw.Alignment
                        .centerLeft,
              },
            ),

            pw.SizedBox(
              height: 24,
            ),

            // ==========================================
            // SIGNATURES
            // ==========================================

            pw.Row(
              mainAxisAlignment:
                  pw.MainAxisAlignment
                      .spaceBetween,
              children: [
                _signatureBox(
                  'Class Teacher',
                ),

                _signatureBox(
                  'Attendance In-Charge',
                ),

                _signatureBox(
                  'Principal / Head',
                ),
              ],
            ),

            pw.SizedBox(
              height: 12,
            ),

            pw.Align(
              alignment:
                  pw.Alignment
                      .centerRight,
              child:
                  pw.Text(
                'Computer-generated attendance report',
                style:
                    const pw.TextStyle(
                  fontSize: 7,
                  color:
                      PdfColors.grey600,
                ),
              ),
            ),
          ];
        },
      ),
    );

    return pdf.save();
  }

  // =====================================================
  // SAVE PDF TO DOWNLOADS
  // =====================================================

  Future<String> saveDailyAttendancePdf({
    required int classId,
    int? sectionId,
    required DateTime date,
  }) async {
    final bytes =
        await generateDailyAttendancePdf(
      classId: classId,
      sectionId: sectionId,
      date: date,
    );

    final db =
        await AppDatabase.instance.database;

    final classRows =
        await db.query(
      'school_classes',
      columns: [
        'class_name',
      ],
      where: 'id = ?',
      whereArgs: [
        classId,
      ],
      limit: 1,
    );

    String className =
        'Class';

    if (classRows.isNotEmpty) {
      final value =
          classRows.first[
                      'class_name']
                  ?.toString()
                  .trim() ??
              '';

      if (value.isNotEmpty) {
        className =
            value;
      }
    }

    String sectionName = '';

    if (sectionId != null &&
        sectionId > 0) {
      final sectionRows =
          await db.query(
        'class_sections',
        columns: [
          'section_name',
        ],
        where: 'id = ?',
        whereArgs: [
          sectionId,
        ],
        limit: 1,
      );

      if (sectionRows.isNotEmpty) {
        sectionName =
            sectionRows.first[
                        'section_name']
                    ?.toString()
                    .trim() ??
                '';
      }
    }

    final dateText =
        AttendanceService.instance
            .formatDate(
      date,
    );

    final safeClass =
        _safeFileName(
      className,
    );

    final safeSection =
        sectionName.isEmpty
            ? 'All_Sections'
            : _safeFileName(
                sectionName,
              );

    final fileName =
        'Attendance_${safeClass}_${safeSection}_$dateText.pdf';

    Directory? directory =
        await getDownloadsDirectory();

    directory ??=
        await getApplicationDocumentsDirectory();

    final file =
        File(
      '${directory.path}${Platform.pathSeparator}$fileName',
    );

    await file.writeAsBytes(
      bytes,
      flush: true,
    );

    return file.path;
  }

  // =====================================================
  // PRINT / SAVE USING WINDOWS PRINT DIALOG
  // =====================================================

  Future<void> printDailyAttendancePdf({
    required int classId,
    int? sectionId,
    required DateTime date,
  }) async {
    final bytes =
        await generateDailyAttendancePdf(
      classId: classId,
      sectionId: sectionId,
      date: date,
    );

    await Printing.layoutPdf(
      name:
          'Student Attendance',
      onLayout: (
        format,
      ) async {
        return bytes;
      },
    );
  }

  // =====================================================
  // SHARE PDF
  // =====================================================

  Future<void> shareDailyAttendancePdf({
    required int classId,
    int? sectionId,
    required DateTime date,
  }) async {
    final bytes =
        await generateDailyAttendancePdf(
      classId: classId,
      sectionId: sectionId,
      date: date,
    );

    final fileName =
        'attendance_${AttendanceService.instance.formatDate(date)}.pdf';

    await Printing.sharePdf(
      bytes: bytes,
      filename: fileName,
    );
  }

  // =====================================================
  // PDF HEADER
  // =====================================================

  pw.Widget _buildPdfHeader({
    required String schoolName,
    required String schoolAddress,
    required String schoolPhone,
    required String className,
    required String sectionName,
    required DateTime date,
  }) {
    return pw.Column(
      children: [
        pw.Row(
          crossAxisAlignment:
              pw.CrossAxisAlignment.start,
          children: [
            // ==========================================
            // SIMPLE SCHOOL ICON / LOGO PLACEHOLDER
            // ==========================================

            pw.Container(
              width: 54,
              height: 54,
              alignment:
                  pw.Alignment.center,
              decoration:
                  pw.BoxDecoration(
                border:
                    pw.Border.all(
                  color:
                      PdfColors.grey500,
                ),
                borderRadius:
                    const pw.BorderRadius
                        .all(
                  pw.Radius.circular(
                    6,
                  ),
                ),
              ),
              child:
                  pw.Text(
                'SCHOOL',
                textAlign:
                    pw.TextAlign.center,
                style:
                    pw.TextStyle(
                  fontSize: 8,
                  fontWeight:
                      pw.FontWeight.bold,
                ),
              ),
            ),

            pw.SizedBox(
              width: 12,
            ),

            pw.Expanded(
              child:
                  pw.Column(
                crossAxisAlignment:
                    pw.CrossAxisAlignment
                        .start,
                children: [
                  pw.Text(
                    schoolName,
                    style:
                        pw.TextStyle(
                      fontSize: 18,
                      fontWeight:
                          pw.FontWeight.bold,
                    ),
                  ),

                  if (schoolAddress
                      .isNotEmpty) ...[
                    pw.SizedBox(
                      height: 2,
                    ),

                    pw.Text(
                      schoolAddress,
                      style:
                          const pw.TextStyle(
                        fontSize: 8,
                        color:
                            PdfColors.grey700,
                      ),
                    ),
                  ],

                  if (schoolPhone
                      .isNotEmpty) ...[
                    pw.SizedBox(
                      height: 2,
                    ),

                    pw.Text(
                      'Contact: $schoolPhone',
                      style:
                          const pw.TextStyle(
                        fontSize: 8,
                        color:
                            PdfColors.grey700,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            pw.Column(
              crossAxisAlignment:
                  pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  'STUDENT ATTENDANCE SHEET',
                  style:
                      pw.TextStyle(
                    fontSize: 13,
                    fontWeight:
                        pw.FontWeight.bold,
                  ),
                ),

                pw.SizedBox(
                  height: 5,
                ),

                pw.Text(
                  'Date: ${AttendanceService.instance.formatDate(date)}',
                  style:
                      const pw.TextStyle(
                    fontSize: 9,
                  ),
                ),

                pw.Text(
                  'Class: $className',
                  style:
                      const pw.TextStyle(
                    fontSize: 9,
                  ),
                ),

                pw.Text(
                  'Section: $sectionName',
                  style:
                      const pw.TextStyle(
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ],
        ),

        pw.SizedBox(
          height: 8,
        ),

        pw.Divider(
          thickness: 1,
          color:
              PdfColors.grey600,
        ),
      ],
    );
  }

  // =====================================================
  // PDF FOOTER
  // =====================================================

  pw.Widget _buildPdfFooter(
    pw.Context context,
  ) {
    return pw.Container(
      alignment:
          pw.Alignment.centerRight,
      margin:
          const pw.EdgeInsets.only(
        top: 8,
      ),
      child:
          pw.Text(
        'Page ${context.pageNumber} of ${context.pagesCount}',
        style:
            const pw.TextStyle(
          fontSize: 7,
          color:
              PdfColors.grey600,
        ),
      ),
    );
  }

  // =====================================================
  // SUMMARY ITEM
  // =====================================================

  pw.Widget _summaryItem(
    String title,
    String value,
  ) {
    return pw.Column(
      children: [
        pw.Text(
          title,
          style:
              const pw.TextStyle(
            fontSize: 8,
            color:
                PdfColors.grey700,
          ),
        ),

        pw.SizedBox(
          height: 2,
        ),

        pw.Text(
          value,
          style:
              pw.TextStyle(
            fontSize: 11,
            fontWeight:
                pw.FontWeight.bold,
          ),
        ),
      ],
    );
  }

  // =====================================================
  // SIGNATURE BOX
  // =====================================================

  pw.Widget _signatureBox(
    String title,
  ) {
    return pw.Container(
      width: 150,
      child:
          pw.Column(
        children: [
          pw.SizedBox(
            height: 24,
          ),

          pw.Container(
            height: 0.5,
            color:
                PdfColors.grey600,
          ),

          pw.SizedBox(
            height: 4,
          ),

          pw.Text(
            title,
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
  // STUDENT NAME
  // =====================================================

  String _studentName(
    Map<String, Object?> row,
  ) {
    final fullName =
        row['student_name']
                ?.toString()
                .trim() ??
            '';

    if (fullName.isNotEmpty) {
      return fullName;
    }

    final firstName =
        row['student_first_name']
                ?.toString()
                .trim() ??
            '';

    final lastName =
        row['student_last_name']
                ?.toString()
                .trim() ??
            '';

    final result =
        [
      firstName,
      lastName,
    ].where(
      (item) =>
          item.isNotEmpty,
    ).join(' ');

    return result.isEmpty
        ? 'Unknown Student'
        : result;
  }

  // =====================================================
  // STATUS
  // =====================================================

  String _statusLabel(
    String value,
  ) {
    switch (
        value.trim().toLowerCase()) {
      case 'present':
        return 'Present';

      case 'absent':
        return 'Absent';

      case 'late':
        return 'Late';

      case 'leave':
        return 'Leave';

      default:
        return value.isEmpty
            ? '-'
            : value;
    }
  }

  // =====================================================
  // FIRST AVAILABLE TEXT
  // =====================================================

  String _firstAvailableText(
    Map<String, Object?> row,
    List<String> keys, {
    required String fallback,
  }) {
    for (final key in keys) {
      final value =
          row[key]
                  ?.toString()
                  .trim() ??
              '';

      if (value.isNotEmpty) {
        return value;
      }
    }

    return fallback;
  }

  // =====================================================
  // SAFE FILE NAME
  // =====================================================

  String _safeFileName(
    String value,
  ) {
    final cleaned =
        value
            .trim()
            .replaceAll(
              RegExp(
                r'[<>:"/\\|?*]',
              ),
              '',
            )
            .replaceAll(
              RegExp(
                r'\s+',
              ),
              '_',
            );

    return cleaned.isEmpty
        ? 'Report'
        : cleaned;
  }
}