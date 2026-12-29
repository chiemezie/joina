import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/auth_providers.dart';
import '../../profile/profile.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';

/// Step 4: waiting for a reviewer to look at the photo (T021, T042).
class PendingScreen extends ConsumerStatefulWidget {
  const PendingScreen({super.key});

  @override
  ConsumerState<PendingScreen> createState() => _PendingScreenState();
}

class _PendingScreenState extends ConsumerState<PendingScreen> {
  bool _checking = false;

  Future<void> _check() async {
    setState(() => _checking = true);
    await ref.read(sessionProvider).refresh();
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    final name = ref.read(sessionProvider).profile?.firstName ?? '';
    return JoinaPage(
      step: 'Step 4 of 4',
      title: name.isEmpty ? 'Thanks, we\'re checking your profile' : 'Thanks $name, we\'re checking your profile',
      subtitle: 'A member of the Joina team looks at every photo, so everyone on Joina is who they say they are. '
          'We\'ll email you as soon as it\'s done.',
      onLogOut: () => ref.read(authRepositoryProvider).logOut(),
      bottom: [
        OutlinedButton(
          key: const Key('check-status'),
          onPressed: _checking ? null : _check,
          child: Text(_checking ? 'Checking…' : 'Check again'),
        ),
      ],
      children: const [
        _Progress(done: 3),
        SizedBox(height: 24),
        Notice('Next, once your photo is approved, you confirm your identity with your NIN. '
            'Then you can find and share rides.', title: 'What happens next'),
      ],
    );
  }
}

/// The NIN check's result: running or failed (T033). The NIN step itself is NinScreen (T031).
class IdentityScreen extends ConsumerWidget {
  const IdentityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.read(sessionProvider).profile?.status;
    final (title, body, kind) = switch (status) {
      AccountStatus.ninSubmitted => (
          'We\'re checking your NIN',
          'This usually takes a few minutes. We\'ll email you when it\'s done.',
          NoticeKind.warning,
        ),
      AccountStatus.ninFailed => (
          'We couldn\'t confirm your NIN',
          'Either no NIN record was found for that number, or the name, date of birth or gender on it '
              'didn\'t match your profile. The Joina team will contact you about trying again.',
          NoticeKind.error,
        ),
      _ => (
          'Your photo is approved',
          'The last step is to confirm your identity with your NIN. This step opens soon, and we\'ll email you when it does.',
          NoticeKind.info,
        ),
    };
    return JoinaPage(
      step: 'Almost there',
      title: title,
      onLogOut: () => ref.read(authRepositoryProvider).logOut(),
      bottom: [
        OutlinedButton(onPressed: () => ref.read(sessionProvider).refresh(), child: const Text('Check again')),
      ],
      children: [const _Progress(done: 4), const SizedBox(height: 24), Notice(body, kind: kind)],
    );
  }
}

class SuspendedScreen extends ConsumerWidget {
  const SuspendedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return JoinaPage(
      title: 'Your account is on hold',
      subtitle: 'The Joina team has paused your account. If you think this is a mistake, reply to the email we sent you.',
      onLogOut: () => ref.read(authRepositoryProvider).logOut(),
      children: const [],
    );
  }
}

/// T020: shown after an under-18 date of birth. The account has already been deleted.
class Under18Screen extends StatelessWidget {
  const Under18Screen({super.key});

  @override
  Widget build(BuildContext context) {
    return JoinaPage(
      title: 'Joina is for adults',
      subtitle: 'You need to be 18 or over to use Joina, so we couldn\'t create your account. '
          'We haven\'t kept any of your details.',
      bottom: [FilledButton(onPressed: () => context.go('/login'), child: const Text('OK'))],
      children: const [],
    );
  }
}

class LoadingScreen extends ConsumerWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.read(sessionProvider);
    if (!session.loadFailed) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return JoinaPage(
      title: 'We couldn\'t load your account',
      subtitle: 'Please check your connection and try again.',
      onLogOut: () => ref.read(authRepositoryProvider).logOut(),
      bottom: [FilledButton(onPressed: session.refresh, child: const Text('Try again'))],
      children: const [],
    );
  }
}

/// Four dots for the four onboarding steps.
class _Progress extends StatelessWidget {
  const _Progress({required this.done});

  final int done;

  @override
  Widget build(BuildContext context) {
    const labels = ['Email', 'Phone', 'Profile', 'Review'];
    return JoinaCard(
      child: Column(
        children: [
          for (var i = 0; i < labels.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: i == labels.length - 1 ? 0 : 12),
              child: Row(
                children: [
                  Icon(
                    i < done ? Icons.check_circle : Icons.radio_button_unchecked,
                    color: i < done ? JoinaColors.tealDark : JoinaColors.line,
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(labels[i], style: const TextStyle(fontSize: 16, color: JoinaColors.ink))),
                  Text(
                    i < done ? 'Done' : (i == done ? 'In progress' : ''),
                    style: TextStyle(color: i < done ? JoinaColors.mintText : const Color(0xFF8A5A00), fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
