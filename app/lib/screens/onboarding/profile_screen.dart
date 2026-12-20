import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/auth_providers.dart';
import '../../profile/profile.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui.dart';
import '../auth/auth_widgets.dart';
import 'onboarding_steps.dart';

typedef BirthDatePicker = Future<DateTime?> Function(BuildContext context, DateTime? current);

/// Opens a calendar for the date of birth. Tests replace it.
final birthDatePickerProvider = Provider<BirthDatePicker>((ref) {
  return (context, current) {
    final now = DateTime.now();
    return showDatePicker(
      context: context,
      initialDate: current ?? DateTime(now.year - 25, now.month, now.day),
      firstDate: DateTime(1920),
      lastDate: now,
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      helpText: 'Your date of birth',
    );
  };
});

/// T019 and T020: date of birth, gender and a clear photo, then sent for review.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  DateTime? _dob;
  Gender? _gender;
  PickedPhoto? _photo;
  bool _busy = false;
  String? _error;
  bool _tried = false;

  @override
  void initState() {
    super.initState();
    final p = ref.read(sessionProvider).profile;
    _dob = p?.dateOfBirth;
    _gender = p?.gender;
  }

  Future<void> _pickDate() async {
    final picked = await ref.read(birthDatePickerProvider)(context, _dob);
    if (picked != null && mounted) setState(() => _dob = picked);
  }

  Future<void> _pickPhoto({required bool camera}) async {
    final photo = await ref.read(photoPickerProvider)(camera: camera);
    if (photo == null) return;
    final problem = PhotoRules.check(photo.name, photo.bytes.length);
    setState(() {
      _error = problem;
      _photo = problem == null ? photo : null;
    });
  }

  Future<void> _submit() async {
    setState(() => _tried = true);
    if (_dob == null || _gender == null || _photo == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(profileRepositoryProvider);
    try {
      final result = await repo.setBirthAndGender(_dob!, _gender!);
      if (result == 'under_18') {
        if (mounted) context.go('/under-18');
        return;
      }
      final ext = _photo!.name.split('.').last.toLowerCase();
      final path = await repo.uploadPhoto(_photo!.bytes, ext);
      await repo.submitForReview(path);
      await ref.read(sessionProvider).refresh();
    } catch (_) {
      if (mounted) setState(() => _error = 'We couldn\'t send your profile. Please check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.read(sessionProvider).profile;
    final rejected = profile?.status == AccountStatus.photoRejected;
    final text = Theme.of(context).textTheme;
    return JoinaPage(
      step: 'Step 3 of 4',
      title: rejected ? 'Please add a new photo' : 'Tell us about you',
      subtitle: 'This is what lets people choose who they share a ride with. Your date of birth and gender '
          'are checked against your NIN later, so use your real details.',
      onLogOut: () => ref.read(authRepositoryProvider).logOut(),
      bottom: [SubmitButton(label: 'Send for review', busy: _busy, onPressed: _submit)],
      children: [
        if (rejected) ...[
          Notice(
            profile?.photoRejectionReason ?? 'Your last photo couldn\'t be approved.',
            title: 'Your photo wasn\'t approved',
            kind: NoticeKind.error,
          ),
          const SizedBox(height: 20),
        ],
        Text('Date of birth', style: text.titleMedium),
        const SizedBox(height: 8),
        _FieldBox(
          key: const Key('dob'),
          onTap: _pickDate,
          error: _tried && _dob == null,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _dob == null ? 'Choose your date of birth' : formatDate(_dob!),
                  style: TextStyle(fontSize: 16, color: _dob == null ? JoinaColors.muted : JoinaColors.ink),
                ),
              ),
              const Icon(Icons.calendar_today_outlined, size: 20, color: JoinaColors.muted),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text('You need to be 18 or over to use Joina.', style: text.bodySmall?.copyWith(color: JoinaColors.muted)),
        const SizedBox(height: 22),
        Text('Gender', style: text.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<Gender>(
          key: const Key('gender'),
          showSelectedIcon: false,
          emptySelectionAllowed: true,
          segments: [for (final g in Gender.values) ButtonSegment(value: g, label: Text(g.label))],
          selected: {?_gender},
          onSelectionChanged: (s) => setState(() => _gender = s.isEmpty ? null : s.first),
        ),
        if (_tried && _gender == null)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Choose your gender', style: TextStyle(color: JoinaColors.danger, fontSize: 13)),
          ),
        const SizedBox(height: 6),
        Text('As shown on your NIN record.', style: text.bodySmall?.copyWith(color: JoinaColors.muted)),
        const SizedBox(height: 22),
        Text('Your photo', style: text.titleMedium),
        const SizedBox(height: 8),
        JoinaCard(
          highlight: _photo != null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_photo != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Image.memory(
                      _photo!.bytes,
                      key: const Key('photo-preview'),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        color: JoinaColors.mint,
                        alignment: Alignment.center,
                        child: const Icon(Icons.check_circle, color: JoinaColors.mintText, size: 48),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ] else ...[
                const _PhotoTips(),
                const SizedBox(height: 16),
              ],
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('take-photo'),
                      onPressed: _busy ? null : () => _pickPhoto(camera: true),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: Text(_photo == null ? 'Take photo' : 'Retake'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('choose-photo'),
                      onPressed: _busy ? null : () => _pickPhoto(camera: false),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Choose'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_tried && _photo == null)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Add a photo of your face', style: TextStyle(color: JoinaColors.danger, fontSize: 13)),
          ),
        const SizedBox(height: 16),
        FormError(_error),
        Text(
          'Only the Joina team sees your photo while they check it. It is stored privately.',
          style: text.bodySmall?.copyWith(color: JoinaColors.muted),
        ),
      ],
    );
  }
}

class _FieldBox extends StatelessWidget {
  const _FieldBox({super.key, required this.child, required this.onTap, this.error = false});

  final Widget child;
  final VoidCallback onTap;
  final bool error;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: error ? JoinaColors.danger : JoinaColors.line, width: 1.5),
        ),
        child: child,
      ),
    );
  }
}

/// Photo guidance until the product owner's wording (T016) arrives.
class _PhotoTips extends StatelessWidget {
  const _PhotoTips();

  @override
  Widget build(BuildContext context) {
    const tips = [
      'Your face only, looking at the camera',
      'Good light, no sunglasses, hat or filter',
      'A recent photo of you, not a group picture',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final t in tips)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                const Icon(Icons.check_circle_outline, size: 18, color: JoinaColors.tealDark),
                const SizedBox(width: 8),
                Expanded(child: Text(t, style: const TextStyle(color: JoinaColors.ink))),
              ],
            ),
          ),
      ],
    );
  }
}
