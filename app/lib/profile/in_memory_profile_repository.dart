import 'dart:typed_data';

import '../auth/auth_repository.dart';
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
      );

  @override
  Future<Profile?> load() async {
    final u = _auth.currentUser;
    if (u == null) return null;
    return _profiles.putIfAbsent(u.id, () => Profile(status: AccountStatus.emailVerified, fullName: u.fullName));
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
  Future<String> uploadPhoto(Uint8List bytes, String extension) async =>
      '${_auth.currentUser!.id}/photo.$extension';

  @override
  Future<void> submitForReview(String photoPath) async {
    final id = _auth.currentUser!.id;
    _profiles[id] = _copy(_profiles[id]!, status: AccountStatus.pendingReview);
  }
}
