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
