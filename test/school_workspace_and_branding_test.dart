import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:school_management/core/school_profile.dart';
import 'package:school_management/database/app_database.dart';
import 'package:school_management/services/school_pdf_branding.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'an owned legacy school retains its records and other schools are isolated',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'school_workspaces_test_',
      );
      final paths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _TestPaths(directory.path);
      addTearDown(() async {
        AppDatabase.setActive(null);
        PathProviderPlatform.instance = paths;
        await directory.delete(recursive: true);
      });

      const legacyId = 'c1ff7598-3872-4c46-9eb3-2b9cb60ca573';
      const otherId = 'a404d521-a2db-441c-b6bf-321851615e55';

      Future<void> seed(AppDatabase workspace, String id, String name) =>
          workspace.createInitialSchool(
            existingSchoolSyncId: id,
            schoolName: name,
            academicYear: '2026-2027',
            address: '',
            phone: '',
            email: '',
            adminName: 'Test',
            username: 'test',
            password: 'test-only',
          );

      final legacy = AppDatabase.instance;
      final legacyDb = await legacy.database;
      addTearDown(legacyDb.close);
      await seed(legacy, legacyId, 'Old school');
      await legacyDb.execute('CREATE TABLE legacy_record (value TEXT)');
      await legacyDb.insert('legacy_record', {'value': 'keep'});

      final other = await AppDatabase.forOwnedSchool(otherId);
      final otherDb = await other.database;
      addTearDown(otherDb.close);
      expect(await other.getSchoolSyncId(), isNull);
      await seed(other, otherId, 'Other school');
      final logo = base64Encode(_samplePng());
      await other.cacheSchoolProfile(
        otherId,
        SchoolProfile(name: 'Other school', address: 'School Road', logo: logo),
      );
      expect((await other.getSchoolForSync())?['logo_base64'], logo);
      expect((await other.getSchoolForSync())?['address'], 'School Road');

      final recovered = await AppDatabase.forOwnedSchool(legacyId);
      expect(recovered, same(legacy));
      expect(
        (await (await recovered.database).query(
          'legacy_record',
        )).single['value'],
        'keep',
      );
      expect(await otherDb.query('schools', columns: ['school_name']), [
        {'school_name': 'Other school'},
      ]);

      final started = other.inScope(() async {
        await Future<void>.delayed(Duration.zero);
        return AppDatabase.instance.getSchoolSyncId();
      });
      AppDatabase.setActive(legacy);
      expect(await started, otherId);
      expect(await AppDatabase.instance.getSchoolSyncId(), legacyId);
    },
  );

  for (final fixture in [
    (version: 9, hasLogo: false, suffix: '91'),
    (version: 10, hasLogo: false, suffix: '01'),
    (version: 10, hasLogo: true, suffix: '02'),
  ]) {
    test(
      'opens version ${fixture.version} with logo column: ${fixture.hasLogo}',
      () async {
        final directory = await Directory.systemTemp.createTemp('school_schema_');
        final paths = PathProviderPlatform.instance;
        PathProviderPlatform.instance = _TestPaths(directory.path);
        addTearDown(() async {
          PathProviderPlatform.instance = paths;
          await directory.delete(recursive: true);
        });

        sqfliteFfiInit();
        final id = '7fba5916-06f2-40df-aa2e-204e1d3371${fixture.suffix}';
        final file = p.join(directory.path, 'school_$id.db');
        final logo = base64Encode(_samplePng());
        final old = await databaseFactoryFfi.openDatabase(
          file,
          options: OpenDatabaseOptions(
            version: fixture.version,
            onCreate: (db, _) async {
              await db.execute('''
                CREATE TABLE schools (
                  id INTEGER PRIMARY KEY, sync_id TEXT NOT NULL UNIQUE,
                  school_name TEXT NOT NULL, address TEXT, phone TEXT,
                  email TEXT, deleted_at TEXT
                  ${fixture.hasLogo ? ', logo_base64 TEXT' : ''}
                )
              ''');
              await db.insert('schools', {
                'id': 7,
                'sync_id': id,
                'school_name': 'Registered school',
                if (fixture.hasLogo) 'logo_base64': logo,
              });
              await db.execute('CREATE TABLE fee_payments (amount INTEGER)');
              await db.insert('fee_payments', {'amount': 1200});
            },
          ),
        );
        await old.close();

        final workspace = await AppDatabase.forOwnedSchool(id);
        final db = await workspace.database;
        addTearDown(db.close);
        expect(await db.getVersion(), 11);
        final saved = await workspace.getSchoolForSync();
        expect(saved?['id'], 7);
        expect(saved?['logo_base64'], fixture.hasLogo ? logo : null);
        await workspace.cacheSchoolProfile(
          id,
          SchoolProfile(name: 'Registered school', logo: logo),
        );
        expect((await workspace.getSchoolForSync())?['logo_base64'], logo);
        expect((await db.query('fee_payments')).single['amount'], 1200);
      },
    );
  }

  test(
    'school branding embeds the stored logo and omits malformed logos',
    () async {
      final png = _samplePng();
      final branding = SchoolPdfBranding.fromRow({
        'school_name': 'Example Academy',
        'address': '42 School Road',
        'phone': '01234',
        'email': 'office@example.org',
        'logo_base64': base64Encode(png),
      });
      expect(branding.name, 'Example Academy');
      expect(branding.profile.address, '42 School Road');
      expect(branding.profile.phone, '01234');
      expect(branding.profile.email, 'office@example.org');
      expect(branding.logo, isNotNull);
      final document = pw.Document();
      document.addPage(pw.Page(build: (_) => branding.header()));
      expect(latin1.decode(await document.save()), matches(RegExp(r'/Subtype\s*/Image\b')));
      expect(
        SchoolPdfBranding.fromRow({'logo_base64': 'invalid-base64'}).logo,
        isNull,
      );
    },
  );
}

Uint8List _samplePng() => base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFklEQVR4nGNg2GCRMOEXA8MBjwCBBQAh5gTbt31NQgAAAABJRU5ErkJggg==',
);
