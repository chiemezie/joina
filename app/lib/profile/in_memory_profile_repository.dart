import 'dart:typed_data';

import '../auth/auth_repository.dart';
import '../auth/in_memory_auth_repository.dart';
import 'profile.dart';

/// Runs onboarding with no server, for tests and local builds without keys.
/// The phone code is 123456; five wrong tries lock the step, as in the database.
class InMemoryProfileRepository implements ProfileRepository {
  InMemoryProfileRepository(this._auth, {this.today});

  final AuthRepository _auth;
  final DateTime? today;
  final _profiles = <String, Profile>{};
  final _attempts = <String, int>{};
  final _pendingPhone = <String, String>{};
  final _emails = <String, String>{};
  final _photoPaths = <String, String>{};
  final _submittedAt = <String, DateTime>{};

  /// For the in-memory admin: profiles waiting for review, oldest first.
  List<({String id, Profile profile, String email, String? photoPath, DateTime? submittedAt})> pendingReview() {
    final out = [
      for (final e in _profiles.entries)
        if (e.value.status == AccountStatus.pendingReview)
          (
            id: e.key,
            profile: e.value,
            email: _emails[e.key] ?? '',
            photoPath: _photoPaths[e.key],
            submittedAt: _submittedAt[e.key],
          ),
    ];
    out.sort((a, b) => (a.submittedAt ?? DateTime(0)).compareTo(b.submittedAt ?? DateTime(0)));
    return out;
  }

  /// For the in-memory admin: everyone, with their email.
  List<({String id, Profile profile, String email})> everyone() => [
    for (final e in _profiles.entries) (id: e.key, profile: e.value, email: _emails[e.key] ?? ''),
  ];

  final _beforeSuspension = <String, AccountStatus>{};

  /// For the in-memory admin: suspend, or reinstate to where they were.
  void setSuspended(String id, bool suspended) {
    final p = _profiles[id]!;
    final AccountStatus next;
    if (suspended) {
      if (p.status == AccountStatus.suspended) throw StateError('not_found_or_already_suspended');
      _beforeSuspension[id] = p.status;
      next = AccountStatus.suspended;
    } else {
      if (p.status != AccountStatus.suspended) throw StateError('not_suspended');
      next = _beforeSuspension.remove(id)!;
    }
    _profiles[id] = Profile(
      status: next,
      fullName: p.fullName,
      phone: p.phone,
      dateOfBirth: p.dateOfBirth,
      gender: p.gender,
      photoRejectionReason: p.photoRejectionReason,
    );
  }

  /// For the in-memory admin: approve or reject a photo, as admin_review_photo does.
  void review(String id, {required bool approve, String? reason}) {
    final p = _profiles[id];
    if (p == null || p.status != AccountStatus.pendingReview) throw StateError('profile_not_pending_review');
    _profiles[id] = Profile(
      status: approve ? AccountStatus.photoApproved : AccountStatus.photoRejected,
      fullName: p.fullName,
      phone: p.phone,
      dateOfBirth: p.dateOfBirth,
      gender: p.gender,
      photoRejectionReason: approve ? null : reason,
    );
  }

  /// For tests: what an admin would do.
  void setStatus(AccountStatus s, {String? reason}) {
    final id = _auth.currentUser!.id;
    final p = _profiles[id]!;
    _profiles[id] = Profile(
      status: s,
      fullName: p.fullName,
      phone: p.phone,
      dateOfBirth: p.dateOfBirth,
      gender: p.gender,
      photoRejectionReason: reason,
    );
  }

  Profile _copy(Profile p, {AccountStatus? status, String? phone, DateTime? dob, Gender? gender}) => Profile(
    status: status ?? p.status,
    fullName: p.fullName,
    phone: phone ?? p.phone,
    dateOfBirth: dob ?? p.dateOfBirth,
    gender: gender ?? p.gender,
    photoRejectionReason: p.photoRejectionReason,
    nameConfirmed: p.nameConfirmed,
  );

  @override
  Future<Profile?> load() async {
    final u = _auth.currentUser;
    if (u == null) return null;
    _emails[u.id] = u.email;
    final auth = _auth;
    // As in the database: only someone who typed their name at sign-up has it confirmed already.
    final typed = auth is! InMemoryAuthRepository || auth.typedOwnName(u.id);
    return _profiles.putIfAbsent(
      u.id,
      () => Profile(status: AccountStatus.emailVerified, fullName: u.fullName, nameConfirmed: typed),
    );
  }

  @override
  Future<String> confirmName(String fullName) async {
    final id = _auth.currentUser!.id;
    final p = _profiles[id]!;
    if (p.nameConfirmed) return 'already_confirmed';
    final cleaned = fullName.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.split(' ').length < 2) return 'invalid_name';
    _profiles[id] = Profile(status: p.status, fullName: cleaned, phone: p.phone);
    return 'ok';
  }

  static String? normalise(String phone) {
    var d = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.startsWith('234')) {
      d = d.substring(3);
    } else if (d.startsWith('0')) {
      d = d.substring(1);
    }
    return RegExp(r'^[789][01][0-9]{8}$').hasMatch(d) ? '+234$d' : null;
  }

  @override
  Future<String> startPhoneVerification(String phone) async {
    final n = normalise(phone);
    if (n == null) return 'invalid_phone';
    final id = _auth.currentUser!.id;
    _pendingPhone[id] = n;
    _attempts[id] = 0;
    return 'sent';
  }

  @override
  Future<String> verifyPhone(String code) async {
    final id = _auth.currentUser!.id;
    final phone = _pendingPhone[id];
    if (phone == null) return 'no_code';
    final tries = _attempts[id] ?? 0;
    if (tries >= 5) return 'locked';
    if (code.trim() != '123456') {
      _attempts[id] = tries + 1;
      return tries + 1 >= 5 ? 'too_many_attempts' : 'wrong_code';
    }
    _profiles[id] = _copy(_profiles[id]!, status: AccountStatus.phoneVerified, phone: phone);
    return 'ok';
  }

  @override
  Future<String> setBirthAndGender(DateTime dateOfBirth, Gender gender) async {
    final id = _auth.currentUser!.id;
    if (ageOn(dateOfBirth, today ?? DateTime.now()) < 18) {
      _profiles.remove(id);
      await _auth.logOut();
      return 'under_18';
    }
    _profiles[id] = _copy(_profiles[id]!, dob: dateOfBirth, gender: gender);
    return 'ok';
  }

  @override
  Future<String> uploadPhoto(Uint8List bytes, String extension) async => '${_auth.currentUser!.id}/photo.$extension';

  @override
  Future<void> submitForReview(String photoPath) async {
    final id = _auth.currentUser!.id;
    final p = _profiles[id]!;
    _profiles[id] = Profile(
      status: AccountStatus.pendingReview,
      fullName: p.fullName,
      phone: p.phone,
      dateOfBirth: p.dateOfBirth,
      gender: p.gender,
    );
    _photoPaths[id] = photoPath;
    _submittedAt[id] = DateTime.now();
  }

  /// For tests: whether a NIN provider is connected, and which NIN matches the profile.
  bool ninProviderConnected = false;
  static const matchingNin = '12345678901';
  final _ninChecks = <String, int>{};

  @override
  Future<String> submitNin(String nin) async {
    final id = _auth.currentUser!.id;
    if (!ninProviderConnected) return 'not_available';
    if ((_ninChecks[id] ?? 0) >= 1) return 'nin_check_limit_reached';
    _ninChecks[id] = (_ninChecks[id] ?? 0) + 1;
    final ok = nin == matchingNin;
    _profiles[id] = _copy(_profiles[id]!, status: ok ? AccountStatus.verified : AccountStatus.ninFailed);
    return ok ? 'verified' : 'name_mismatch';
  }
}
