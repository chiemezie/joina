import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/auth_providers.dart';
import '../../auth/validators.dart';
import 'auth_widgets.dart';

/// T014 password reset, steps 1 and 2: the email, then the emailed code.
/// Step 3, the new password, is [NewPasswordScreen]: once the code is right the person is signed in
/// and the router takes them there, and nowhere else, until the password is set.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.email = ''});

  final String email;

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  static const resendWait = 60;

  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _error;
  String? _info;
  int _wait = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _wait = resendWait);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (_wait <= 1) t.cancel();
      setState(() => _wait = _wait - 1);
    });
  }

  Future<bool> _send() => runAuthAction(
    setBusy: (b) => setState(() => _busy = b),
    setError: (e) => setState(() => _error = e),
    action: () => ref.read(authRepositoryProvider).sendPasswordResetCode(email: _email.text.trim()),
  );

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (!_codeSent) {
      if (await _send() && mounted) {
        setState(() => _codeSent = true);
        _startTimer();
      }
      return;
    }
    await runAuthAction(
      setBusy: (b) => setState(() => _busy = b),
      setError: (e) => setState(() => _error = e),
      action: () => ref
          .read(authRepositoryProvider)
          .confirmPasswordResetCode(email: _email.text.trim(), code: _code.text.trim()),
    );
    // On success the person is signed in and the router takes them to the new-password page.
  }

  Future<void> _resend() async {
    if (await _send() && mounted) {
      setState(() => _info = 'A new email is on its way.');
      _startTimer();
    }
  }

  void _changeEmail() {
    _timer?.cancel();
    setState(() {
      _codeSent = false;
      _code.clear();
      _error = null;
      _info = null;
      _wait = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: _codeSent ? 'Check your email' : 'Reset your password',
      // The answer is the same whether or not the account exists, so nobody can use this page to
      // find out who has a Joina account. Until Joina has its own email sender (T010), Supabase's
      // built-in email has a link, not a code.
      subtitle: _codeSent
          ? 'If there is a Joina account for ${_email.text.trim()}, we have emailed it. Enter the 6-digit '
                'code from the email, or tap the link in it and choose your new password there. '
                'It can take a minute, and may land in spam.'
          : 'Enter the email you use for Joina and we will send you a code.',
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_codeSent)
                TextFormField(
                  key: const Key('email'),
                  controller: _email,
                  decoration: const InputDecoration(labelText: 'Email'),
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  validator: Validators.email,
                  onFieldSubmitted: (_) => _submit(),
                )
              else
                TextFormField(
                  key: const Key('code'),
                  controller: _code,
                  decoration: const InputDecoration(labelText: '6-digit code'),
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  maxLength: 6,
                  validator: Validators.code,
                  onFieldSubmitted: (_) => _submit(),
                ),
              SizedBox(height: _codeSent ? 12 : 20),
              FormError(_error),
              if (_info != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_info!)),
              SubmitButton(label: _codeSent ? 'Continue' : 'Send code', busy: _busy, onPressed: _submit),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_codeSent) ...[
          TextButton(
            key: const Key('resend'),
            onPressed: _busy || _wait > 0 ? null : _resend,
            child: Text(_wait > 0 ? 'Send a new email in ${_wait}s' : 'Send a new email'),
          ),
          TextButton(onPressed: _busy ? null : _changeEmail, child: const Text('Use a different email')),
        ],
        TextButton(
          onPressed: () => context.go('/login'),
          child: const Text('Back to log in'),
        ),
      ],
    );
  }
}
