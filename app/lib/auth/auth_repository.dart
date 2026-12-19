import 'dart:async';

/// The signed-in person, as far as sign-in is concerned.
class AuthUser {
  const AuthUser({required this.id, required this.email, required this.fullName});

  final String id;
  final String email;
  final String fullName;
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

  /// Fires whenever someone signs in or out.
  Stream<AuthUser?> get changes;

  /// Creates the account and emails a 6-digit code. Nobody is signed in until the code is entered.
  Future<void> signUp({required String fullName, required String email, required String password});

  /// Checks the emailed code and signs the person in.
  Future<void> confirmEmail({required String email, required String code});

  /// Sends a new confirmation code.
  Future<void> resendEmailCode({required String email});

  /// Throws [AuthFailure] with [AuthFailure.needsEmailCode] if the email is not confirmed yet.
  Future<void> logIn({required String email, required String password});

  Future<void> logOut();

  /// Emails a 6-digit code for resetting the password.
  Future<void> sendPasswordResetCode({required String email});

  /// Checks the reset code, sets the new password and signs the person in.
  Future<void> resetPassword({required String email, required String code, required String newPassword});
}
