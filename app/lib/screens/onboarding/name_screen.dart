import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/auth_providers.dart';
import '../../auth/validators.dart';
import '../../widgets/ui.dart';
import '../auth/auth_widgets.dart';

/// For accounts made with Google or Apple: the person confirms their real name, once, before the
/// phone step. Google's name is often a nickname and Apple usually gives none, and Joina checks
/// the name against the NIN later. People who sign up by email typed theirs on the sign-up form.
class NameScreen extends ConsumerStatefulWidget {
  const NameScreen({super.key});

  @override
  ConsumerState<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends ConsumerState<NameScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Start from what Google or Apple gave, if anything.
    final session = ref.read(sessionProvider);
    final given = (session.profile?.fullName ?? '').trim();
    _name = TextEditingController(text: given.isNotEmpty ? given : (session.user?.fullName ?? '').trim());
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref.read(profileRepositoryProvider).confirmName(_name.text);
      if (!mounted) return;
      if (result == 'invalid_name') {
        setState(() => _error = 'Enter your first and last name.');
      } else {
        // ok, or already_confirmed: either way the router moves the person on.
        await ref.read(sessionProvider).refresh();
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong. Please check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return JoinaPage(
      step: 'Step 1 of 4',
      title: 'Confirm your name',
      subtitle: 'Use your real name, as it is on your NIN. It is checked against your photo and NIN later, '
          'and you can\'t change it afterwards.',
      onLogOut: () => ref.read(authRepositoryProvider).logOut(),
      bottom: [SubmitButton(label: 'Continue', busy: _busy, onPressed: _submit)],
      children: [
        Form(
          key: _form,
          child: TextFormField(
            key: const Key('name'),
            controller: _name,
            decoration: const InputDecoration(labelText: 'Full name'),
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            validator: Validators.fullName,
            onFieldSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(height: 12),
        FormError(_error),
      ],
    );
  }
}
