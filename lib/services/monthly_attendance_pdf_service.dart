import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../database/app_database.dart';
import 'attendance_service.dart';

class MonthlyAttendancePdfService {
  MonthlyAttendancePdfService._();

  static final MonthlyAttendancePdfService instance =
      MonthlyAttendancePdfService._();

  // =====================================================
  // GENERATE MONTHLY REGISTER
  // =====================================================

  Future<Uint8List> generateMonthlyAttendancePdf({
    required int classId,
    int? sectionId,
    required int year,
    required int month,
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

    if (month < 1 || month > 12) {
      throw Exception(
        'Invalid month.',
      );
    }

    // ===================================================
    // MONTH RANGE
    // ===================================================

    final firstDate =
        DateTime(
      year,
      month,
      1,
    );

    final lastDate =
        DateTime(
      year,
      month + 1,
      0,
    );

    final daysInMonth =
        lastDate.day;

    // ===================================================
    // SCHOOL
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
    // CLASS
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
    // SECTION
    // ===================================================

    String sectionName = '';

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
        sectionName =
            sectionRows.first[
                        'section_name']
                    ?.toString()
                    .trim() ??
                '';
      }
    }

    // ===================================================
    // STUDENTS
    // ===================================================

    final students =
        await AttendanceService.instance
            .getStudentsForAttendance(
      classId: classId,
      sectionId:
          sectionId != null &&
                  sectionId > 0
              ? sectionId
              : null,
    );

    if (students.isEmpty) {
      throw Exception(
        'No active students were found for this class or section.',
      );
    }

    // ===================================================
    // MONTH ATTENDANCE
    // ===================================================

    final attendanceRows =
        await AttendanceService.instance
            .getAttendanceHistory(
      fromDate: firstDate,
      toDate: lastDate,
      classId: classId,
      sectionId:
          sectionId != null &&
                  sectionId > 0
              ? sectionId
              : null,
    );

    // studentId -> day -> status
    final attendanceMap =
        <int, Map<int, String>>{};

    for (final row
        in attendanceRows) {
      final studentId =
          _toInt(
        row['student_id'],
      );

      if (studentId == null) {
        continue;
      }

      final dateText =
          row['attendance_date']
                  ?.toString()
                  .trim() ??
              '';

      final date =
          DateTime.tryParse(
        dateText,
      );

      if (date == null) {
        continue;
      }

      final status =
          row['status']
                  ?.toString()
                  .trim()
                  .toLowerCase() ??
              '';

      attendanceMap.putIfAbsent(
        studentId,
        () => <int, String>{},
      );

      attendanceMap[studentId]![
              date.day] =
          status;
    }

    // ===================================================
    // TABLE HEADERS
    // ===================================================

    final headers =
        <String>[
      'S.No',
      'Roll',
      'Student Name',
    ];

    for (int day = 1;
        day <= daysInMonth;
        day++) {
      headers.add(
        '$day',
      );
    }

    headers.addAll(
      [
        'P',
        'A',
        'L',
        'LV',
        'Marked',
        '%',
      ],
    );

    // ===================================================
    // TABLE DATA
    // ===================================================

    final tableData =
        <List<String>>[];

    for (int index = 0;
        index < students.length;
        index++) {
      final student =
          students[index];

      final studentId =
          _toInt(
        student['id'],
      );

      if (studentId == null) {
        continue;
      }

      final studentAttendance =
          attendanceMap[
                  studentId] ??
              <int, String>{};

      int present = 0;
      int absent = 0;
      int late = 0;
      int leave = 0;

      final row =
          <String>[
        '${index + 1}',
        _textOrDash(
          student['roll_no'],
        ),
        _studentName(
          student,
        ),
      ];

      for (int day = 1;
          day <= daysInMonth;
          day++) {
        final status =
            studentAttendance[
                    day] ??
                '';

        row.add(
          _statusCode(
            status,
          ),
        );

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

      final marked =
          present +
              absent +
              late +
              leave;

      final percentage =
          marked == 0
              ? 0.0
              : ((present + late) /
                      marked) *
                  100;

      row.addAll(
        [
          '$present',
          '$absent',
          '$late',
          '$leave',
          '$marked',
          '${percentage.toStringAsFixed(1)}%',
        ],
      );

      tableData.add(
        row,
      );
    }

    // ===================================================
    // CLASS SUMMARY
    // ===================================================

    int classPresent = 0;
    int classAbsent = 0;
    int classLate = 0;
    int classLeave = 0;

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
          classPresent++;
          break;

        case 'absent':
          classAbsent++;
          break;

        case 'late':
          classLate++;
          break;

        case 'leave':
          classLeave++;
          break;
      }
    }

    final classMarked =
        classPresent +
            classAbsent +
            classLate +
            classLeave;

    final classPercentage =
        classMarked == 0
            ? 0.0
            : ((classPresent +
                        classLate) /
                    classMarked) *
                100;

    // ===================================================
    // PDF
    // ===================================================

    final pdf =
        pw.Document(
      title:
          'Monthly Attendance Register - $className',
      author:
          schoolName,
      subject:
          'Monthly Student Attendance Register',
      creator:
          'School Management System',
    );

    pdf.addPage(
      pw.MultiPage(
        pageTheme:
            pw.PageTheme(
          pageFormat:
              PdfPageFormat
                  .a3
                  .landscape,
          margin:
              const pw.EdgeInsets
                  .fromLTRB(
            18,
            18,
            18,
            24,
          ),
        ),

        header: (
          context,
        ) {
          return _buildHeader(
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
            year:
                year,
            month:
                month,
            totalStudents:
                students.length,
          );
        },

        footer: (
          context,
        ) {
          return _buildFooter(
            context,
          );
        },

        build: (
          context,
        ) {
          return [
            pw.SizedBox(
              height: 8,
            ),

            // ==========================================
            // LEGEND
            // ==========================================

            pw.Container(
              width:
                  double.infinity,
              padding:
                  const pw.EdgeInsets
                      .symmetric(
                horizontal: 8,
                vertical: 5,
              ),
              decoration:
                  const pw.BoxDecoration(
                color:
                    PdfColors.grey100,
              ),
              child:
                  pw.Row(
                children: [
                  pw.Text(
                    'Legend: ',
                    style:
                        pw.TextStyle(
                      fontSize: 7,
                      fontWeight:
                          pw.FontWeight.bold,
                    ),
                  ),

                  pw.Text(
                    'P = Present   '
                    'A = Absent   '
                    'L = Late   '
                    'LV = Leave   '
                    'Blank = Not Marked',
                    style:
                        const pw.TextStyle(
                      fontSize: 7,
                    ),
                  ),
                ],
              ),
            ),

            pw.SizedBox(
              height: 7,
            ),

            // ==========================================
            // REGISTER TABLE
            // ==========================================

            pw.TableHelper.fromTextArray(
              headers:
                  headers,

              data:
                  tableData,

              headerDecoration:
                  const pw.BoxDecoration(
                color:
                    PdfColors.grey300,
              ),

              headerStyle:
                  pw.TextStyle(
                fontSize: 5.7,
                fontWeight:
                    pw.FontWeight.bold,
              ),

              cellStyle:
                  const pw.TextStyle(
                fontSize: 5.5,
              ),

              cellPadding:
                  const pw.EdgeInsets
                      .symmetric(
                horizontal: 1.3,
                vertical: 4,
              ),

              border:
                  pw.TableBorder.all(
                color:
                    PdfColors.grey500,
                width: 0.35,
              ),

              columnWidths:
                  _columnWidths(
                daysInMonth,
              ),

              cellAlignments:
                  _cellAlignments(
                daysInMonth,
              ),

              headerAlignments:
                  _cellAlignments(
                daysInMonth,
              ),
            ),

            pw.SizedBox(
              height: 12,
            ),

            // ==========================================
            // CLASS SUMMARY
            // ==========================================

            pw.Container(
              width:
                  double.infinity,
              padding:
                  const pw.EdgeInsets.all(
                8,
              ),
              decoration:
                  pw.BoxDecoration(
                border:
                    pw.Border.all(
                  color:
                      PdfColors.grey400,
                  width:
                      0.5,
                ),
                color:
                    PdfColors.grey100,
              ),
              child:
                  pw.Row(
                mainAxisAlignment:
                    pw.MainAxisAlignment
                        .spaceAround,
                children: [
                  _summaryItem(
                    'Students',
                    '${students.length}',
                  ),

                  _summaryItem(
                    'Present',
                    '$classPresent',
                  ),

                  _summaryItem(
                    'Absent',
                    '$classAbsent',
                  ),

                  _summaryItem(
                    'Late',
                    '$classLate',
                  ),

                  _summaryItem(
                    'Leave',
                    '$classLeave',
                  ),

                  _summaryItem(
                    'Marked Records',
                    '$classMarked',
                  ),

                  _summaryItem(
                    'Attendance',
                    '${classPercentage.toStringAsFixed(1)}%',
                  ),
                ],
              ),
            ),

            pw.SizedBox(
              height: 22,
            ),

            pw.Row(
              mainAxisAlignment:
                  pw.MainAxisAlignment
                      .spaceBetween,
              children: [
                _signatureLine(
                  'Class Teacher',
                ),

                _signatureLine(
                  'Attendance In-Charge',
                ),

                _signatureLine(
                  'Principal / Head',
                ),
              ],
            ),

            pw.SizedBox(
              height: 10,
            ),

            pw.Align(
              alignment:
                  pw.Alignment.centerRight,
              child:
                  pw.Text(
                'Attendance percentage is calculated from marked attendance records.',
                style:
                    const pw.TextStyle(
                  fontSize: 6,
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
  // SAVE PDF
  // =====================================================

  Future<String> saveMonthlyAttendancePdf({
    required int classId,
    int? sectionId,
    required int year,
    required int month,
  }) async {
    final bytes =
        await generateMonthlyAttendancePdf(
      classId: classId,
      sectionId: sectionId,
      year: year,
      month: month,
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

    String sectionName =
        'All_Sections';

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

    final fileName =
        'Monthly_Attendance_'
        '${_safeFileName(className)}_'
        '${_safeFileName(sectionName)}_'
        '${_monthName(month)}_$year.pdf';

    Directory? directory =
        await getDownloadsDirectory();

    directory ??=
        await getApplicationDocumentsDirectory();

    final file =
        File(
      '${directory.path}'
      '${Platform.pathSeparator}'
      '$fileName',
    );

    await file.writeAsBytes(
      bytes,
      flush: true,
    );

    return file.path;
  }

  // =====================================================
  // PRINT PDF
  // =====================================================

  Future<void> printMonthlyAttendancePdf({
    required int classId,
    int? sectionId,
    required int year,
    required int month,
  }) async {
    final bytes =
        await generateMonthlyAttendancePdf(
      classId: classId,
      sectionId: sectionId,
      year: year,
      month: month,
    );

    await Printing.layoutPdf(
      name:
          'Monthly Attendance Register',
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

  Future<void> shareMonthlyAttendancePdf({
    required int classId,
    int? sectionId,
    required int year,
    required int month,
  }) async {
    final bytes =
        await generateMonthlyAttendancePdf(
      classId: classId,
      sectionId: sectionId,
      year: year,
      month: month,
    );

    await Printing.sharePdf(
      bytes:
          bytes,
      filename:
          'monthly_attendance_${_monthName(month)}_$year.pdf',
    );
  }

  // =====================================================
  // PDF HEADER
  // =====================================================

  pw.Widget _buildHeader({
    required String schoolName,
    required String schoolAddress,
    required String schoolPhone,
    required String className,
    required String sectionName,
    required int year,
    required int month,
    required int totalStudents,
  }) {
    final displaySection =
        sectionName.isEmpty
            ? 'All Sections'
            : sectionName;

    return pw.Column(
      children: [
        pw.Row(
          crossAxisAlignment:
              pw.CrossAxisAlignment.start,
          children: [
            pw.Container(
              width:
                  48,
              height:
                  48,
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
                    5,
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
                  fontSize:
                      7,
                  fontWeight:
                      pw.FontWeight.bold,
                ),
              ),
            ),

            pw.SizedBox(
              width:
                  10,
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
                      fontSize:
                          17,
                      fontWeight:
                          pw.FontWeight.bold,
                    ),
                  ),

                  if (schoolAddress
                      .isNotEmpty)
                    pw.Text(
                      schoolAddress,
                      style:
                          const pw.TextStyle(
                        fontSize:
                            7,
                        color:
                            PdfColors.grey700,
                      ),
                    ),

                  if (schoolPhone
                      .isNotEmpty)
                    pw.Text(
                      'Contact: $schoolPhone',
                      style:
                          const pw.TextStyle(
                        fontSize:
                            7,
                        color:
                            PdfColors.grey700,
                      ),
                    ),
                ],
              ),
            ),

            pw.Column(
              crossAxisAlignment:
                  pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  'MONTHLY ATTENDANCE REGISTER',
                  style:
                      pw.TextStyle(
                    fontSize:
                        12,
                    fontWeight:
                        pw.FontWeight.bold,
                  ),
                ),

                pw.SizedBox(
                  height:
                      3,
                ),

                pw.Text(
                  'Month: ${_monthName(month)} $year',
                  style:
                      const pw.TextStyle(
                    fontSize:
                        8,
                  ),
                ),

                pw.Text(
                  'Class: $className',
                  style:
                      const pw.TextStyle(
                    fontSize:
                        8,
                  ),
                ),

                pw.Text(
                  'Section: $displaySection',
                  style:
                      const pw.TextStyle(
                    fontSize:
                        8,
                  ),
                ),

                pw.Text(
                  'Students: $totalStudents',
                  style:
                      const pw.TextStyle(
                    fontSize:
                        8,
                  ),
                ),
              ],
            ),
          ],
        ),

        pw.SizedBox(
          height:
              6,
        ),

        pw.Divider(
          thickness:
              1,
          color:
              PdfColors.grey600,
        ),
      ],
    );
  }

  // =====================================================
  // FOOTER
  // =====================================================

  pw.Widget _buildFooter(
    pw.Context context,
  ) {
    return pw.Container(
      alignment:
          pw.Alignment.centerRight,
      margin:
          const pw.EdgeInsets.only(
        top:
            6,
      ),
      child:
          pw.Text(
        'Page ${context.pageNumber} of ${context.pagesCount}',
        style:
            const pw.TextStyle(
          fontSize:
              6,
          color:
              PdfColors.grey600,
        ),
      ),
    );
  }

  // =====================================================
  // TABLE WIDTHS
  // =====================================================

  Map<int, pw.TableColumnWidth>
      _columnWidths(
    int daysInMonth,
  ) {
    final widths =
        <int, pw.TableColumnWidth>{};

    widths[0] =
        const pw.FixedColumnWidth(
      25,
    );

    widths[1] =
        const pw.FixedColumnWidth(
      35,
    );

    widths[2] =
        const pw.FixedColumnWidth(
      100,
    );

    for (int i = 0;
        i < daysInMonth;
        i++) {
      widths[i + 3] =
          const pw.FixedColumnWidth(
        17,
      );
    }

    final summaryStart =
        3 + daysInMonth;

    widths[summaryStart] =
        const pw.FixedColumnWidth(
      22,
    );

    widths[summaryStart + 1] =
        const pw.FixedColumnWidth(
      22,
    );

    widths[summaryStart + 2] =
        const pw.FixedColumnWidth(
      22,
    );

    widths[summaryStart + 3] =
        const pw.FixedColumnWidth(
      24,
    );

    widths[summaryStart + 4] =
        const pw.FixedColumnWidth(
      30,
    );

    widths[summaryStart + 5] =
        const pw.FixedColumnWidth(
      36,
    );

    return widths;
  }

  // =====================================================
  // TABLE ALIGNMENTS
  // =====================================================

  Map<int, pw.Alignment>
      _cellAlignments(
    int daysInMonth,
  ) {
    final alignments =
        <int, pw.Alignment>{};

    alignments[0] =
        pw.Alignment.center;

    alignments[1] =
        pw.Alignment.center;

    alignments[2] =
        pw.Alignment.centerLeft;

    final totalColumns =
        3 +
            daysInMonth +
            6;

    for (int i = 3;
        i < totalColumns;
        i++) {
      alignments[i] =
          pw.Alignment.center;
    }

    return alignments;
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
            fontSize:
                6,
            color:
                PdfColors.grey700,
          ),
        ),

        pw.SizedBox(
          height:
              2,
        ),

        pw.Text(
          value,
          style:
              pw.TextStyle(
            fontSize:
                9,
            fontWeight:
                pw.FontWeight.bold,
          ),
        ),
      ],
    );
  }

  // =====================================================
  // SIGNATURE
  // =====================================================

  pw.Widget _signatureLine(
    String title,
  ) {
    return pw.SizedBox(
      width:
          160,
      child:
          pw.Column(
        children: [
          pw.SizedBox(
            height:
                20,
          ),

          pw.Container(
            height:
                0.5,
            color:
                PdfColors.grey600,
          ),

          pw.SizedBox(
            height:
                3,
          ),

          pw.Text(
            title,
            style:
                const pw.TextStyle(
              fontSize:
                  7,
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // STATUS CODE
  // =====================================================

  String _statusCode(
    String status,
  ) {
    switch (
        status.toLowerCase()) {
      case 'present':
        return 'P';

      case 'absent':
        return 'A';

      case 'late':
        return 'L';

      case 'leave':
        return 'LV';

      default:
        return '';
    }
  }

  // =====================================================
  // STUDENT NAME
  // =====================================================

  String _studentName(
    Map<String, Object?> student,
  ) {
    final fullName =
        student['student_name']
                ?.toString()
                .trim() ??
            '';

    if (fullName.isNotEmpty) {
      return fullName;
    }

    final first =
        student['student_first_name']
                ?.toString()
                .trim() ??
            '';

    final last =
        student['student_last_name']
                ?.toString()
                .trim() ??
            '';

    final name =
        [
      first,
      last,
    ].where(
      (value) =>
          value.isNotEmpty,
    ).join(' ');

    return name.isEmpty
        ? '-'
        : name;
  }

  // =====================================================
  // HELPERS
  // =====================================================

  int? _toInt(
    Object? value,
  ) {
    if (value is int) {
      return value;
    }

    if (value is num) {
      return value.toInt();
    }

    return int.tryParse(
      value?.toString() ?? '',
    );
  }

  String _textOrDash(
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

  String _firstAvailableText(
    Map<String, Object?> row,
    List<String> keys, {
    required String fallback,
  }) {
    for (final key
        in keys) {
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

  String _monthName(
    int month,
  ) {
    const months =
        [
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

    if (month < 1 ||
        month > 12) {
      return 'Month';
    }

    return months[
        month - 1];
  }
}