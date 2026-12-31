import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../config/env.dart';
import 'auth_repository.dart';
import 'identity_providers.dart';

/// Google's and Apple's own account sheets, shown by the phone itself: no browser and no links.
///
/// - Android: Google.
/// - iPhone: Apple, and Google beside it. Apple's rule is that an iPhone app offering Google
///   must offer Apple too, so Google is never shown there without Apple.
/// - Website: neither (admins use email, password and the authenticator).
///
/// A method only shows when the build was given its settings (see config/env.dart), so a build
/// made before Google or Apple is set up has no dead buttons.
class NativeIdentityProviders implements IdentityProviders {
  Future<void>? _googleReady;
  String? _googleNonce;

  static bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool get _isIphone => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Set<SignInMethod> get available => {
    if (_isIphone && Env.appleSignIn) SignInMethod.apple,
    if (_isAndroid && Env.googleWebClientId.isNotEmpty) SignInMethod.google,
    if (_isIphone && Env.appleSignIn && Env.googleWebClientId.isNotEmpty && Env.googleIosClientId.isNotEmpty)
      SignInMethod.google,
  };

  @override
  Future<IdentityToken?> signIn(SignInMethod method) => switch (method) {
    SignInMethod.google => _google(),
    SignInMethod.apple => _apple(),
  };

  static String _newNonce() {
    final random = Random.secure();
    return base64Url.encode(List<int>.generate(32, (_) => random.nextInt(256)));
  }

  static String _sha256(String s) => sha256.convert(utf8.encode(s)).toString();

  /// Google is set up once each time the app runs, with one nonce for that run.
  Future<void> _prepareGoogle() => _googleReady ??= () async {
    final nonce = _newNonce();
    await GoogleSignIn.instance.initialize(
      // The iPhone app's own id. Android needs none: Google knows the app by its package name
      // and signing key.
      clientId: _isIphone ? Env.googleIosClientId : null,
      // The "web" id: the one Supabase checks the token against.
      serverClientId: Env.googleWebClientId,
      nonce: _sha256(nonce),
    );
    _googleNonce = nonce;
  }();

  Future<IdentityToken?> _google() async {
    try {
      try {
        await _prepareGoogle();
      } catch (_) {
        // Don't keep a failed set-up: the next tap starts again.
        _googleReady = null;
        rethrow;
      }
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) throw const AuthFailure('Google didn\'t finish signing you in. Please try again.');
      return IdentityToken(idToken: idToken, rawNonce: _googleNonce, fullName: account.displayName);
    } on GoogleSignInException catch (e) {
      switch (e.code) {
        case GoogleSignInExceptionCode.canceled:
          // Android also says "canceled" when this build's signing key is not registered with
          // Google ("Account reauth failed"). The person closed nothing, so a silent return
          // would leave a button that seems to do nothing.
          if ((e.description ?? '').toLowerCase().contains('reauth')) throw _googleNotSetUp();
          return null;
        case GoogleSignInExceptionCode.interrupted:
          return null;
        // Set-up problems (a wrong client id, for example). Nothing the person can fix.
        case GoogleSignInExceptionCode.clientConfigurationError:
        case GoogleSignInExceptionCode.providerConfigurationError:
          throw _googleNotSetUp();
        default:
          throw const AuthFailure('Couldn\'t sign in with Google. Check your connection and try again.');
      }
    }
  }

  AuthFailure _googleNotSetUp() {
    _googleReady = null;
    return const AuthFailure('Google sign-in isn\'t working in this version of Joina. Use your email instead.');
  }

  Future<IdentityToken?> _apple() async {
    final nonce = _newNonce();
    try {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName],
        nonce: _sha256(nonce),
      );
      final idToken = credential.identityToken;
      if (idToken == null) throw const AuthFailure('Apple didn\'t finish signing you in. Please try again.');
      final name = [credential.givenName, credential.familyName].where((p) => p != null && p.trim().isNotEmpty).join(' ');
      return IdentityToken(idToken: idToken, rawNonce: nonce, fullName: name.isEmpty ? null : name);
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return null;
      // What Apple reports when the iPhone has no Apple Account signed in (it has already told
      // the person so, in its own alert), and for anything else it doesn't explain.
      if (e.code == AuthorizationErrorCode.unknown) {
        throw const AuthFailure(
          'Couldn\'t sign in with Apple. Check this iPhone is signed in to an Apple Account in Settings, '
          'or use your email instead.',
        );
      }
      throw const AuthFailure('Couldn\'t sign in with Apple. Try again, or use your email instead.');
    } on SignInWithAppleException {
      throw const AuthFailure('Sign in with Apple isn\'t available on this phone. Use your email instead.');
    }
  }

  @override
  Future<void> signOut() async {
    if (_googleReady == null) return;
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Only affects which account Google offers first next time.
    }
  }
}
