import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../admin/admin_repository.dart';
import '../../auth/auth_providers.dart';
import '../../auth/validators.dart';
import '../../widgets/ui.dart';
import 'auth_widgets.dart';

/// T014 password reset, step 3: choose the new password.
///
/// The router brings the person here after a reset code (the app) or a reset link (the website),
/// and keeps them here until the password is set. Cancel logs them out. An admin is asked for
/// their authenticator code first, because Supabase refuses the change without it.
class NewPasswordScreen extends ConsumerStatefulWidget {
  const NewPasswordScreen({super.key});

  @override
  ConsumerState<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends ConsumerState<NewPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final session = ref.read(sessionProvider);
    // Set first, so the router keeps this page open for "Password changed" once the reset is over.
    session.showingPasswordChanged = true;
    final ok = await runAuthAction(
      setBusy: (b) => setState(() => _busy = b),
      setError: (e) => setState(() => _error = e),
      action: () => ref.read(authRepositoryProvider).setNewPassword(_password.text),
    );
    if (!ok) session.showingPasswordChanged = false;
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.read(sessionProvider);
    // The session says when the reset is over, so the page follows it.
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) =>
          !session.mustSetPassword && session.showingPasswordChanged ? _changed(session) : _passwordForm(session),
    );
  }

  Widget _changed(Session session) {
    return JoinaPage(
      title: 'Password changed',
      subtitle: 'Use your new password the next time you log in.',
      bottom: [
        FilledButton(
          onPressed: () => session.showingPasswordChanged = false,
          child: const Text('Continue'),
        ),
      ],
      children: [
        // There is no Joina website for riders: someone who opened a reset link in a browser
        // goes back to the app.
        if (kIsWeb && session.adminAccess == AdminAccess.notAdmin)
          const Notice('If you use the Joina app on your phone, open it and log in with your new password.'),
      ],
    );
  }

  Widget _passwordForm(Session session) {
    final email = session.user?.email ?? '';
    return AuthPage(
      title: 'Choose a new password',
      subtitle: email.isEmpty ? null : 'For $email.',
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PasswordField(
                key: const Key('password'),
                controller: _password,
                label: 'New password',
                helperText: 'At least 8 characters, with letters and numbers',
                isNew: true,
                validator: Validators.password,
                onSubmitted: _submit,
              ),
              const SizedBox(height: 20),
              FormError(_error),
              SubmitButton(label: 'Save password', busy: _busy, onPressed: _submit),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextButton(
          key: const Key('cancel-reset'),
          onPressed: _busy ? null : () => ref.read(authRepositoryProvider).logOut(),
          child: const Text('Cancel and log out'),
        ),
      ],
    );
  }
}
