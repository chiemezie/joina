import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../profile/profile.dart';
import 'admin_repository.dart';

class SupabaseAdminRepository implements AdminRepository {
  SupabaseAdminRepository(this._client);

  final SupabaseClient _client;

  GoTrueMFAApi get _mfa => _client.auth.mfa;

  @override
  Future<AdminAccess> access() async {
    if (_client.auth.currentUser == null) return AdminAccess.notAdmin;
    return AdminAccess.fromDb((await _client.rpc('my_admin_status')) as String);
  }

  @override
  Future<bool> hasAuthenticator() async => (await _mfa.listFactors()).totp.isNotEmpty;

  @override
  Future<AuthenticatorSetup> startAuthenticatorSetup() async {
    final factors = await _mfa.listFactors();
    for (final f in factors.all) {
      if (f.factorType == FactorType.totp && f.status != FactorStatus.verified) {
        await _mfa.unenroll(f.id);
      }
    }
    final r = await _mfa.enroll(factorType: FactorType.totp, issuer: 'Joina', friendlyName: 'Joina admin');
    return AuthenticatorSetup(factorId: r.id, otpauthUri: r.totp!.uri, secret: r.totp!.secret);
  }

  @override
  Future<bool> confirmAuthenticator(String factorId, String code) => _verify(factorId, code);

  @override
  Future<bool> enterAuthenticatorCode(String code) async {
    final totp = (await _mfa.listFactors()).totp;
    if (totp.isEmpty) return false;
    return _verify(totp.first.id, code);
  }

  Future<bool> _verify(String factorId, String code) async {
    try {
      await _mfa.challengeAndVerify(factorId: factorId, code: code.trim());
      return true;
    } on AuthException {
      return false;
    }
  }

  @override
  Future<List<PendingProfile>> reviewQueue() async {
    final rows = (await _client.rpc('admin_review_queue')) as List<dynamic>;
    return [
      for (final r in rows.cast<Map<String, dynamic>>())
        PendingProfile(
          id: r['id'] as String,
          fullName: (r['full_name'] as String?) ?? '',
          email: r['email'] as String?,
          phone: r['phone'] as String?,
          dateOfBirth: r['date_of_birth'] == null ? null : DateTime.parse(r['date_of_birth'] as String),
          gender: Gender.fromDb(r['gender'] as String?),
          photoPath: r['photo_path'] as String?,
          submittedAt: r['submitted_for_review_at'] == null
              ? null
              : DateTime.parse(r['submitted_for_review_at'] as String).toLocal(),
        ),
    ];
  }

  @override
  Future<Uint8List?> photo(String path) async {
    try {
      return await _client.storage.from('selfies').download(path);
    } on StorageException {
      return null;
    }
  }

  @override
  Future<void> approvePhoto(String userId) =>
      _client.rpc('admin_review_photo', params: {'p_user': userId, 'p_approve': true});

  @override
  Future<void> rejectPhoto(String userId, String reason) =>
      _client.rpc('admin_review_photo', params: {'p_user': userId, 'p_approve': false, 'p_reason': reason});

  @override
  Future<List<UserSummary>> findUsers(String query) async {
    final rows = (await _client.rpc('admin_find_users', params: {'p_query': query})) as List<dynamic>;
    return [
      for (final r in rows.cast<Map<String, dynamic>>())
        UserSummary(
          id: r['id'] as String,
          fullName: (r['full_name'] as String?) ?? '',
          email: r['email'] as String?,
          phone: r['phone'] as String?,
          status: AccountStatus.fromDb(r['status'] as String),
          isAdmin: (r['is_admin'] as bool?) ?? false,
        ),
    ];
  }

  @override
  Future<void> suspend(String userId, String reason) =>
      _client.rpc('admin_suspend', params: {'p_user': userId, 'p_reason': reason});

  @override
  Future<void> reinstate(String userId) => _client.rpc('admin_reinstate', params: {'p_user': userId});

  @override
  Future<List<AuditEntry>> auditLog() async {
    final rows = (await _client.rpc('admin_audit_log', params: {'p_limit': 200})) as List<dynamic>;
    return [
      for (final r in rows.cast<Map<String, dynamic>>())
        AuditEntry(
          at: DateTime.parse(r['created_at'] as String).toLocal(),
          action: r['action'] as String,
          adminName: (r['admin_name'] as String?) ?? '',
          targetName: (r['target_name'] as String?) ?? '',
          targetEmail: r['target_email'] as String?,
          reason: (r['details'] as Map<String, dynamic>?)?['reason'] as String?,
        ),
    ];
  }
}
