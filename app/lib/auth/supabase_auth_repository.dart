import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import 'auth_repository.dart';
import 'identity_providers.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client, this._prefs, [this._identity = const NoIdentityProviders()]) {
    // Supabase replays what happened while the app was starting, so a reset link opened on the
    // website is seen here even though it was handled before this object existed.
    _sub = _auth.onAuthStateChange.listen(_onAuthState, onError: (Object _) {});
  }

  /// Holds the id of the person who still has to choose a new password.
  static const _mustSetPasswordKey = 'joina.must_set_password';

  final SupabaseClient _client;
  final SharedPreferences _prefs;

  /// Google's and Apple's account sheets.
  final IdentityProviders _identity;

  final _controller = StreamController<AuthUser?>.broadcast();
  late final StreamSubscription<AuthState> _sub;

  GoTrueClient get _auth => _client.auth;

  AuthUser? _toUser(User? u) {
    if (u == null || u.emailConfirmedAt == null) return null;
    return AuthUser(
      id: u.id,
      email: u.email ?? '',
      fullName: (u.userMetadata?['full_name'] as String?) ?? '',
    );
  }

  void _onAuthState(AuthState s) {
    switch (s.event) {
      // A reset code (the app) or a reset link (the website) signed the person in.
      case AuthChangeEvent.passwordRecovery:
        final id = s.session?.user.id;
        if (id != null) _prefs.setString(_mustSetPasswordKey, id);
      // An ordinary sign-in, or a sign-out, ends any unfinished reset.
      case AuthChangeEvent.signedIn:
      case AuthChangeEvent.signedOut:
        _prefs.remove(_mustSetPasswordKey);
      default:
    }
    _controller.add(_toUser(s.session?.user));
  }

  @override
  AuthUser? get currentUser => _toUser(_auth.currentSession?.user);

  @override
  Stream<AuthUser?> get changes => _controller.stream;

  @override
  bool get mustSetPassword {
    final id = _auth.currentSession?.user.id;
    return id != null && _prefs.getString(_mustSetPasswordKey) == id;
  }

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
  Set<SignInMethod> get signInMethods => _identity.available;

  /// Google or Apple shows its own sheet and hands back a signed token; Supabase checks the token
  /// and signs the person in. The database then starts a new account past the email step, with
  /// its name still to be confirmed (see the confirm_name migration).
  @override
  Future<bool> signInWith(SignInMethod method) async {
    final token = await _identity.signIn(method);
    if (token == null) return false;
    await _guard(
      () => _auth.signInWithIdToken(
        provider: switch (method) {
          SignInMethod.google => OAuthProvider.google,
          SignInMethod.apple => OAuthProvider.apple,
        },
        idToken: token.idToken,
        nonce: token.rawNonce,
      ),
    );
    // Apple gives the name only the first time, and outside the token, so Supabase never sees
    // it. Keep it on the account so "Confirm your name" can start from it.
    final name = token.fullName?.trim() ?? '';
    if (name.isNotEmpty && (currentUser?.fullName ?? '').isEmpty) {
      try {
        await _auth.updateUser(UserAttributes(data: {'full_name': name}));
      } catch (_) {
        // The person can still type their name on the next screen.
      }
    }
    return true;
  }

  @override
  Future<void> logOut() => _guard(() async {
    await _identity.signOut();
    return _auth.signOut();
  });

  /// Until Joina has its own email sender (T010) the email carries Supabase's link, not a code.
  /// The link signs the person in on the website, which takes them to "Choose a new password"
  /// (see the sign-in settings in main.dart for why it works from any device).
  @override
  Future<void> sendPasswordResetCode({required String email}) =>
      _guard(() => _auth.resetPasswordForEmail(email));

  @override
  Future<void> confirmPasswordResetCode({required String email, required String code}) =>
      _guard(() => _auth.verifyOTP(type: OtpType.recovery, email: email, token: code));

  @override
  Future<void> setNewPassword(String newPassword) => _guard(() async {
    await _auth.updateUser(UserAttributes(password: newPassword));
    await _prefs.remove(_mustSetPasswordKey);
    _controller.add(currentUser);
    return null;
  });

  void dispose() {
    _sub.cancel();
    _controller.close();
  }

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
      // Google or Apple is not switched on in Supabase yet, or this build's ids are not on its list.
      case 'provider_disabled':
      case 'oauth_provider_not_supported':
        return const AuthFailure('That way of signing in isn\'t switched on yet. Use your email instead.');
      // An admin has to enter their authenticator code before the password can change. The router
      // asks for it first, so this is only a safety net.
      case 'insufficient_aal':
        return const AuthFailure('Enter your authenticator code first, then choose the new password.');
      // More than a day has passed since the reset code or link was used.
      case 'reauthentication_needed':
      case 'session_not_found':
      case 'session_expired':
        return const AuthFailure('This reset has run out of time. Cancel and ask for a new code.');
      default:
        return const AuthFailure('Something went wrong. Please try again.');
    }
  }
}
