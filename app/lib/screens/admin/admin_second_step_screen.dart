import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../admin/admin_repository.dart';
import '../../auth/auth_providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';

/// T026: admins enter a code from an authenticator app after their password.
/// The first time, they set the app up here.
class AdminSecondStepScreen extends ConsumerStatefulWidget {
  const AdminSecondStepScreen({super.key});

  @override
  ConsumerState<AdminSecondStepScreen> createState() => _AdminSecondStepScreenState();
}

class _AdminSecondStepScreenState extends ConsumerState<AdminSecondStepScreen> {
  final _code = TextEditingController();
  bool? _hasAuthenticator;
  AuthenticatorSetup? _setup;
  String? _error;
  bool _busy = false;

  AdminRepository get _admin => ref.read(adminRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final has = await _admin.hasAuthenticator();
      final setup = has ? null : await _admin.startAuthenticatorSetup();
      if (!mounted) return;
      setState(() {
        _hasAuthenticator = has;
        _setup = setup;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Couldn\'t reach Joina. Check your connection and reload the page.');
    }
  }

  Future<void> _submit() async {
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'Enter the 6-digit code from the app.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = _setup != null
        ? await _admin.confirmAuthenticator(_setup!.factorId, code)
        : await _admin.enterAuthenticatorCode(code);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _error = 'That code didn\'t work. Codes change every 30 seconds, so try the current one.';
      });
      return;
    }
    await ref.read(sessionProvider).refresh();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final setup = _setup;
    final loading = _hasAuthenticator == null && _error == null;
    return JoinaPage(
      step: 'Admin',
      title: setup != null ? 'Protect your admin account' : 'Enter your admin code',
      subtitle: setup != null
          ? 'Admin accounts need a second step after the password: a 6-digit code from an authenticator app '
                'on your phone. You set it up once.'
          : 'Open your authenticator app and enter the 6-digit code shown for Joina.',
      onLogOut: () => ref.read(authRepositoryProvider).logOut(),
      bottom: [
        if (!loading)
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? 'Checking…' : (setup != null ? 'Turn on and continue' : 'Continue')),
          ),
      ],
      children: [
        if (loading) const Center(child: CircularProgressIndicator()),
        if (setup != null) ...[
          const _StepText(
            1,
            'Install an authenticator app on your phone, for example Google Authenticator, '
            'Microsoft Authenticator or 1Password.',
          ),
          const SizedBox(height: 14),
          const _StepText(
            2,
            'In the app, add an account and scan this code. Or choose "enter a setup key" and type the key below it.',
          ),
          const SizedBox(height: 16),
          Center(
            child: JoinaCard(
              padding: const EdgeInsets.all(14),
              child: QrImageView(key: const Key('qr'), data: setup.otpauthUri, size: 188, padding: EdgeInsets.zero),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: SelectableText(
                  setup.secret,
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Copy key',
                icon: const Icon(Icons.copy, size: 18),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: setup.secret));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Key copied')));
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          const _StepText(3, 'Type the 6-digit code the app now shows for Joina.'),
          const SizedBox(height: 12),
        ],
        if (!loading)
          TextField(
            key: const Key('admin-code'),
            controller: _code,
            keyboardType: TextInputType.number,
            maxLength: 6,
            autofillHints: const [AutofillHints.oneTimeCode],
            decoration: const InputDecoration(labelText: '6-digit code', counterText: ''),
            onSubmitted: (_) => _submit(),
          ),
        if (_error != null) ...[const SizedBox(height: 14), Notice(_error!, kind: NoticeKind.error)],
        if (setup != null) ...[
          const SizedBox(height: 18),
          const Notice('If you lose your phone, another admin can reset this in Supabase. See docs/admin.md.'),
        ],
      ],
    );
  }
}

class _StepText extends StatelessWidget {
  const _StepText(this.n, this.text);

  final int n;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: JoinaColors.mint,
          child: Text(
            '$n',
            style: const TextStyle(color: JoinaColors.mintText, fontWeight: FontWeight.w700, fontSize: 13),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: const TextStyle(height: 1.45))),
      ],
    );
  }
}
