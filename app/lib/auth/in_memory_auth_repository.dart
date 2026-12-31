import 'dart:async';

import 'auth_repository.dart';

/// Runs the sign-in flow with no server: used by tests, and by local builds without Supabase keys.
/// Every emailed code is [code].
class InMemoryAuthRepository implements AuthRepository {
  InMemoryAuthRepository({this.code = '123456', this.signInMethods = const {}});

  final String code;

  @override
  final Set<SignInMethod> signInMethods;

  /// For tests: the account Google or Apple hands over. Apple often gives no name.
  var googleAccount = (email: 'ada@gmail.com', fullName: 'Ada O');
  var appleAccount = (email: 'ada@icloud.com', fullName: '');

  /// For tests: the person closes the Google or Apple sheet without choosing.
  bool closesSheet = false;

  /// For tests: Google or Apple could not sign the person in.
  AuthFailure? sheetFailure;

  /// True when the person typed their name on the sign-up form, false when it came from Google
  /// or Apple (and so has to be confirmed).
  bool typedOwnName(String userId) => _accounts.values.any((a) => a.id == userId && a.typedName);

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
  Future<bool> signInWith(SignInMethod method) async {
    if (closesSheet) return false;
    final failure = sheetFailure;
    if (failure != null) throw failure;
    final given = method == SignInMethod.google ? googleAccount : appleAccount;
    final key = _key(given.email);
    final existing = _accounts[key];
    // The same email is the same account, however the person got in. An account whose email was
    // never confirmed is replaced: Google or Apple has now confirmed who owns the address.
    final a = existing != null && existing.confirmed
        ? existing
        : _accounts[key] = _Account(
            id: existing?.id ?? 'user-${_accounts.length + 1}',
            fullName: given.fullName,
            email: key,
            password: null,
            typedName: false,
          );
    a.confirmed = true;
    _mustSetPassword = false;
    _set(a.toUser());
    return true;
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
  _Account({
    required this.id,
    required this.fullName,
    required this.email,
    required this.password,
    this.typedName = true,
  });

  final String id;
  final String fullName;
  final String email;

  /// Null for an account made with Google or Apple, until a password is set by a reset.
  String? password;
  final bool typedName;
  bool confirmed = false;

  AuthUser toUser() => AuthUser(id: id, email: email, fullName: fullName);
}
