import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import 'profile.dart';

class SupabaseProfileRepository implements ProfileRepository {
  SupabaseProfileRepository(this._client);

  final SupabaseClient _client;

  String? get _uid => _client.auth.currentUser?.id;

  @override
  Future<Profile?> load() async {
    final uid = _uid;
    if (uid == null) return null;
    final row = await _client
        .from('profiles')
        .select('status, full_name, phone, date_of_birth, gender, photo_rejection_reason, name_confirmed_at')
        .eq('id', uid)
        .maybeSingle();
    if (row == null) return null;
    return Profile(
      status: AccountStatus.fromDb(row['status'] as String),
      fullName: (row['full_name'] as String?) ?? '',
      phone: row['phone'] as String?,
      dateOfBirth: row['date_of_birth'] == null ? null : DateTime.parse(row['date_of_birth'] as String),
      gender: Gender.fromDb(row['gender'] as String?),
      photoRejectionReason: row['photo_rejection_reason'] as String?,
      nameConfirmed: row['name_confirmed_at'] != null,
    );
  }

  @override
  Future<String> confirmName(String fullName) async =>
      (await _client.rpc('confirm_my_name', params: {'p_full_name': fullName})) as String;

  @override
  Future<String> startPhoneVerification(String phone) async =>
      (await _client.rpc('start_phone_verification', params: {'p_phone': phone})) as String;

  @override
  Future<String> verifyPhone(String code) async =>
      (await _client.rpc('verify_phone', params: {'p_code': code})) as String;

  @override
  Future<String> setBirthAndGender(DateTime dateOfBirth, Gender gender) async {
    final d = dateOfBirth;
    final iso = '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final result = (await _client.rpc('set_birth_and_gender', params: {'p_date_of_birth': iso, 'p_gender': gender.db})) as String;
    if (result == 'under_18') {
      // The database has deleted the account; clear the session on this device.
      try {
        await _client.auth.signOut(scope: SignOutScope.local);
      } catch (_) {}
    }
    return result;
  }

  @override
  Future<String> uploadPhoto(Uint8List bytes, String extension) async {
    final ext = extension.toLowerCase();
    final path = '$_uid/photo-${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _client.storage.from('selfies').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: PhotoRules.extensions[ext], upsert: true),
        );
    return path;
  }

  @override
  Future<void> submitForReview(String photoPath) =>
      _client.rpc('submit_profile_for_review', params: {'p_photo_path': photoPath});

  @override
  Future<String> submitNin(String nin) async {
    try {
      final r = await _client.functions.invoke('verify-nin', body: {'nin': nin, 'consent': true});
      final data = r.data;
      if (data is Map && data['result'] is String) return data['result'] as String;
      return 'not_available';
    } on FunctionException catch (e) {
      // Before the verify-nin function is deployed the call finds nothing.
      if (e.status == 404) return 'not_available';
      final details = e.details;
      if (details is Map && details['result'] is String) return details['result'] as String;
      rethrow;
    }
  }
}
