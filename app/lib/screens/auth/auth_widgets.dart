import 'package:material_ui/material_ui.dart';

import '../../auth/auth_repository.dart';

import '../../widgets/ui.dart';

/// Layout for the sign-in screens, in the Joina look.
class AuthPage extends StatelessWidget {
  const AuthPage({super.key, required this.title, this.subtitle, required this.children});

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => JoinaPage(title: title, subtitle: subtitle, children: children);
}

/// Shows the latest error under a form.
class FormError extends StatelessWidget {
  const FormError(this.message, {super.key});

  final String? message;

  @override
  Widget build(BuildContext context) {
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Notice(message!, key: const Key('form-error'), kind: NoticeKind.error),
    );
  }
}

class SubmitButton extends StatelessWidget {
  const SubmitButton({super.key, required this.label, required this.busy, required this.onPressed});

  final String label;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: busy ? null : onPressed,
      child: busy
          ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : Text(label),
    );
  }
}

/// A password box with an eye button to show or hide what was typed.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.helperText,
    this.isNew = false,
    this.validator,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String? helperText;

  /// True when the person is choosing a password, so password managers offer to save it.
  final bool isNew;
  final String? Function(String?)? validator;
  final VoidCallback? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      decoration: InputDecoration(
        labelText: widget.label,
        helperText: widget.helperText,
        suffixIcon: IconButton(
          key: const Key('show-password'),
          tooltip: _hidden ? 'Show password' : 'Hide password',
          icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
          onPressed: () => setState(() => _hidden = !_hidden),
        ),
      ),
      obscureText: _hidden,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: [widget.isNew ? AutofillHints.newPassword : AutofillHints.password],
      validator: widget.validator,
      onFieldSubmitted: (_) => widget.onSubmitted?.call(),
    );
  }
}

/// Runs [action], keeping [setBusy] and [setError] up to date. Returns true when it worked.
Future<bool> runAuthAction({
  required void Function(bool) setBusy,
  required void Function(String?) setError,
  required Future<void> Function() action,
  void Function(AuthFailure)? onFailure,
}) async {
  setError(null);
  setBusy(true);
  try {
    await action();
    return true;
  } on AuthFailure catch (f) {
    if (onFailure != null) {
      onFailure(f);
    } else {
      setError(f.message);
    }
    return false;
  } catch (_) {
    setError('Something went wrong. Please check your connection and try again.');
    return false;
  } finally {
    setBusy(false);
  }
}
