import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

enum AdminTab {
  review('Photo review', '/admin'),
  people('People', '/admin/people'),
  log('Audit log', '/admin/log');

  const AdminTab(this.label, this.path);
  final String label;
  final String path;
}

/// The three admin pages, as a row of pills under the title.
class AdminTabs extends StatelessWidget {
  const AdminTabs(this.current, {super.key});

  final AdminTab current;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final t in AdminTab.values)
            ChoiceChip(
              key: Key('tab-${t.name}'),
              label: Text(t.label),
              selected: t == current,
              showCheckmark: false,
              selectedColor: JoinaColors.navy,
              backgroundColor: Colors.white,
              side: const BorderSide(color: JoinaColors.softLine),
              labelStyle: TextStyle(color: t == current ? Colors.white : JoinaColors.ink, fontWeight: FontWeight.w600),
              onSelected: (_) => context.go(t.path),
            ),
        ],
      ),
    );
  }
}
