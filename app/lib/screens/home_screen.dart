import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_providers.dart';
import '../config/env.dart';

/// Signed-in landing page. The onboarding steps (phone, profile, pending review) come next (T017-T021).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final repo = ref.watch(authRepositoryProvider);
    final user = repo.currentUser;
    final firstName = (user?.fullName ?? '').split(' ').first;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Joina', style: text.displaySmall),
                const SizedBox(height: 8),
                Text(firstName.isEmpty ? 'You are logged in.' : 'Hi $firstName, you are logged in.',
                    style: text.titleMedium),
                const SizedBox(height: 24),
                OutlinedButton(
                  key: const Key('log-out'),
                  onPressed: () => repo.logOut(),
                  child: const Text('Log out'),
                ),
                if (!Env.isLive) ...[
                  const SizedBox(height: 24),
                  Text(
                    Env.hasSupabase ? '${Env.name} build' : '${Env.name} build, no server: every code is 123456',
                    key: const Key('env-label'),
                    style: text.labelSmall,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
