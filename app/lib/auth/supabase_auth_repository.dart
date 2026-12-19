import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import 'auth_repository.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  GoTrueClient get _auth => _client.auth;

  AuthUser? _toUser(User? u) {
    if (u == null || u.emailConfirmedAt == null) return null;
    return AuthUser(
      id: u.id,
      email: u.email ?? '',
      fullName: (u.userMetadata?['full_name'] as String?) ?? '',
    );
  }

  @override
  AuthUser? get currentUser => _toUser(_auth.currentSession?.user);

  @override
  Stream<AuthUser?> get changes => _auth.onAuthStateChange.map((s) => _toUser(s.session?.user));

  @override
  Future<void> signUp({required String fullName, required String email, required String password}) =>
      _guard(() => _auth.signUp(email: email, password: password, data: {'full_name': fullName}));

  @override
  Future<void> confirmEmail({required String email, required String code}) =>
      _guard(() => _auth.verifyOTP(type: OtpType.signup, email: email, token: code));

  @override
  Future<void> resendEmailCode({required String email}) =>
      _guard(() => _auth.resend(type: OtpType.signup, email: email));

  @override
  Future<void> logIn({required String email, required String password}) =>
      _guard(() => _auth.signInWithPassword(email: email, password: password));

  @override
  Future<void> logOut() => _guard(() => _auth.signOut());

  @override
  Future<void> sendPasswordResetCode({required String email}) =>
      _guard(() => _auth.resetPasswordForEmail(email));

  @override
  Future<void> resetPassword({required String email, required String code, required String newPassword}) =>
      _guard(() async {
        await _auth.verifyOTP(type: OtpType.recovery, email: email, token: code);
        return _auth.updateUser(UserAttributes(password: newPassword));
      });

  Future<void> _guard(Future<Object?> Function() call) async {
    try {
      await call();
    } on AuthException catch (e) {
      throw _failure(e);
    }
  }

  static AuthFailure _failure(AuthException e) {
    switch (e.code) {
      case 'email_not_confirmed':
        return const AuthFailure('Please confirm your email first. We can send you a new code.', needsEmailCode: true);
      case 'invalid_credentials':
        return const AuthFailure('That email and password don\'t match.');
      case 'user_already_exists':
      case 'email_exists':
        return const AuthFailure('There is already an account with this email. Try logging in.');
      case 'weak_password':
        return const AuthFailure('Choose a password of at least 8 characters, with letters and numbers.');
      case 'otp_expired':
        return const AuthFailure('That code is wrong or has expired. Check the email or ask for a new code.');
      case 'over_email_send_rate_limit':
      case 'over_request_rate_limit':
        return const AuthFailure('Too many tries. Please wait a minute and try again.');
      case 'same_password':
        return const AuthFailure('Choose a password you haven\'t used on Joina before.');
      default:
        return const AuthFailure('Something went wrong. Please try again.');
    }
  }
}
