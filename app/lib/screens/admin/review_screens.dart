import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../admin/admin_repository.dart';
import '../../auth/auth_providers.dart';
import '../../profile/profile.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../onboarding/onboarding_steps.dart';
import 'admin_tabs.dart';

/// Profiles waiting for photo review, oldest first (T027).
final reviewQueueProvider = FutureProvider.autoDispose<List<PendingProfile>>(
  (ref) => ref.watch(adminRepositoryProvider).reviewQueue(),
);

final selfieProvider = FutureProvider.autoDispose.family<Uint8List?, String>(
  (ref, path) => ref.watch(adminRepositoryProvider).photo(path),
);

String _ago(DateTime t, DateTime now) {
  final d = now.difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} ${d.inDays == 1 ? 'day' : 'days'} ago';
}

String _time(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String submittedText(DateTime? t, {DateTime? now}) {
  if (t == null) return 'Submitted';
  final n = now ?? DateTime.now();
  return 'Submitted ${t.day} ${monthNames[t.month - 1].substring(0, 3)}, ${_time(t)} (${_ago(t, n)})';
}

String _ageText(PendingProfile p) {
  final parts = <String>[
    if (p.dateOfBirth != null) 'Age ${ageOn(p.dateOfBirth!, DateTime.now())}',
    if (p.gender != null) p.gender!.label,
  ];
  return parts.join(' · ');
}

class ReviewQueueScreen extends ConsumerWidget {
  const ReviewQueueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(reviewQueueProvider);
    final count = queue.value?.length;
    return JoinaPage(
      maxWidth: 720,
      step: 'Admin',
      title: 'Photo review',
      subtitle: count == null
          ? 'Profiles waiting for a photo check, oldest first.'
          : count == 0
          ? 'Nothing waiting right now.'
          : '$count waiting, oldest first. Open one to approve or reject the photo.',
      onLogOut: () => ref.read(authRepositoryProvider).logOut(),
      actions: [
        IconButton(
          key: const Key('refresh-queue'),
          tooltip: 'Refresh',
          icon: const Icon(Icons.refresh),
          onPressed: () => ref.invalidate(reviewQueueProvider),
        ),
      ],
      children: [
        const AdminTabs(AdminTab.review),
        switch (queue) {
          AsyncData(:final value) when value.isEmpty => const Notice(
            'New profiles show up here as soon as someone submits their photo. Press refresh to check again.',
            title: 'All caught up',
          ),
          AsyncData(:final value) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final p in value) ...[
                _QueueRow(p, onTap: () => context.go('/admin/review/${p.id}')),
                const SizedBox(height: 12),
              ],
            ],
          ),
          AsyncError() => const Notice(
            'Couldn\'t load the review queue. Press refresh to try again.',
            kind: NoticeKind.error,
          ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ],
    );
  }
}

class _QueueRow extends StatelessWidget {
  const _QueueRow(this.p, {required this.onTap});

  final PendingProfile p;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: JoinaCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              SizedBox(width: 64, height: 64, child: Selfie(p.photoPath, radius: 14)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.fullName.isEmpty ? 'No name' : p.fullName,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: JoinaColors.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(_ageText(p), style: const TextStyle(color: JoinaColors.muted)),
                    const SizedBox(height: 2),
                    Text(submittedText(p.submittedAt), style: const TextStyle(color: JoinaColors.muted, fontSize: 13)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: JoinaColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// The private selfie, loaded with the admin's own sign-in (T043: never a public link).
class Selfie extends ConsumerWidget {
  const Selfie(this.path, {super.key, this.radius = 20});

  final String? path;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget placeholder(String? text) => Container(
      color: JoinaColors.softLine,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(8),
      child: text == null
          ? const Icon(Icons.person, color: JoinaColors.muted)
          : Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: JoinaColors.muted, fontSize: 13),
            ),
    );
    final p = path;
    final Widget child;
    if (p == null) {
      child = placeholder(null);
    } else {
      child = switch (ref.watch(selfieProvider(p))) {
        AsyncData(:final value) when value != null => Image.memory(
          value,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stack) => placeholder('This photo type can\'t be shown in the browser'),
        ),
        AsyncData() || AsyncError() => placeholder(null),
        _ => placeholder(null),
      };
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(color: JoinaColors.softLine, child: child),
    );
  }
}

/// One profile: the photo beside the details, then approve or reject (T028).
class ReviewDetailScreen extends ConsumerStatefulWidget {
  const ReviewDetailScreen({super.key, required this.userId});

  final String userId;

  @override
  ConsumerState<ReviewDetailScreen> createState() => _ReviewDetailScreenState();
}

class _ReviewDetailScreenState extends ConsumerState<ReviewDetailScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _reject() async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (context) => const _RejectSheet(),
    );
    if (reason != null) await _save(approve: false, reason: reason);
  }

  Future<void> _save({required bool approve, String? reason}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final admin = ref.read(adminRepositoryProvider);
      approve ? await admin.approvePhoto(widget.userId) : await admin.rejectPhoto(widget.userId, reason!);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'That didn\'t save. Someone may have reviewed this profile already. Go back and refresh.';
        });
      }
      return;
    }
    if (!mounted) return;
    ref.invalidate(reviewQueueProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          approve
              ? 'Photo approved. They can now add their NIN.'
              : 'Photo rejected. They\'ll see the reason and can upload a new one.',
        ),
      ),
    );
    context.go('/admin');
  }

  @override
  Widget build(BuildContext context) {
    final queue = ref.watch(reviewQueueProvider);
    final p = queue.value?.where((x) => x.id == widget.userId).firstOrNull;
    return JoinaPage(
      maxWidth: 720,
      step: 'Admin · Photo review',
      title: p?.fullName.isNotEmpty == true ? p!.fullName : 'Profile',
      subtitle: p == null ? null : submittedText(p.submittedAt),
      actions: [
        TextButton.icon(
          key: const Key('back-to-queue'),
          onPressed: () => context.go('/admin'),
          icon: const Icon(Icons.arrow_back, size: 18),
          label: const Text('Queue'),
        ),
      ],
      bottom: p == null
          ? []
          : [
              FilledButton(
                key: const Key('approve'),
                onPressed: _busy ? null : () => _save(approve: true),
                child: Text(_busy ? 'Saving…' : 'Approve photo'),
              ),
              OutlinedButton(
                key: const Key('reject'),
                onPressed: _busy ? null : _reject,
                child: const Text('Reject photo'),
              ),
            ],
      children: [
        if (queue.isLoading && p == null) const Center(child: CircularProgressIndicator()),
        if (!queue.isLoading && p == null)
          const Notice('This profile is no longer waiting for review. Someone may have reviewed it already.'),
        if (p != null) ...[
          LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth > 560;
              final photo = AspectRatio(aspectRatio: 3 / 4, child: Selfie(p.photoPath));
              final details = _Details(p);
              return wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 280, child: photo),
                        const SizedBox(width: 24),
                        Expanded(child: details),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(child: SizedBox(width: 280, child: photo)),
                        const SizedBox(height: 20),
                        details,
                      ],
                    );
            },
          ),
          const SizedBox(height: 20),
          const Notice(
            'Approve if one person\'s face is clearly visible and fits the age and gender given. '
            'The NIN check later confirms the name and date of birth.',
            title: 'What to check',
          ),
          if (_error != null) ...[const SizedBox(height: 14), Notice(_error!, kind: NoticeKind.error)],
        ],
      ],
    );
  }
}

/// Ready-made reasons, or a message of the admin's own. Returns the chosen text.
class _RejectSheet extends StatefulWidget {
  const _RejectSheet();

  @override
  State<_RejectSheet> createState() => _RejectSheetState();
}

class _RejectSheetState extends State<_RejectSheet> {
  int? _reason;
  final _other = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  void _confirm() {
    final other = _reason == rejectionReasons.length;
    final text = _reason == null ? '' : (other ? _other.text.trim() : rejectionReasons[_reason!]);
    if (text.isEmpty) {
      setState(() => _error = 'Choose a reason, or write one under "Something else".');
      return;
    }
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Why is the photo rejected?',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                const Text(
                  'They see this message and can upload a new photo.',
                  style: TextStyle(color: JoinaColors.muted),
                ),
                const SizedBox(height: 8),
                RadioGroup<int>(
                  groupValue: _reason,
                  onChanged: (v) => setState(() {
                    _reason = v;
                    _error = null;
                  }),
                  child: Column(
                    children: [
                      for (var i = 0; i <= rejectionReasons.length; i++)
                        RadioListTile<int>(
                          key: Key('reason-$i'),
                          value: i,
                          contentPadding: EdgeInsets.zero,
                          title: Text(i == rejectionReasons.length ? 'Something else' : rejectionReasons[i]),
                        ),
                    ],
                  ),
                ),
                if (_reason == rejectionReasons.length)
                  TextField(
                    key: const Key('other-reason'),
                    controller: _other,
                    maxLines: 2,
                    maxLength: 200,
                    decoration: const InputDecoration(labelText: 'Message to the user'),
                  ),
                if (_error != null) ...[const SizedBox(height: 8), Notice(_error!, kind: NoticeKind.error)],
                const SizedBox(height: 16),
                FilledButton(
                  key: const Key('confirm-reject'),
                  style: FilledButton.styleFrom(backgroundColor: JoinaColors.danger, foregroundColor: Colors.white),
                  onPressed: _confirm,
                  child: const Text('Reject photo'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details(this.p);

  final PendingProfile p;

  @override
  Widget build(BuildContext context) {
    final dob = p.dateOfBirth;
    final rows = <(String, String)>[
      ('Name', p.fullName.isEmpty ? '-' : p.fullName),
      ('Date of birth', dob == null ? '-' : '${formatDate(dob)} (age ${ageOn(dob, DateTime.now())})'),
      ('Gender', p.gender?.label ?? '-'),
      ('Phone', p.phone ?? '-'),
      ('Email', p.email ?? '-'),
    ];
    return JoinaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(color: JoinaColors.muted, fontSize: 13)),
                  const SizedBox(height: 2),
                  SelectableText(
                    value,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: JoinaColors.ink),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
