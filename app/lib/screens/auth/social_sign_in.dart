import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart' show SignInWithAppleButton;

import '../../auth/auth_providers.dart';
import '../../auth/auth_repository.dart';
import '../../theme/app_theme.dart';
import 'auth_widgets.dart';

/// "Continue with Apple" and "Continue with Google", above the email form on Log in and Create
/// account. Shows nothing where neither is offered (the website, and builds without the settings).
///
/// Apple comes first on iPhone, as Apple asks. Both buttons follow the makers' own rules for how
/// they look: Apple's black button with its logo, Google's white button with the "G".
class SocialSignIn extends ConsumerStatefulWidget {
  const SocialSignIn({super.key});

  @override
  ConsumerState<SocialSignIn> createState() => _SocialSignInState();
}

class _SocialSignInState extends ConsumerState<SocialSignIn> {
  static const _height = 56.0;
  static const _radius = BorderRadius.all(Radius.circular(14));

  SignInMethod? _busy;
  String? _error;

  Future<void> _continueWith(SignInMethod method) async {
    await runAuthAction(
      setBusy: (b) {
        if (mounted) setState(() => _busy = b ? method : null);
      },
      setError: (e) {
        if (mounted) setState(() => _error = e);
      },
      // Closing the sheet is not an error: the person just stays here.
      action: () => ref.read(authRepositoryProvider).signInWith(method),
    );
    // On success the router moves the person on.
  }

  @override
  Widget build(BuildContext context) {
    final methods = ref.watch(authRepositoryProvider).signInMethods;
    if (methods.isEmpty) return const SizedBox.shrink();
    final busy = _busy != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (methods.contains(SignInMethod.apple)) ...[
          SignInWithAppleButton(
            key: const Key('continue-apple'),
            text: 'Continue with Apple',
            height: _height,
            borderRadius: _radius,
            onPressed: busy ? null : () => _continueWith(SignInMethod.apple),
          ),
          const SizedBox(height: 12),
        ],
        if (methods.contains(SignInMethod.google)) ...[
          OutlinedButton(
            key: const Key('continue-google'),
            onPressed: busy ? null : () => _continueWith(SignInMethod.google),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF1F1F1F),
              side: const BorderSide(color: Color(0xFF747775)),
              minimumSize: const Size.fromHeight(_height),
              shape: const RoundedRectangleBorder(borderRadius: _radius),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SvgPicture.asset('assets/brand/google_g.svg', width: 20, height: 20, excludeFromSemantics: true),
                const SizedBox(width: 12),
                // Shrinks rather than spills when the phone's text size is set very large.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(_busy == SignInMethod.google ? 'Opening Google…' : 'Continue with Google'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        FormError(_error),
        const Padding(
          padding: EdgeInsets.only(top: 4, bottom: 16),
          child: Row(
            children: [
              Expanded(child: Divider(color: JoinaColors.line)),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: Text('or', style: TextStyle(color: JoinaColors.muted, fontWeight: FontWeight.w600)),
              ),
              Expanded(child: Divider(color: JoinaColors.line)),
            ],
          ),
        ),
      ],
    );
  }
}
