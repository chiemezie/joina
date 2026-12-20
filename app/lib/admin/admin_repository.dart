import 'dart:typed_data';

import '../profile/profile.dart';

/// Where the signed-in person stands as an admin (T026).
enum AdminAccess {
  /// A normal user.
  notAdmin,

  /// Listed as an admin, but the authenticator code has not been entered in this sign-in.
  needsSecondStep,

  /// Admin with the second step done: the review tools are open.
  ok;

  static AdminAccess fromDb(String s) => switch (s) {
    'ok' => ok,
    'needs_second_step' => needsSecondStep,
    _ => notAdmin,
  };
}

/// What the admin needs to add Joina to an authenticator app.
class AuthenticatorSetup {
  const AuthenticatorSetup({required this.factorId, required this.otpauthUri, required this.secret});

  final String factorId;

  /// Goes in the QR code.
  final String otpauthUri;

  /// The same key, for typing in by hand.
  final String secret;
}

/// One profile waiting for photo review (T027).
class PendingProfile {
  const PendingProfile({
    required this.id,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.dateOfBirth,
    required this.gender,
    required this.photoPath,
    required this.submittedAt,
  });

  final String id;
  final String fullName;
  final String? email;
  final String? phone;
  final DateTime? dateOfBirth;
  final Gender? gender;
  final String? photoPath;
  final DateTime? submittedAt;
}

/// A person found by search on the People page (T039).
class UserSummary {
  const UserSummary({
    required this.id,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.status,
    required this.isAdmin,
  });

  final String id;
  final String fullName;
  final String? email;
  final String? phone;
  final AccountStatus status;

  /// Admins cannot be suspended.
  final bool isAdmin;
}

/// One admin action (T038).
class AuditEntry {
  const AuditEntry({
    required this.at,
    required this.action,
    required this.adminName,
    required this.targetName,
    required this.targetEmail,
    required this.reason,
  });

  final DateTime at;
  final String action;
  final String adminName;
  final String targetName;
  final String? targetEmail;
  final String? reason;

  /// "rejected the photo of", for "Ada rejected the photo of Bayo".
  String get verb => switch (action) {
    'photo_approved' => 'approved the photo of',
    'photo_rejected' => 'rejected the photo of',
    'suspended' => 'suspended',
    'reinstated' => 'reinstated',
    'nin_retry_allowed' => 'allowed another NIN check for',
    'identity_changed' => 'changed the identity details of',
    'report_closed' => 'closed a report about',
    _ => action.replaceAll('_', ' '),
  };
}

/// Admin login (T026), photo review (T027, T028), people (T039) and the audit log (T038).
abstract class AdminRepository {
  Future<AdminAccess> access();

  /// True when an authenticator app is already set up for this account.
  Future<bool> hasAuthenticator();

  /// Starts adding an authenticator app. Clears any half-finished setup first.
  Future<AuthenticatorSetup> startAuthenticatorSetup();

  /// Finishes setup with the first code from the app. False if the code is wrong.
  Future<bool> confirmAuthenticator(String factorId, String code);

  /// The second step on a later sign-in. False if the code is wrong.
  Future<bool> enterAuthenticatorCode(String code);

  /// Oldest first.
  Future<List<PendingProfile>> reviewQueue();

  /// The selfie, or null if it cannot be loaded.
  Future<Uint8List?> photo(String path);

  Future<void> approvePhoto(String userId);

  Future<void> rejectPhoto(String userId, String reason);

  /// Name, email or phone; at least 2 characters.
  Future<List<UserSummary>> findUsers(String query);

  Future<void> suspend(String userId, String reason);

  Future<void> reinstate(String userId);

  /// Newest first.
  Future<List<AuditEntry>> auditLog();
}

/// Ready-made rejection reasons (T028). The user sees the reason on their profile screen.
/// Placeholder wording until the product owner's T016 text arrives; replace it here.
const rejectionReasons = [
  'Your face is not clearly visible. Please take a photo facing the camera.',
  'The photo is too dark or blurry. Please retake it in good light.',
  'Someone else is in the photo. Please take one of just you.',
  'Your face is covered (sunglasses, mask, hat or filter). Please take one without.',
  'This looks like a photo of a photo or a screen. Please take a new one with your camera.',
];
