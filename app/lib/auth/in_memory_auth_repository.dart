import 'dart:async';

import 'auth_repository.dart';

/// Runs the sign-in flow with no server: used by tests, and by local builds without Supabase keys.
/// Every emailed code is [code].
class InMemoryAuthRepository implements AuthRepository {
  InMemoryAuthRepository({this.code = '123456'});

  final String code;
  final _accounts = <String, _Account>{};
  final _controller = StreamController<AuthUser?>.broadcast();
  AuthUser? _current;
  bool _mustSetPassword = false;

  /// Emails "sent", newest last, for tests.
  final sentCodes = <String>[];

  @override
  AuthUser? get currentUser => _current;

  @override
  Stream<AuthUser?> get changes => _controller.stream;

  @override
  bool get mustSetPassword => _current != null && _mustSetPassword;

  void _set(AuthUser? u) {
    _current = u;
    _controller.add(u);
  }

  String _key(String email) => email.trim().toLowerCase();

  @override
  Future<void> signUp({required String fullName, required String email, required String password}) async {
    final key = _key(email);
    final existing = _accounts[key];
    if (existing != null && existing.confirmed) {
      throw const AuthFailure('There is already an account with this email. Try logging in.');
    }
    _accounts[key] = _Account(id: 'user-${_accounts.length + 1}', fullName: fullName, email: key, password: password);
    sentCodes.add(key);
  }

  @override
  Future<void> confirmEmail({required String email, required String code}) async {
    final a = _accounts[_key(email)];
    if (a == null || code != this.code) {
      throw const AuthFailure('That code is wrong or has expired. Check the email or ask for a new code.');
    }
    a.confirmed = true;
    _mustSetPassword = false;
    _set(a.toUser());
  }

  @override
  Future<void> resendEmailCode({required String email}) async => sentCodes.add(_key(email));

  @override
  Future<void> logIn({required String email, required String password}) async {
    final a = _accounts[_key(email)];
    if (a == null || a.password != password) throw const AuthFailure('That email and password don\'t match.');
    if (!a.confirmed) {
      throw const AuthFailure('Please confirm your email first. We can send you a new code.', needsEmailCode: true);
    }
    _mustSetPassword = false;
    _set(a.toUser());
  }

  @override
  Future<void> logOut() async {
    _mustSetPassword = false;
    _set(null);
  }

  @override
  Future<void> sendPasswordResetCode({required String email}) async => sentCodes.add(_key(email));

  @override
  Future<void> confirmPasswordResetCode({required String email, required String code}) async {
    final a = _accounts[_key(email)];
    if (a == null || code != this.code) {
      throw const AuthFailure('That code is wrong or has expired. Check the email or ask for a new code.');
    }
    a.confirmed = true;
    _mustSetPassword = true;
    _set(a.toUser());
  }

  @override
  Future<void> setNewPassword(String newPassword) async {
    final a = _accounts[_current?.email];
    if (a == null) throw const AuthFailure('Something went wrong. Please try again.');
    if (a.password == newPassword) {
      throw const AuthFailure('Choose a password you haven\'t used on Joina before.');
    }
    a.password = newPassword;
    _mustSetPassword = false;
    _set(a.toUser());
  }
}

class _Account {
  _Account({required this.id, required this.fullName, required this.email, required this.password});

  final String id;
  final String fullName;
  final String email;
  String password;
  bool confirmed = false;

  AuthUser toUser() => AuthUser(id: id, email: email, fullName: fullName);
}
