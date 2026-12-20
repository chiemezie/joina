import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/auth_providers.dart';
import '../../auth/validators.dart';
import '../../config/env.dart';
import '../../widgets/ui.dart';
import '../auth/auth_widgets.dart';

/// T018: phone number, then the 6-digit code. In test mode the code is always 123456.
class PhoneScreen extends ConsumerStatefulWidget {
  const PhoneScreen({super.key});

  @override
  ConsumerState<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends ConsumerState<PhoneScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _error;

  static const _messages = {
    'invalid_phone': 'Enter a Nigerian mobile number, for example 0803 123 4567.',
    'phone_in_use': 'This number is already on another Joina account.',
    'wait_before_resend': 'Please wait a minute before asking for another code.',
    'too_many_codes': 'Too many codes this hour. Please try again later.',
    'locked': 'Too many wrong codes. Please wait 15 minutes and try again.',
    'wrong_code': 'That code isn\'t right. Check it and try again.',
    'expired': 'That code has expired. Ask for a new one.',
    'too_many_attempts': 'Too many wrong codes. Please wait 15 minutes and try again.',
    'no_code': 'Ask for a code first.',
  };

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String> Function() call, {required String success, required VoidCallback onSuccess}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await call();
      if (!mounted) return;
      if (result == success) {
        onSuccess();
      } else {
        setState(() => _error = _messages[result] ?? 'Something went wrong. Please try again.');
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong. Please check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendCode() async {
    if (!_form.currentState!.validate()) return;
    final repo = ref.read(profileRepositoryProvider);
    await _run(() => repo.startPhoneVerification(_phone.text),
        success: 'sent', onSuccess: () => setState(() => _codeSent = true));
  }

  Future<void> _verify() async {
    if (!_form.currentState!.validate()) return;
    final repo = ref.read(profileRepositoryProvider);
    await _run(() => repo.verifyPhone(_code.text.trim()),
        success: 'ok', onSuccess: () => ref.read(sessionProvider).refresh());
  }

  @override
  Widget build(BuildContext context) {
    return JoinaPage(
      step: 'Step 2 of 4',
      title: _codeSent ? 'Enter the code' : 'Add your phone number',
      subtitle: _codeSent
          ? 'We sent a 6-digit code by text to ${_phone.text.trim()}.'
          : 'People you share a ride with see it only after you both agree. We text you a code to check it\'s yours.',
      onLogOut: () => ref.read(authRepositoryProvider).logOut(),
      bottom: [
        SubmitButton(label: _codeSent ? 'Verify phone' : 'Send code', busy: _busy, onPressed: _codeSent ? _verify : _sendCode),
        if (_codeSent)
          OutlinedButton(
            onPressed: _busy ? null : () => setState(() {
              _codeSent = false;
              _code.clear();
              _error = null;
            }),
            child: const Text('Change number'),
          ),
      ],
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_codeSent)
                TextFormField(
                  key: const Key('phone'),
                  controller: _phone,
                  decoration: const InputDecoration(labelText: 'Phone number', hintText: '0803 123 4567', prefixText: '🇳🇬  '),
                  keyboardType: TextInputType.phone,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  validator: (v) => (v ?? '').replaceAll(RegExp(r'[^0-9]'), '').length < 10 ? 'Enter your mobile number' : null,
                  onFieldSubmitted: (_) => _sendCode(),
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
                  onFieldSubmitted: (_) => _verify(),
                ),
              const SizedBox(height: 16),
              FormError(_error),
              if (_codeSent && !Env.isLive)
                const Notice('Test mode: no text message is sent. The code is 123456.', title: 'Testing'),
            ],
          ),
        ),
      ],
    );
  }
}
