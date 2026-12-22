import 'dart:convert';
import 'dart:typed_data';

class SchoolProfile {
  const SchoolProfile({
    required this.name,
    this.address = '',
    this.phone = '',
    this.email = '',
    this.registrationYear,
    this.logo,
  });

  factory SchoolProfile.fromMap(Map<String, Object?> row) {
    final name = _text(row['school_name']);
    return SchoolProfile(
      name: name,
      address: _text(row['address']),
      phone: _text(row['phone']),
      email: _text(row['email']),
      registrationYear: row['registration_year'] as String?,
      logo: row['logo_base64'] as String?,
    );
  }

  static const columns =
      'id,school_name,address,phone,email,registration_year,logo_base64';
  static const maxLogoBytes = 256 * 1024;

  final String name;
  final String address;
  final String phone;
  final String email;
  final String? registrationYear;
  final String? logo;

  static String defaultAcademicYear() {
    final year = DateTime.now().year;
    return '$year-${year + 1}';
  }

  static bool validAcademicYear(String value) {
    if (!RegExp(r'^\d{4}-\d{4}$').hasMatch(value)) return false;
    return int.parse(value.substring(5)) ==
        int.parse(value.substring(0, 4)) + 1;
  }

  Map<String, String> get contactFields => {
    'school_name': name,
    'address': address,
    'phone': phone,
    'email': email,
  };

  Map<String, Object?> get registrationFields => {
    ...contactFields,
    'registration_year': registrationYear,
  };

  Uint8List? get logoBytes {
    final encoded = logo;
    if (encoded == null ||
        encoded.isEmpty ||
        encoded.length > ((maxLogoBytes + 2) ~/ 3) * 4) {
      return null;
    }
    try {
      final bytes = base64Decode(encoded);
      return bytes.length <= maxLogoBytes && isLogoImage(bytes) ? bytes : null;
    } on FormatException {
      return null;
    }
  }

  static bool isLogoImage(Uint8List bytes) {
    if (bytes.length < 8) return false;
    const png = [137, 80, 78, 71, 13, 10, 26, 10];
    return List.generate(
          8,
          (i) => bytes[i] == png[i],
        ).every((match) => match) ||
        (bytes[0] == 255 && bytes[1] == 216 && bytes[2] == 255);
  }

  static String _text(Object? value) => value?.toString().trim() ?? '';
}
