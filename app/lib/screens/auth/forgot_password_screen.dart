import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/auth_providers.dart';
import '../../auth/validators.dart';
import 'auth_widgets.dart';

/// T014 password reset: email, then the emailed code and a new password.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.email = ''});

  final String email;

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final repo = ref.read(authRepositoryProvider);
    final email = _email.text.trim();
    if (!_codeSent) {
      final ok = await runAuthAction(
        setBusy: (b) => setState(() => _busy = b),
        setError: (e) => setState(() => _error = e),
        action: () => repo.sendPasswordResetCode(email: email),
      );
      if (ok) setState(() => _codeSent = true);
      return;
    }
    await runAuthAction(
      setBusy: (b) => setState(() => _busy = b),
      setError: (e) => setState(() => _error = e),
      action: () => repo.resetPassword(email: email, code: _code.text.trim(), newPassword: _password.text),
    );
    // On success the person is signed in and the router moves them on.
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: 'Reset your password',
      subtitle: _codeSent
          ? 'If there is a Joina account for ${_email.text.trim()}, we have emailed it a 6-digit code.'
          : 'Enter your email and we will send you a code.',
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const Key('email'),
                controller: _email,
                enabled: !_codeSent,
                decoration: const InputDecoration(labelText: 'Email'),
                keyboardType: TextInputType.emailAddress,
                validator: Validators.email,
              ),
              if (_codeSent) ...[
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('code'),
                  controller: _code,
                  decoration: const InputDecoration(labelText: '6-digit code'),
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  maxLength: 6,
                  validator: Validators.code,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('password'),
                  controller: _password,
                  decoration: const InputDecoration(
                    labelText: 'New password',
                    helperText: 'At least 8 characters, with letters and numbers',
                  ),
                  obscureText: true,
                  autofillHints: const [AutofillHints.newPassword],
                  validator: Validators.password,
                  onFieldSubmitted: (_) => _submit(),
                ),
              ],
              const SizedBox(height: 20),
              FormError(_error),
              SubmitButton(label: _codeSent ? 'Set new password' : 'Send code', busy: _busy, onPressed: _submit),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => context.go('/login'),
          child: const Text('Back to log in'),
        ),
      ],
    );
  }
}
