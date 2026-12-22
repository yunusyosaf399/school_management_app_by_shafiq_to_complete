import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../core/school_profile.dart';
import '../database/app_database.dart';

class SchoolAccountService {
  SchoolAccountService(this.client);

  static const draftKey = 'school_registration';
  final SupabaseClient client;

  Future<Map<String, dynamic>?> findOwnedSchool(String owner) => client
      .from('schools')
      .select(SchoolProfile.columns)
      .eq('owner_user_id', owner)
      .isFilter('deleted_at', null)
      .maybeSingle();

  SchoolProfile? registrationDraft(User user) {
    final metadata = user.userMetadata?[draftKey];
    if (metadata is! Map<String, dynamic>) return null;
    final year = metadata['registration_year'];
    if (year is! String || !SchoolProfile.validAcademicYear(year)) return null;
    final draft = SchoolProfile.fromMap({...metadata, 'logo_base64': null});
    if (draft.name.isEmpty ||
        draft.name.length > 120 ||
        draft.address.length > 240 ||
        draft.phone.length > 50 ||
        draft.email.length > 160)
      return null;
    return draft;
  }

  Future<Map<String, dynamic>> register(
    String owner,
    SchoolProfile draft,
  ) async {
    _checkOwnerSession(owner);
    try {
      return await client
          .from('schools')
          .insert({...draft.registrationFields, 'owner_user_id': owner})
          .select(SchoolProfile.columns)
          .single();
    } on PostgrestException catch (error) {
      // The active-owner unique index makes registration safe to retry.
      if (error.code != '23505') rethrow;
      _checkOwnerSession(owner);
      final existing = await findOwnedSchool(owner);
      if (existing == null) rethrow;
      return existing;
    }
  }

  Future<AppDatabase> openWorkspace(
    User owner,
    Map<String, dynamic> cloud,
  ) async {
    final schoolId = cloud['id'] as String;
    _checkOwnerSession(owner.id);
    final db = await AppDatabase.forOwnedSchool(schoolId);
    _checkOwnerSession(owner.id);
    final local = await db.getSchoolForSync();
    final profile = SchoolProfile.fromMap({
      ...cloud,
      if (local != null)
        for (final field in ['address', 'phone', 'email'])
          if (cloud[field] == null) field: local[field],
    });
    _checkOwnerSession(owner.id);
    if (local == null) {
      await db.createInitialSchool(
        existingSchoolSyncId: schoolId,
        schoolName: profile.name,
        academicYear:
            profile.registrationYear ?? SchoolProfile.defaultAcademicYear(),
        address: profile.address,
        phone: profile.phone,
        email: profile.email,
        adminName: owner.email ?? 'Administrator',
        username: owner.id,
        // Keep the legacy SQLite user schema without storing the cloud password.
        password: const Uuid().v4(),
      );
    }
    _checkOwnerSession(owner.id);
    await db.cacheSchoolProfile(schoolId, profile);
    return db;
  }

  Future<SchoolProfile> updateProfile({
    required String schoolId,
    required SchoolProfile profile,
    required bool logoChanged,
  }) async {
    final owner = client.auth.currentUser?.id;
    if (owner == null) throw StateError('Sign in to save school details.');
    final updated = await client
        .from('schools')
        .update({
          ...profile.contactFields,
          if (logoChanged) 'logo_base64': profile.logo,
        })
        .eq('id', schoolId)
        .eq('owner_user_id', owner)
        .isFilter('deleted_at', null)
        .select(SchoolProfile.columns)
        .single();
    _checkOwnerSession(owner);
    return SchoolProfile.fromMap(updated);
  }

  void _checkOwnerSession(String owner) {
    if (client.auth.currentSession?.user.id != owner) {
      throw StateError('The session changed. Sign in again.');
    }
  }
}
