import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/env.dart';
import 'auth_repository.dart';
import 'in_memory_auth_repository.dart';
import 'supabase_auth_repository.dart';

/// Supabase when the build has keys; otherwise the in-memory version (code 123456), so a local build
/// can still be clicked through.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  if (Env.hasSupabase) return SupabaseAuthRepository(Supabase.instance.client);
  return InMemoryAuthRepository();
});
