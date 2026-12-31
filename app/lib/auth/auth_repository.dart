import 'dart:async';

/// The signed-in person, as far as sign-in is concerned.
class AuthUser {
  const AuthUser({required this.id, required this.email, required this.fullName});

  final String id;
  final String email;
  final String fullName;
}

/// The ways in besides email and password.
enum SignInMethod {
  google('Google'),
  apple('Apple');

  const SignInMethod(this.label);
  final String label;
}

/// A problem the person can act on, worded for them.
class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.needsEmailCode = false});

  final String message;

  /// True when the account exists but the email has not been confirmed yet (T015).
  final bool needsEmailCode;

  @override
  String toString() => message;
}

/// Sign-up, login, logout and password reset (T014) and email confirmation (T015).
///
/// Supabase is the real one; [InMemoryAuthRepository] runs the same flow with no server,
/// for tests and for local builds without keys.
abstract class AuthRepository {
  /// The signed-in person, or null.
  AuthUser? get currentUser;

  /// Fires whenever someone signs in or out, and when [mustSetPassword] changes.
  Stream<AuthUser?> get changes;

  /// True when the person got in with a password reset code or link and has not chosen a new
  /// password yet. Nothing else opens until they do, or log out. Survives closing the app.
  bool get mustSetPassword;

  /// Creates the account and emails a 6-digit code. Nobody is signed in until the code is entered.
  Future<void> signUp({required String fullName, required String email, required String password});

  /// Checks the emailed code and signs the person in.
  Future<void> confirmEmail({required String email, required String code});

  /// Sends a new confirmation code.
  Future<void> resendEmailCode({required String email});

  /// Throws [AuthFailure] with [AuthFailure.needsEmailCode] if the email is not confirmed yet.
  Future<void> logIn({required String email, required String password});

  /// "Continue with Google / Apple": the methods to offer on this device. Empty on the website,
  /// and in builds without the settings for them.
  Set<SignInMethod> get signInMethods;

  /// Opens Google's or Apple's own account sheet and signs the person in, creating the account
  /// the first time. No password and no email code: Google or Apple has already confirmed the
  /// email. An email that already has a Joina account signs into that same account.
  /// Returns false when the person closed the sheet.
  Future<bool> signInWith(SignInMethod method);

  Future<void> logOut();

  /// Password reset, step 1: emails a 6-digit code.
  Future<void> sendPasswordResetCode({required String email});

  /// Password reset, step 2: checks the code. The person is signed in, with [mustSetPassword] true.
  Future<void> confirmPasswordResetCode({required String email, required String code});

  /// Password reset, step 3: sets the new password for the signed-in person and clears
  /// [mustSetPassword]. If the password is refused, nothing changes and the person can try again.
  Future<void> setNewPassword(String newPassword);
}
