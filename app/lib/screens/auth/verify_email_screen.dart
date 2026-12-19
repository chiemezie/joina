import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/auth_providers.dart';
import '../../auth/validators.dart';
import 'auth_widgets.dart';

/// T015: the person cannot go further until they enter the code sent to their email.
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key, required this.email});

  final String email;

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  static const resendWait = 60;

  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _info;
  int _wait = resendWait;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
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

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    await runAuthAction(
      setBusy: (b) => setState(() => _busy = b),
      setError: (e) => setState(() => _error = e),
      action: () => ref.read(authRepositoryProvider).confirmEmail(email: widget.email, code: _code.text.trim()),
    );
    // On success the router moves the person on.
  }

  Future<void> _resend() async {
    final ok = await runAuthAction(
      setBusy: (b) => setState(() => _busy = b),
      setError: (e) => setState(() => _error = e),
      action: () => ref.read(authRepositoryProvider).resendEmailCode(email: widget.email),
    );
    if (ok && mounted) {
      setState(() => _info = 'A new code is on its way.');
      _startTimer();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: 'Confirm your email',
      // Until Joina has its own email sender (T010), Supabase's built-in email has a link, not a code.
      subtitle: 'We sent an email to ${widget.email}. Enter the 6-digit code from it, or tap the link in it '
          'and then log in. It can take a minute, and may land in spam.',
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
              const SizedBox(height: 12),
              FormError(_error),
              if (_info != null)
                Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_info!)),
              SubmitButton(label: 'Confirm', busy: _busy, onPressed: _submit),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextButton(
          key: const Key('resend'),
          onPressed: _busy || _wait > 0 ? null : _resend,
          child: Text(_wait > 0 ? 'Send a new code in ${_wait}s' : 'Send a new code'),
        ),
        TextButton(
          onPressed: () => context.go('/login'),
          child: const Text('I tapped the link. Log in'),
        ),
      ],
    );
  }
}
