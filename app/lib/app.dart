import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'admin/admin_repository.dart';
import 'auth/auth_providers.dart';
import 'profile/profile.dart';
import 'screens/admin/admin_second_step_screen.dart';
import 'screens/admin/people_screens.dart';
import 'screens/admin/review_screens.dart';
import 'screens/auth/forgot_password_screen.dart';
import 'screens/auth/log_in_screen.dart';
import 'screens/auth/new_password_screen.dart';
import 'screens/auth/sign_up_screen.dart';
import 'screens/auth/verify_email_screen.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding/name_screen.dart';
import 'screens/onboarding/nin_screen.dart';
import 'screens/onboarding/onboarding_steps.dart';
import 'screens/onboarding/phone_screen.dart';
import 'screens/onboarding/profile_screen.dart';
import 'screens/onboarding/status_screens.dart';
import 'theme/app_theme.dart';

/// Pages for people who are not signed in.
const _publicPaths = {'/login', '/signup', '/verify-email', '/forgot-password', '/under-18'};

final routerProvider = Provider<GoRouter>((ref) {
  final session = ref.watch(sessionProvider);
  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: session,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      if (session.user == null) return _publicPaths.contains(loc) ? null : '/login';
      final profile = session.profile;
      if (profile == null) return loc == '/loading' ? null : '/loading';
      // Password reset (T014): after the reset code or link, only the new-password page opens,
      // and it stays open for "Password changed" until the person taps Continue.
      final newPassword = session.mustSetPassword || session.showingPasswordChanged;
      // Admins (T026): the authenticator step first, then only the admin pages. It also comes
      // before a new password, which Supabase refuses for an admin without it.
      switch (session.adminAccess) {
        case AdminAccess.needsSecondStep:
          return loc == '/admin/second-step' ? null : '/admin/second-step';
        case AdminAccess.ok:
          if (newPassword) break;
          return loc.startsWith('/admin') && loc != '/admin/second-step' ? null : '/admin';
        case AdminAccess.notAdmin:
          break;
      }
      if (newPassword) return loc == '/new-password' ? null : '/new-password';
      // An account made with Google or Apple confirms its name once, before the phone step.
      if (profile.status == AccountStatus.emailVerified && !profile.nameConfirmed) {
        return loc == '/onboarding/name' ? null : '/onboarding/name';
      }
      // Signed in: each account status has exactly one place to be (T021).
      final target = routeForStatus(profile.status);
      return loc == target ? null : target;
    },
    routes: [
      GoRoute(path: '/', builder: (context, state) => const HomeScreen()),
      GoRoute(path: '/loading', builder: (context, state) => const LoadingScreen()),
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
      GoRoute(path: '/new-password', builder: (context, state) => const NewPasswordScreen()),
      GoRoute(path: '/under-18', builder: (context, state) => const Under18Screen()),
      GoRoute(path: '/onboarding/name', builder: (context, state) => const NameScreen()),
      GoRoute(path: '/onboarding/phone', builder: (context, state) => const PhoneScreen()),
      GoRoute(path: '/onboarding/profile', builder: (context, state) => const ProfileScreen()),
      GoRoute(path: '/onboarding/pending', builder: (context, state) => const PendingScreen()),
      GoRoute(path: '/onboarding/nin', builder: (context, state) => const NinScreen()),
      GoRoute(path: '/onboarding/identity', builder: (context, state) => const IdentityScreen()),
      GoRoute(path: '/suspended', builder: (context, state) => const SuspendedScreen()),
      GoRoute(path: '/admin', builder: (context, state) => const ReviewQueueScreen()),
      GoRoute(path: '/admin/people', builder: (context, state) => const PeopleScreen()),
      GoRoute(path: '/admin/log', builder: (context, state) => const AuditLogScreen()),
      GoRoute(path: '/admin/second-step', builder: (context, state) => const AdminSecondStepScreen()),
      GoRoute(
        path: '/admin/review/:id',
        builder: (context, state) => ReviewDetailScreen(userId: state.pathParameters['id']!),
      ),
    ],
  );
  ref.onDispose(router.dispose);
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
