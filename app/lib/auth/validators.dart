/// Form checks shared by the sign-in screens. Each returns an error message or null.
class Validators {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? fullName(String? v) {
    final parts = (v ?? '').trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.length < 2) return 'Enter your first and last name';
    return null;
  }

  static String? email(String? v) {
    if (!_email.hasMatch((v ?? '').trim())) return 'Enter a valid email address';
    return null;
  }

  static String? password(String? v) {
    final s = v ?? '';
    if (s.length < 8) return 'Use at least 8 characters';
    if (!s.contains(RegExp(r'[A-Za-z]')) || !s.contains(RegExp(r'[0-9]'))) return 'Use letters and numbers';
    return null;
  }

  static String? code(String? v) {
    if (!RegExp(r'^\d{6}$').hasMatch((v ?? '').trim())) return 'Enter the 6-digit code';
    return null;
  }
}
