import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/school_profile.dart';
import '../database/app_database.dart';

class SchoolPdfBranding {
  SchoolPdfBranding(this.profile) : logo = _image(profile);

  factory SchoolPdfBranding.fromRow(Map<String, Object?>? row) =>
      SchoolPdfBranding(SchoolProfile.fromMap(row ?? const {}));

  static Future<SchoolPdfBranding> load({AppDatabase? database}) async =>
      SchoolPdfBranding.fromRow(
        await (database ?? AppDatabase.instance).getSchoolForSync(),
      );

  final SchoolProfile profile;
  final pw.MemoryImage? logo;
  String get name => profile.name.isEmpty ? 'School' : profile.name;

  static pw.MemoryImage? _image(SchoolProfile profile) {
    final bytes = profile.logoBytes;
    if (bytes == null) return null;
    try {
      return pw.MemoryImage(bytes);
    } catch (_) {
      // A damaged legacy image must not prevent a school from printing.
      return null;
    }
  }

  pw.Widget header({bool compact = false}) {
    final phone = profile.phone;
    final email = profile.email;
    const detailStyle = pw.TextStyle(fontSize: 8.5, color: PdfColors.grey800);
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        if (logo != null) ...[
          pw.Image(
            logo!,
            width: compact ? 28 : 48,
            height: compact ? 28 : 48,
            fit: pw.BoxFit.contain,
          ),
          pw.SizedBox(width: 10),
        ],
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                name,
                style: pw.TextStyle(
                  fontSize: compact ? 12 : 17,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              if (profile.address.isNotEmpty)
                pw.Text(profile.address, style: detailStyle),
              if (phone.isNotEmpty)
                pw.Text('Phone: $phone', style: detailStyle),
              if (email.isNotEmpty)
                pw.Text('Email: $email', style: detailStyle),
            ],
          ),
        ),
      ],
    );
  }
}
