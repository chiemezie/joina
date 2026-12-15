import 'package:material_ui/material_ui.dart';

import '../config/env.dart';

/// Blank starting page (T004). Replaced by onboarding (T017).
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Joina', style: text.displaySmall),
              const SizedBox(height: 8),
              Text('Airport rides, shared.', style: text.titleMedium),
              if (!Env.isLive) ...[
                const SizedBox(height: 24),
                Text('${Env.name} build', key: const Key('env-label'), style: text.labelSmall),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
