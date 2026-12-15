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

  static bool get hasSupabase => supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
  static bool get isLive => name == 'live';
}
