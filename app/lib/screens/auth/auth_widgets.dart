import 'package:material_ui/material_ui.dart';

import '../../auth/auth_repository.dart';

/// Plain layout for the sign-in screens until the designs (T013) are applied in T017.
class AuthPage extends StatelessWidget {
  const AuthPage({super.key, required this.title, this.subtitle, required this.children});

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Joina', style: text.titleMedium?.copyWith(color: Theme.of(context).colorScheme.primary)),
                  const SizedBox(height: 16),
                  Text(title, style: text.headlineSmall),
                  if (subtitle != null) ...[
                    const SizedBox(height: 8),
                    Text(subtitle!, style: text.bodyMedium),
                  ],
                  const SizedBox(height: 24),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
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
      child: Text(
        message!,
        key: const Key('form-error'),
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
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
