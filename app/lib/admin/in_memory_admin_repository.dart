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
    // A different person signing in (or anyone signing out) starts the second step again.
    _sub = _auth.changes.listen((u) {
      if (u?.id == _secondStepFor) return;
      _secondStepFor = u?.id;
      _secondStepDone = false;
    });
  }

  final AuthRepository _auth;
  final InMemoryProfileRepository _profiles;
  final Set<String> adminEmails;
  final String code;

  /// Shown for every selfie, for screenshots.
  final Uint8List? samplePhoto;
  late final StreamSubscription<AuthUser?> _sub;

  final _withAuthenticator = <String>{};
  final _log = <AuditEntry>[];

  void _audit(String action, String targetId, {String? reason}) {
    final target = _profiles.everyone().where((e) => e.id == targetId).firstOrNull;
    _log.insert(
      0,
      AuditEntry(
        at: DateTime.now(),
        action: action,
        adminName: _auth.currentUser!.fullName,
        targetName: target?.profile.fullName ?? 'Removed account',
        targetEmail: target?.email,
        reason: reason,
      ),
    );
  }

  bool _emailIsAdmin(String email) => adminEmails.contains(email.toLowerCase());
  bool _secondStepDone = false;
  String? _secondStepFor;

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
    _audit('photo_approved', userId);
  }

  @override
  Future<void> rejectPhoto(String userId, String reason) async {
    _requireOk();
    if (reason.trim().isEmpty) throw StateError('rejection_reason_required');
    _profiles.review(userId, approve: false, reason: reason);
    _audit('photo_rejected', userId, reason: reason);
  }

  @override
  Future<List<UserSummary>> findUsers(String query) async {
    _requireOk();
    final q = query.trim().toLowerCase();
    if (q.length < 2) return [];
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    final found = [
      for (final e in _profiles.everyone())
        if (e.profile.fullName.toLowerCase().contains(q) ||
            e.email.toLowerCase().contains(q) ||
            (digits.isNotEmpty && (e.profile.phone ?? '').contains(digits)))
          UserSummary(
            id: e.id,
            fullName: e.profile.fullName,
            email: e.email,
            phone: e.profile.phone,
            status: e.profile.status,
            isAdmin: _emailIsAdmin(e.email),
          ),
    ];
    found.sort((a, b) => a.fullName.compareTo(b.fullName));
    return found;
  }

  @override
  Future<void> suspend(String userId, String reason) async {
    _requireOk();
    if (reason.trim().isEmpty) throw StateError('suspension_reason_required');
    final email = _profiles.everyone().firstWhere((e) => e.id == userId).email;
    if (_emailIsAdmin(email)) throw StateError('cannot_suspend_admin');
    _profiles.setSuspended(userId, true);
    _audit('suspended', userId, reason: reason);
  }

  @override
  Future<void> reinstate(String userId) async {
    _requireOk();
    _profiles.setSuspended(userId, false);
    _audit('reinstated', userId);
  }

  @override
  Future<List<AuditEntry>> auditLog() async {
    _requireOk();
    return List.of(_log);
  }

  void dispose() => _sub.cancel();
}
