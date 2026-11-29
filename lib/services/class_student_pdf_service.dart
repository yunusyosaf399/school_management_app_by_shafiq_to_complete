import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../database/app_database.dart';

class ClassStudentPdfService {
  ClassStudentPdfService._();

  static final ClassStudentPdfService instance =
      ClassStudentPdfService._();

  // =====================================================
  // GENERATE CLASS STUDENT SHEET
  // =====================================================

  Future<Uint8List> generateClassStudentPdf({
    required int classId,
    int? sectionId,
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
      school = schoolRows.first;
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

    List<Map<String, Object?>> students;

    if (sectionName.isEmpty) {
      students =
          await db.query(
        'students',
        where: '''
          school_id = ?
          AND class_name = ?
          AND status = 'active'
          AND deleted_at IS NULL
        ''',
        whereArgs: [
          schoolId,
          className,
        ],
        orderBy: '''
          roll_no COLLATE NOCASE ASC,
          student_first_name COLLATE NOCASE ASC
        ''',
      );
    } else {
      students =
          await db.query(
        'students',
        where: '''
          school_id = ?
          AND class_name = ?
          AND section = ?
          AND status = 'active'
          AND deleted_at IS NULL
        ''',
        whereArgs: [
          schoolId,
          className,
          sectionName,
        ],
        orderBy: '''
          roll_no COLLATE NOCASE ASC,
          student_first_name COLLATE NOCASE ASC
        ''',
      );
    }

    if (students.isEmpty) {
      throw Exception(
        'No active students were found for this class or section.',
      );
    }

    // ===================================================
    // TABLE DATA
    // ===================================================

    final tableData =
        <List<String>>[];

    for (int i = 0;
        i < students.length;
        i++) {
      final student =
          students[i];

      tableData.add(
        [
          '${i + 1}',

          _textOrDash(
            student['admission_no'],
          ),

          _textOrDash(
            student['roll_no'],
          ),

          _studentName(
            student,
          ),

          _fatherName(
            student,
          ),

          _textOrDash(
            student['gender'],
          ),

          _contactNumber(
            student,
          ),

          _whatsappNumber(
            student,
          ),

          '',
        ],
      );
    }

    // ===================================================
    // PDF
    // ===================================================

    final pdf =
        pw.Document(
      title:
          'Class Student Sheet - $className',
      author:
          schoolName,
      subject:
          'Class Student List',
      creator:
          'School Management System',
    );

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
            22,
            22,
            22,
            28,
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
              height: 12,
            ),

            pw.TableHelper.fromTextArray(
              headers: const [
                'S.No',
                'Admission No.',
                'Roll No.',
                'Student Name',
                'Father Name',
                'Gender',
                'Contact',
                'WhatsApp',
                'Signature / Remarks',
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
                fontSize: 8,
                fontWeight:
                    pw.FontWeight.bold,
              ),

              cellStyle:
                  const pw.TextStyle(
                fontSize: 7.5,
              ),

              cellPadding:
                  const pw.EdgeInsets
                      .symmetric(
                horizontal: 4,
                vertical: 6,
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
                  30,
                ),

                1:
                    const pw.FlexColumnWidth(
                  1.0,
                ),

                2:
                    const pw.FlexColumnWidth(
                  0.7,
                ),

                3:
                    const pw.FlexColumnWidth(
                  1.7,
                ),

                4:
                    const pw.FlexColumnWidth(
                  1.7,
                ),

                5:
                    const pw.FlexColumnWidth(
                  0.7,
                ),

                6:
                    const pw.FlexColumnWidth(
                  1.2,
                ),

                7:
                    const pw.FlexColumnWidth(
                  1.2,
                ),

                8:
                    const pw.FlexColumnWidth(
                  1.7,
                ),
              },

              cellAlignments: {
                0:
                    pw.Alignment.center,
                1:
                    pw.Alignment.center,
                2:
                    pw.Alignment.center,
                3:
                    pw.Alignment.centerLeft,
                4:
                    pw.Alignment.centerLeft,
                5:
                    pw.Alignment.center,
                6:
                    pw.Alignment.centerLeft,
                7:
                    pw.Alignment.centerLeft,
                8:
                    pw.Alignment.centerLeft,
              },

              headerAlignments: {
                0:
                    pw.Alignment.center,
                1:
                    pw.Alignment.center,
                2:
                    pw.Alignment.center,
                3:
                    pw.Alignment.centerLeft,
                4:
                    pw.Alignment.centerLeft,
                5:
                    pw.Alignment.center,
                6:
                    pw.Alignment.centerLeft,
                7:
                    pw.Alignment.centerLeft,
                8:
                    pw.Alignment.centerLeft,
              },
            ),

            pw.SizedBox(
              height: 24,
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
                  'Office In-Charge',
                ),

                _signatureLine(
                  'Principal / Head',
                ),
              ],
            ),

            pw.SizedBox(
              height: 12,
            ),

            pw.Align(
              alignment:
                  pw.Alignment.centerRight,
              child:
                  pw.Text(
                'Computer-generated class student sheet',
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
  // SAVE TO DOWNLOADS
  // =====================================================

  Future<String> saveClassStudentPdf({
    required int classId,
    int? sectionId,
  }) async {
    final bytes =
        await generateClassStudentPdf(
      classId: classId,
      sectionId: sectionId,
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
      className =
          classRows.first[
                      'class_name']
                  ?.toString()
                  .trim() ??
              'Class';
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
        'Class_Student_Sheet_'
        '${_safeFileName(className)}_'
        '${_safeFileName(sectionName)}.pdf';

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
  // PRINT
  // =====================================================

  Future<void> printClassStudentPdf({
    required int classId,
    int? sectionId,
  }) async {
    final bytes =
        await generateClassStudentPdf(
      classId: classId,
      sectionId: sectionId,
    );

    await Printing.layoutPdf(
      name:
          'Class Student Sheet',
      onLayout: (
        format,
      ) async {
        return bytes;
      },
    );
  }

  // =====================================================
  // SHARE
  // =====================================================

  Future<void> shareClassStudentPdf({
    required int classId,
    int? sectionId,
  }) async {
    final bytes =
        await generateClassStudentPdf(
      classId: classId,
      sectionId: sectionId,
    );

    await Printing.sharePdf(
      bytes:
          bytes,
      filename:
          'class_student_sheet.pdf',
    );
  }

  // =====================================================
  // HEADER
  // =====================================================

  pw.Widget _buildHeader({
    required String schoolName,
    required String schoolAddress,
    required String schoolPhone,
    required String className,
    required String sectionName,
    required int totalStudents,
  }) {
    final displayedSection =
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
                  'CLASS STUDENT SHEET',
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
                  'Class: $className',
                  style:
                      const pw.TextStyle(
                    fontSize: 9,
                  ),
                ),

                pw.Text(
                  'Section: $displayedSection',
                  style:
                      const pw.TextStyle(
                    fontSize: 9,
                  ),
                ),

                pw.Text(
                  'Total Students: $totalStudents',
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
  // SIGNATURE
  // =====================================================

  pw.Widget _signatureLine(
    String title,
  ) {
    return pw.SizedBox(
      width: 150,
      child: pw.Column(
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
    Map<String, Object?> student,
  ) {
    final oldName =
        student['student_name']
                ?.toString()
                .trim() ??
            '';

    if (oldName.isNotEmpty) {
      return oldName;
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
      (item) =>
          item.isNotEmpty,
    ).join(' ');

    return name.isEmpty
        ? '-'
        : name;
  }

  // =====================================================
  // FATHER NAME
  // =====================================================

  String _fatherName(
    Map<String, Object?> student,
  ) {
    final oldName =
        student['father_name']
                ?.toString()
                .trim() ??
            '';

    if (oldName.isNotEmpty) {
      return oldName;
    }

    final first =
        student['father_first_name']
                ?.toString()
                .trim() ??
            '';

    final last =
        student['father_last_name']
                ?.toString()
                .trim() ??
            '';

    final name =
        [
      first,
      last,
    ].where(
      (item) =>
          item.isNotEmpty,
    ).join(' ');

    return name.isEmpty
        ? '-'
        : name;
  }

  // =====================================================
  // CONTACT
  // =====================================================

  String _contactNumber(
    Map<String, Object?> student,
  ) {
    final phone =
        student['phone']
                ?.toString()
                .trim() ??
            '';

    if (phone.isNotEmpty) {
      return phone;
    }

    final emergency =
        student['emergency_phone']
                ?.toString()
                .trim() ??
            '';

    return emergency.isEmpty
        ? '-'
        : emergency;
  }

  // =====================================================
  // WHATSAPP
  // =====================================================

  String _whatsappNumber(
    Map<String, Object?> student,
  ) {
    final whatsapp =
        student['whatsapp_number']
                ?.toString()
                .trim() ??
            '';

    return whatsapp.isEmpty
        ? '-'
        : whatsapp;
  }

  // =====================================================
  // TEXT OR DASH
  // =====================================================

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

  // =====================================================
  // SCHOOL TEXT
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