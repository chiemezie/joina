import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'auth/auth_providers.dart';
import 'auth/auth_repository.dart';
import 'screens/auth/forgot_password_screen.dart';
import 'screens/auth/log_in_screen.dart';
import 'screens/auth/sign_up_screen.dart';
import 'screens/auth/verify_email_screen.dart';
import 'screens/home_screen.dart';
import 'theme/app_theme.dart';

/// Pages anyone can open. Everything else needs a signed-in person with a confirmed email (T015).
const _publicPaths = {'/login', '/signup', '/verify-email', '/forgot-password'};

/// Tells the router to check again whenever someone signs in or out.
class _AuthRefresh extends ChangeNotifier {
  _AuthRefresh(Stream<AuthUser?> changes) {
    _sub = changes.listen((_) => notifyListeners());
  }

  late final StreamSubscription<AuthUser?> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final repo = ref.watch(authRepositoryProvider);
  final refresh = _AuthRefresh(repo.changes);
  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) {
      final signedIn = repo.currentUser != null;
      final isPublic = _publicPaths.contains(state.matchedLocation);
      if (!signedIn && !isPublic) return '/login';
      if (signedIn && isPublic) return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (context, state) => const HomeScreen()),
      GoRoute(path: '/login', builder: (context, state) => const LogInScreen()),
      GoRoute(path: '/signup', builder: (context, state) => const SignUpScreen()),
      GoRoute(
        path: '/verify-email',
        builder: (context, state) => VerifyEmailScreen(email: state.uri.queryParameters['email'] ?? ''),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => ForgotPasswordScreen(email: state.uri.queryParameters['email'] ?? ''),
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});

class JoinaApp extends ConsumerWidget {
  const JoinaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Joina',
      theme: AppTheme.light(),
      routerConfig: ref.watch(routerProvider),
      debugShowCheckedModeBanner: false,
    );
  }
}
