import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_providers.dart';
import '../widgets/ui.dart';

/// What a rider sees if they log in on the website, which is for the Joina team only (T100).
class UseTheAppScreen extends ConsumerWidget {
  const UseTheAppScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return JoinaPage(
      title: 'Joina is on your phone',
      subtitle: 'Open the Joina app on your Android phone or iPhone and log in there to carry on.',
      onLogOut: () => ref.read(authRepositoryProvider).logOut(),
      children: const [Notice('This website is only for the Joina team.', key: Key('team-only'))],
    );
  }
}
