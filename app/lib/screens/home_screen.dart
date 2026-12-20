import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_providers.dart';
import '../config/env.dart';
import '../theme/app_theme.dart';
import '../widgets/joina_logo.dart';

/// Home for verified people. Finding and posting rides arrive in Week 3 (T047-T058).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final name = ref.read(sessionProvider).profile?.firstName ?? '';
    void soon() => ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Finding and posting rides opens soon.')));
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
              children: [
                Row(
                  children: [
                    const JoinaLogo(),
                    const Spacer(),
                    TextButton(
                      key: const Key('log-out'),
                      onPressed: () => ref.read(authRepositoryProvider).logOut(),
                      child: const Text('Log out'),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                Text(name.isEmpty ? 'Someone\'s already going your way.' : 'Hi $name, someone\'s already going your way.',
                    style: text.headlineMedium),
                const SizedBox(height: 10),
                Text('Find a ride to or from the airport, or share the one you\'ve booked.',
                    style: text.bodyMedium?.copyWith(fontSize: 16)),
                const SizedBox(height: 24),
                FilledButton(onPressed: soon, child: const Text('Find a ride')),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: soon, child: const Text('Share my ride')),
                if (!Env.isLive) ...[
                  const SizedBox(height: 32),
                  Center(
                    child: Text(
                      Env.hasSupabase ? '${Env.name} build' : '${Env.name} build, no server: every code is 123456',
                      key: const Key('env-label'),
                      style: text.labelSmall?.copyWith(color: JoinaColors.muted),
                    ),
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
