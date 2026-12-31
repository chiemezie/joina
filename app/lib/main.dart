import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'auth/auth_providers.dart';
import 'config/env.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // A used or expired email link comes back to the website with the error in the address.
  final emailLinkFailed = kIsWeb && Uri.base.toString().contains('error_code=');
  if (Env.hasSupabase) {
    await Supabase.initialize(
      url: Env.supabaseUrl,
      publishableKey: Env.supabaseKey,
      // Joina signs people in with codes typed into the app, so this setting only matters for the
      // links in Supabase's built-in emails, used until Joina has its own email sender (T010).
      // With the default (pkce) a link only works in the app that asked for it: a reset link
      // asked for in the phone app and tapped in the email opened the website and did nothing.
      // With implicit, the link signs the person in on the website from any device, and a reset
      // link takes them to "Choose a new password".
      authOptions: const FlutterAuthClientOptions(authFlowType: AuthFlowType.implicit),
    );
  }
  final preferences = await SharedPreferences.getInstance();
  runApp(ProviderScope(
    overrides: [
      preferencesProvider.overrideWithValue(preferences),
      emailLinkFailedProvider.overrideWithValue(emailLinkFailed),
    ],
    child: const JoinaApp(),
  ));
}
