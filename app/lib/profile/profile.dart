import 'dart:typed_data';

/// Account status, in the order the database allows (T021).
enum AccountStatus {
  emailUnverified('email_unverified'),
  emailVerified('email_verified'),
  phoneVerified('phone_verified'),
  pendingReview('pending_review'),
  photoRejected('photo_rejected'),
  photoApproved('photo_approved'),
  ninSubmitted('nin_submitted'),
  ninFailed('nin_failed'),
  verified('verified'),
  suspended('suspended');

  const AccountStatus(this.db);
  final String db;

  static AccountStatus fromDb(String s) => values.firstWhere((v) => v.db == s);
}

enum Gender {
  male('male', 'Male'),
  female('female', 'Female');

  const Gender(this.db, this.label);
  final String db;
  final String label;

  static Gender? fromDb(String? s) => s == null ? null : values.firstWhere((v) => v.db == s);
}

class Profile {
  const Profile({
    required this.status,
    this.fullName = '',
    this.phone,
    this.dateOfBirth,
    this.gender,
    this.photoRejectionReason,
    this.nameConfirmed = true,
  });

  final AccountStatus status;

  /// False for an account made with Google or Apple until the person has confirmed their name:
  /// the name then came from Google (often a nickname) or is missing (Apple), and it is checked
  /// against the NIN later.
  final bool nameConfirmed;
  final String fullName;
  final String? phone;
  final DateTime? dateOfBirth;
  final Gender? gender;
  final String? photoRejectionReason;

  String get firstName => fullName.trim().split(RegExp(r'\s+')).first;
}

/// The person's own profile and the onboarding steps after email (T018-T021).
abstract class ProfileRepository {
  /// The signed-in person's profile, or null if nobody is signed in.
  Future<Profile?> load();

  /// "Confirm your name", once, for accounts made with Google or Apple.
  /// Returns ok, invalid_name or already_confirmed.
  Future<String> confirmName(String fullName);

  /// Sends a phone code. Returns sent, invalid_phone, phone_in_use, wait_before_resend, too_many_codes or locked.
  Future<String> startPhoneVerification(String phone);

  /// Returns ok, wrong_code, expired, too_many_attempts, locked or no_code.
  Future<String> verifyPhone(String code);

  /// Returns ok, or under_18 (the account is deleted and the person signed out).
  Future<String> setBirthAndGender(DateTime dateOfBirth, Gender gender);

  /// Uploads the photo to private storage and returns its path.
  Future<String> uploadPhoto(Uint8List bytes, String extension);

  Future<void> submitForReview(String photoPath);

  /// Sends the NIN for the identity check, with the person's consent (T031).
  /// Returns verified, a mismatch reason (name_mismatch, date_of_birth_mismatch, gender_mismatch,
  /// nin_already_used), nin_check_limit_reached, or not_available while no NIN provider is connected (T030, T032).
  Future<String> submitNin(String nin);
}

/// An NIN is 11 digits. Spaces are ignored.
String? normaliseNin(String input) {
  final d = input.replaceAll(RegExp(r'\s'), '');
  return RegExp(r'^\d{11}$').hasMatch(d) ? d : null;
}

/// Age in whole years on [on].
int ageOn(DateTime dob, DateTime on) {
  var age = on.year - dob.year;
  if (on.month < dob.month || (on.month == dob.month && on.day < dob.day)) age--;
  return age;
}

/// Photo rules (T019): JPEG, PNG, WebP or HEIC, at most 5 MB. Matches the storage bucket.
class PhotoRules {
  static const maxBytes = 5 * 1024 * 1024;
  static const extensions = {'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png', 'webp': 'image/webp', 'heic': 'image/heic'};

  /// An error message, or null if the file is fine.
  static String? check(String fileName, int sizeBytes) {
    final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : '';
    if (!extensions.containsKey(ext)) return 'Use a JPEG, PNG, WebP or HEIC photo.';
    if (sizeBytes > maxBytes) return 'That photo is over 5 MB. Choose a smaller one.';
    return null;
  }
}
