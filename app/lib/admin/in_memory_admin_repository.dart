import 'dart:async';
import 'dart:typed_data';

import '../auth/auth_repository.dart';
import '../profile/in_memory_profile_repository.dart';
import 'admin_repository.dart';

/// Admin tools with no server, for tests and local builds without keys.
/// Accounts in [adminEmails] are admins; the authenticator code is always [code].
class InMemoryAdminRepository implements AdminRepository {
  InMemoryAdminRepository(
    this._auth,
    this._profiles, {
    this.adminEmails = const {'admin@joina.test'},
    this.code = '123456',
    this.samplePhoto,
  }) {
    _sub = _auth.changes.listen((_) => _secondStepDone = false);
  }

  final AuthRepository _auth;
  final InMemoryProfileRepository _profiles;
  final Set<String> adminEmails;
  final String code;

  /// Shown for every selfie, for screenshots.
  final Uint8List? samplePhoto;
  late final StreamSubscription<AuthUser?> _sub;

  final _withAuthenticator = <String>{};
  bool _secondStepDone = false;

  bool get _isAdmin {
    final u = _auth.currentUser;
    return u != null && adminEmails.contains(u.email.toLowerCase());
  }

  void _requireOk() {
    if (!_isAdmin || !_secondStepDone) throw StateError('admins_only');
  }

  @override
  Future<AdminAccess> access() async {
    if (!_isAdmin) return AdminAccess.notAdmin;
    return _secondStepDone ? AdminAccess.ok : AdminAccess.needsSecondStep;
  }

  @override
  Future<bool> hasAuthenticator() async => _withAuthenticator.contains(_auth.currentUser?.id);

  @override
  Future<AuthenticatorSetup> startAuthenticatorSetup() async => const AuthenticatorSetup(
    factorId: 'factor-1',
    otpauthUri: 'otpauth://totp/Joina:admin?secret=JBSWY3DPEHPK3PXP&issuer=Joina',
    secret: 'JBSWY3DPEHPK3PXP',
  );

  @override
  Future<bool> confirmAuthenticator(String factorId, String code) async {
    if (!_isAdmin || code.trim() != this.code) return false;
    _withAuthenticator.add(_auth.currentUser!.id);
    _secondStepDone = true;
    return true;
  }

  @override
  Future<bool> enterAuthenticatorCode(String code) async {
    if (!_isAdmin || !await hasAuthenticator() || code.trim() != this.code) return false;
    _secondStepDone = true;
    return true;
  }

  @override
  Future<List<PendingProfile>> reviewQueue() async {
    _requireOk();
    return [
      for (final r in _profiles.pendingReview())
        PendingProfile(
          id: r.id,
          fullName: r.profile.fullName,
          email: r.email,
          phone: r.profile.phone,
          dateOfBirth: r.profile.dateOfBirth,
          gender: r.profile.gender,
          photoPath: r.photoPath,
          submittedAt: r.submittedAt,
        ),
    ];
  }

  @override
  Future<Uint8List?> photo(String path) async => samplePhoto;

  @override
  Future<void> approvePhoto(String userId) async {
    _requireOk();
    _profiles.review(userId, approve: true);
  }

  @override
  Future<void> rejectPhoto(String userId, String reason) async {
    _requireOk();
    if (reason.trim().isEmpty) throw StateError('rejection_reason_required');
    _profiles.review(userId, approve: false, reason: reason);
  }

  void dispose() => _sub.cancel();
}
