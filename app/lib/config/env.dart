/// Settings passed at build time with --dart-define, so no keys live in the code.
///
/// ```
/// flutter run --dart-define=JOINA_ENV=test \
///   --dart-define=SUPABASE_URL=https://PROJECT.supabase.co \
///   --dart-define=SUPABASE_PUBLISHABLE_KEY=KEY
/// ```
class Env {
  static const name = String.fromEnvironment('JOINA_ENV', defaultValue: 'local');
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  /// "Continue with Google". The web id is the one Supabase checks Google's tokens against; the
  /// iOS id tells Google which iPhone app is asking. Neither is a secret, but like the rest they
  /// are passed in at build time. Without them the Google button is not shown.
  ///
  /// ```
  ///   --dart-define=GOOGLE_WEB_CLIENT_ID=NUMBER-xxxx.apps.googleusercontent.com
  ///   --dart-define=GOOGLE_IOS_CLIENT_ID=NUMBER-yyyy.apps.googleusercontent.com   (iPhone only)
  /// ```
  static const googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
  static const googleIosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

  /// "Continue with Apple" on iPhone: `--dart-define=APPLE_SIGN_IN=true`, once the Apple
  /// provider is switched on in Supabase.
  static const appleSignIn = bool.fromEnvironment('APPLE_SIGN_IN');

  static bool get hasSupabase => supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
  static bool get isLive => name == 'live';
}
