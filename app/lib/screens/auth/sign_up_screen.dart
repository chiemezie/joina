import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/auth_providers.dart';
import '../../auth/validators.dart';
import 'auth_widgets.dart';

/// T014: name, email and password.
class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final email = _email.text.trim();
    final ok = await runAuthAction(
      setBusy: (b) => setState(() => _busy = b),
      setError: (e) => setState(() => _error = e),
      action: () => ref.read(authRepositoryProvider).signUp(
            fullName: _name.text.trim().replaceAll(RegExp(r'\s+'), ' '),
            email: email,
            password: _password.text,
          ),
    );
    if (ok && mounted) context.go(Uri(path: '/verify-email', queryParameters: {'email': email}).toString());
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: 'Create your account',
      subtitle: 'Use your real name. It is checked against your photo and NIN later.',
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const Key('name'),
                controller: _name,
                decoration: const InputDecoration(labelText: 'Full name'),
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name],
                validator: Validators.fullName,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('email'),
                controller: _email,
                decoration: const InputDecoration(labelText: 'Email'),
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                validator: Validators.email,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('password'),
                controller: _password,
                decoration: const InputDecoration(
                  labelText: 'Password',
                  helperText: 'At least 8 characters, with letters and numbers',
                ),
                obscureText: true,
                autofillHints: const [AutofillHints.newPassword],
                validator: Validators.password,
                onFieldSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 20),
              FormError(_error),
              SubmitButton(label: 'Create account', busy: _busy, onPressed: _submit),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => context.go('/login'),
          child: const Text('Already have an account? Log in'),
        ),
      ],
    );
  }
}
