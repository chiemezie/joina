import '../../profile/profile.dart';

/// Where a signed-in person belongs, from their account status (T021).
String routeForStatus(AccountStatus s) => switch (s) {
      AccountStatus.emailUnverified => '/verify-email',
      AccountStatus.emailVerified => '/onboarding/phone',
      AccountStatus.phoneVerified || AccountStatus.photoRejected => '/onboarding/profile',
      AccountStatus.pendingReview => '/onboarding/pending',
      AccountStatus.photoApproved => '/onboarding/nin',
      AccountStatus.ninSubmitted || AccountStatus.ninFailed => '/onboarding/identity',
      AccountStatus.verified => '/',
      AccountStatus.suspended => '/suspended',
    };

const monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

String formatDate(DateTime d) => '${d.day} ${monthNames[d.month - 1]} ${d.year}';
