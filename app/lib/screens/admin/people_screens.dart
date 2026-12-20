import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../admin/admin_repository.dart';
import '../../auth/auth_providers.dart';
import '../../profile/profile.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../onboarding/onboarding_steps.dart';
import 'admin_tabs.dart';

String statusLabel(AccountStatus s) => switch (s) {
  AccountStatus.emailUnverified => 'Email not confirmed',
  AccountStatus.emailVerified => 'Needs phone',
  AccountStatus.phoneVerified => 'Needs profile',
  AccountStatus.pendingReview => 'Waiting for review',
  AccountStatus.photoRejected => 'Photo rejected',
  AccountStatus.photoApproved => 'Needs NIN',
  AccountStatus.ninSubmitted => 'NIN check running',
  AccountStatus.ninFailed => 'NIN failed',
  AccountStatus.verified => 'Verified',
  AccountStatus.suspended => 'Suspended',
};

/// The theme makes buttons full width; these sit in rows and dialogs.
const _compact = Size(0, 44);

String _when(DateTime t) =>
    '${t.day} ${monthNames[t.month - 1].substring(0, 3)}, ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Find a person and suspend or reinstate them (T039).
class PeopleScreen extends ConsumerStatefulWidget {
  const PeopleScreen({super.key});

  @override
  ConsumerState<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends ConsumerState<PeopleScreen> {
  final _query = TextEditingController();
  List<UserSummary>? _results;
  bool _searching = false;
  String? _error;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _query.text.trim();
    if (q.length < 2) {
      setState(() => _error = 'Type at least 2 letters of a name, email or phone number.');
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final r = await ref.read(adminRepositoryProvider).findUsers(q);
      if (mounted) setState(() => _results = r);
    } catch (_) {
      if (mounted) setState(() => _error = 'Couldn\'t search just now. Try again.');
    }
    if (mounted) setState(() => _searching = false);
  }

  Future<void> _suspend(UserSummary u) async {
    final reason = await showDialog<String>(context: context, builder: (context) => _SuspendDialog(u));
    if (reason == null) return;
    await _run(() => ref.read(adminRepositoryProvider).suspend(u.id, reason), '${u.fullName} is suspended.');
  }

  Future<void> _reinstate(UserSummary u) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text('Reinstate ${u.fullName}?'),
        content: const Text('They can sign in again and go back to the step they were on before.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            key: const Key('confirm-reinstate'),
            style: FilledButton.styleFrom(minimumSize: _compact),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reinstate'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() => ref.read(adminRepositoryProvider).reinstate(u.id), '${u.fullName} is reinstated.');
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
    } catch (_) {
      if (mounted) setState(() => _error = 'That didn\'t save. Search again to see the latest status.');
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    await _search();
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    return JoinaPage(
      maxWidth: 720,
      step: 'Admin',
      title: 'People',
      subtitle: 'Find someone by name, email or phone number to suspend or reinstate them.',
      onLogOut: () => ref.read(authRepositoryProvider).logOut(),
      children: [
        const AdminTabs(AdminTab.people),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('people-search'),
                controller: _query,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(labelText: 'Name, email or phone'),
                onSubmitted: (_) => _search(),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              height: 56,
              child: FilledButton(
                key: const Key('people-search-go'),
                style: FilledButton.styleFrom(minimumSize: _compact),
                onPressed: _searching ? null : _search,
                child: const Text('Search'),
              ),
            ),
          ],
        ),
        if (_error != null) ...[const SizedBox(height: 14), Notice(_error!, kind: NoticeKind.error)],
        const SizedBox(height: 20),
        if (results != null && results.isEmpty) const Notice('Nobody matches that search.'),
        if (results != null)
          for (final u in results) ...[
            _PersonRow(u, onSuspend: () => _suspend(u), onReinstate: () => _reinstate(u)),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow(this.u, {required this.onSuspend, required this.onReinstate});

  final UserSummary u;
  final VoidCallback onSuspend;
  final VoidCallback onReinstate;

  @override
  Widget build(BuildContext context) {
    final suspended = u.status == AccountStatus.suspended;
    final details = [u.email, u.phone].whereType<String>().join(' · ');
    return JoinaCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  u.fullName.isEmpty ? 'No name' : u.fullName,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: JoinaColors.ink),
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(details, style: const TextStyle(color: JoinaColors.muted)),
                ],
                const SizedBox(height: 8),
                Pill(
                  u.isAdmin ? 'Admin' : statusLabel(u.status),
                  background: suspended ? JoinaColors.dangerSoft : JoinaColors.mint,
                  color: suspended ? JoinaColors.danger : JoinaColors.mintText,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (u.isAdmin)
            const SizedBox.shrink()
          else if (suspended)
            OutlinedButton(
              key: Key('reinstate-${u.id}'),
              style: OutlinedButton.styleFrom(minimumSize: _compact),
              onPressed: onReinstate,
              child: const Text('Reinstate'),
            )
          else
            OutlinedButton(
              key: Key('suspend-${u.id}'),
              style: OutlinedButton.styleFrom(foregroundColor: JoinaColors.danger, minimumSize: _compact),
              onPressed: onSuspend,
              child: const Text('Suspend'),
            ),
        ],
      ),
    );
  }
}

class _SuspendDialog extends StatefulWidget {
  const _SuspendDialog(this.u);

  final UserSummary u;

  @override
  State<_SuspendDialog> createState() => _SuspendDialogState();
}

class _SuspendDialogState extends State<_SuspendDialog> {
  final _reason = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      title: Text('Suspend ${widget.u.fullName}?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'They are signed out, can\'t sign in, and their trips and requests disappear from Joina. '
            'You can reinstate them later.',
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('suspend-reason'),
            controller: _reason,
            maxLines: 2,
            maxLength: 300,
            decoration: InputDecoration(labelText: 'Reason (kept in the audit log)', errorText: _error),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('confirm-suspend'),
          style: FilledButton.styleFrom(
            backgroundColor: JoinaColors.danger,
            foregroundColor: Colors.white,
            minimumSize: _compact,
          ),
          onPressed: () {
            final r = _reason.text.trim();
            if (r.isEmpty) {
              setState(() => _error = 'Write a short reason.');
              return;
            }
            Navigator.pop(context, r);
          },
          child: const Text('Suspend'),
        ),
      ],
    );
  }
}

final auditLogProvider = FutureProvider.autoDispose<List<AuditEntry>>(
  (ref) => ref.watch(adminRepositoryProvider).auditLog(),
);

/// Who approved, rejected, suspended or reinstated whom, and when (T038).
class AuditLogScreen extends ConsumerWidget {
  const AuditLogScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final log = ref.watch(auditLogProvider);
    return JoinaPage(
      maxWidth: 720,
      step: 'Admin',
      title: 'Audit log',
      subtitle: 'Every admin action, newest first: photo decisions, suspensions and reinstatements.',
      onLogOut: () => ref.read(authRepositoryProvider).logOut(),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          icon: const Icon(Icons.refresh),
          onPressed: () => ref.invalidate(auditLogProvider),
        ),
      ],
      children: [
        const AdminTabs(AdminTab.log),
        switch (log) {
          AsyncData(:final value) when value.isEmpty => const Notice('No admin actions yet.'),
          AsyncData(:final value) => JoinaCard(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < value.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: JoinaColors.softLine),
                  _LogRow(value[i]),
                ],
              ],
            ),
          ),
          AsyncError() => const Notice(
            'Couldn\'t load the audit log. Press refresh to try again.',
            kind: NoticeKind.error,
          ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ],
    );
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow(this.e);

  final AuditEntry e;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_when(e.at), style: const TextStyle(color: JoinaColors.muted, fontSize: 13)),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(
              style: const TextStyle(color: JoinaColors.ink, height: 1.4),
              children: [
                TextSpan(
                  text: e.adminName,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                TextSpan(text: ' ${e.verb} '),
                TextSpan(
                  text: e.targetName,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          if (e.reason != null && e.reason!.trim().isNotEmpty) ...[
            const SizedBox(height: 2),
            Text('Reason: ${e.reason}', style: const TextStyle(color: JoinaColors.muted)),
          ],
        ],
      ),
    );
  }
}
