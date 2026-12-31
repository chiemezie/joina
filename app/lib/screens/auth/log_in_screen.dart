import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/auth_providers.dart';
import '../../auth/validators.dart';
import '../../widgets/ui.dart';
import '../admin/admin_routes.dart';
import 'auth_widgets.dart';
import 'social_sign_in.dart';

class LogInScreen extends ConsumerStatefulWidget {
  const LogInScreen({super.key});

  @override
  ConsumerState<LogInScreen> createState() => _LogInScreenState();
}

class _LogInScreenState extends ConsumerState<LogInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final repo = ref.read(authRepositoryProvider);
    final email = _email.text.trim();
    await runAuthAction(
      setBusy: (b) => setState(() => _busy = b),
      setError: (e) => setState(() => _error = e),
      action: () => repo.logIn(email: email, password: _password.text),
      onFailure: (f) async {
        if (!f.needsEmailCode) {
          setState(() => _error = f.message);
          return;
        }
        try {
          await repo.resendEmailCode(email: email);
        } catch (_) {}
        if (mounted) context.go(Uri(path: '/verify-email', queryParameters: {'email': email}).toString());
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // The website is for the Joina team only (T100): no sign-up there.
    final teamWebsite = ref.watch(teamWebsiteProvider);
    return AuthPage(
      title: 'Log in',
      children: [
        if (teamWebsite) ...[
          const Notice(
            'This website is for the Joina team. To ride with Joina, use the Joina app on your phone.',
            key: Key('team-only'),
          ),
          const SizedBox(height: 20),
        ],
        if (ref.watch(emailLinkFailedProvider)) ...[
          const Notice(
            'That email link has expired or was already used. To reset your password, tap '
            '"Forgot your password?" below and ask for a new one.',
            key: Key('email-link-failed'),
            kind: NoticeKind.warning,
          ),
          const SizedBox(height: 20),
        ],
        const SocialSignIn(),
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const Key('email'),
                controller: _email,
                decoration: const InputDecoration(labelText: 'Email'),
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                validator: Validators.email,
              ),
              const SizedBox(height: 12),
              PasswordField(
                key: const Key('password'),
                controller: _password,
                label: 'Password',
                validator: (v) => (v ?? '').isEmpty ? 'Enter your password' : null,
                onSubmitted: _submit,
              ),
              const SizedBox(height: 20),
              FormError(_error),
              SubmitButton(label: 'Log in', busy: _busy, onPressed: _submit),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => context.go(Uri(path: '/forgot-password', queryParameters: {'email': _email.text.trim()}).toString()),
          child: const Text('Forgot your password?'),
        ),
        if (!teamWebsite)
          TextButton(
            onPressed: () => context.go('/signup'),
            child: const Text('New to Joina? Create an account'),
          ),
      ],
    );
  }
}
