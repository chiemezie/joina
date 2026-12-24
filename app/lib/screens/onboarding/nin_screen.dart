import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/auth_providers.dart';
import '../../profile/profile.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';

/// Consent wording shown beside the tick box. Placeholder until the product owner's T016 text arrives.
const ninConsentText =
    'I agree that Joina can check my NIN with a licensed identity verification service, '
    'to confirm that my name, date of birth and gender match my profile. '
    'Joina does not keep my full NIN after the check.';

/// T031: the NIN step, shown only after the photo is approved.
class NinScreen extends ConsumerStatefulWidget {
  const NinScreen({super.key});

  @override
  ConsumerState<NinScreen> createState() => _NinScreenState();
}

class _NinScreenState extends ConsumerState<NinScreen> {
  final _nin = TextEditingController();
  bool _consent = false;
  bool _busy = false;
  String? _error;
  bool _notAvailable = false;

  @override
  void dispose() {
    _nin.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final nin = normaliseNin(_nin.text);
    if (nin == null) {
      setState(() => _error = 'Your NIN is 11 digits. Check the number and try again.');
      return;
    }
    if (!_consent) {
      setState(() => _error = 'Tick the box to agree to the check.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String result;
    try {
      result = await ref.read(profileRepositoryProvider).submitNin(nin);
    } catch (_) {
      result = 'error';
    }
    if (!mounted) return;
    switch (result) {
      case 'not_available':
        setState(() {
          _busy = false;
          _notAvailable = true;
        });
      case 'error':
        setState(() {
          _busy = false;
          _error = 'Couldn\'t reach Joina. Check your connection and try again. Your check has not been used.';
        });
      case 'nin_check_limit_reached':
        setState(() {
          _busy = false;
          _error = 'Your NIN check has already been used. The Joina team will contact you about another try.';
        });
      default:
        // verified or a mismatch: the account status has moved on, and the router shows the result.
        await ref.read(sessionProvider).refresh();
        if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = ref.read(sessionProvider).profile?.firstName ?? '';
    final ready = normaliseNin(_nin.text) != null && _consent;
    return JoinaPage(
      step: 'Last step',
      title: name.isEmpty ? 'Your photo is approved' : 'Your photo is approved, $name',
      subtitle:
          'Confirm your identity with your National Identification Number (NIN). '
          'This is what lets everyone on Joina trust who they ride with.',
      onLogOut: () => ref.read(authRepositoryProvider).logOut(),
      bottom: [
        FilledButton(
          key: const Key('check-nin'),
          onPressed: _busy || !ready || _notAvailable ? null : _submit,
          child: Text(_busy ? 'Checking…' : 'Check my NIN'),
        ),
      ],
      children: [
        if (_notAvailable) ...[
          const Notice(
            'NIN checks open soon. Your number has not been checked or kept, and your one check is still unused. We\'ll let you know when you can '
            'finish this step.',
            title: 'Not open yet',
            kind: NoticeKind.warning,
          ),

          const SizedBox(height: 20),
        ],
        TextField(
          key: const Key('nin'),
          controller: _nin,
          enabled: !_notAvailable,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(11)],
          decoration: const InputDecoration(labelText: 'NIN', hintText: '11 digits', counterText: ''),
          onChanged: (_) => setState(() => _error = null),
        ),
        const SizedBox(height: 8),
        const Text(
          'Your NIN is on your NIN slip or in the NIMC app. You can also dial *346# from the phone number '
          'linked to it.',
          style: TextStyle(color: JoinaColors.muted, fontSize: 13, height: 1.4),
        ),
        const SizedBox(height: 20),
        JoinaCard(
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
          child: Material(
            type: MaterialType.transparency,
            child: CheckboxListTile(
              key: const Key('nin-consent'),
              value: _consent,
              onChanged: _notAvailable ? null : (v) => setState(() => _consent = v ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: const Text(ninConsentText, style: TextStyle(height: 1.45, fontSize: 14, color: JoinaColors.ink)),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Notice('You get one check, so make sure the number is right before you send it.'),
        if (_error != null) ...[const SizedBox(height: 14), Notice(_error!, kind: NoticeKind.error)],
      ],
    );
  }
}
