import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'joina_logo.dart';

/// Small mint label, as in the designs ("New potential match").
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.background = JoinaColors.mint, this.color = JoinaColors.mintText});

  final String text;
  final Color background;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13)),
      ),
    );
  }
}

/// White rounded card with a soft border.
class JoinaCard extends StatelessWidget {
  const JoinaCard({super.key, required this.child, this.highlight = false, this.padding = const EdgeInsets.all(20)});

  final Widget child;
  final bool highlight;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: highlight ? JoinaColors.teal : JoinaColors.softLine, width: highlight ? 2 : 1.2),
      ),
      child: child,
    );
  }
}

/// A message box: info (mint), warning (amber) or error (red).
class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.kind = NoticeKind.info, this.title});

  final String text;
  final String? title;
  final NoticeKind kind;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = switch (kind) {
      NoticeKind.info => (JoinaColors.mint, JoinaColors.mintText, Icons.info_outline),
      NoticeKind.warning => (JoinaColors.warnSoft, const Color(0xFF8A5A00), Icons.schedule),
      NoticeKind.error => (JoinaColors.dangerSoft, JoinaColors.danger, Icons.error_outline),
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(title!, style: TextStyle(color: fg, fontWeight: FontWeight.w700)),
                  ),
                Text(text, style: TextStyle(color: fg, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum NoticeKind { info, warning, error }

/// Page frame for sign-in and onboarding: logo bar, title, body, and buttons kept at the bottom.
class JoinaPage extends StatelessWidget {
  const JoinaPage({
    super.key,
    required this.title,
    this.subtitle,
    this.step,
    required this.children,
    this.bottom = const [],
    this.onLogOut,
    this.maxWidth = 460,
    this.actions = const [],
  });

  /// Wider for the admin pages, which are used on a computer.
  final double maxWidth;

  /// Extra buttons in the top bar, before Log out.
  final List<Widget> actions;

  final String title;
  final String? subtitle;

  /// Shown as a pill above the title, for example "Step 2 of 4".
  final String? step;
  final List<Widget> children;
  final List<Widget> bottom;
  final VoidCallback? onLogOut;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 12, 0),
                  child: Row(
                    children: [
                      const JoinaLogo(),
                      const Spacer(),
                      ...actions,
                      if (onLogOut != null)
                        TextButton(key: const Key('log-out'), onPressed: onLogOut, child: const Text('Log out')),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (step != null) ...[Pill(step!), const SizedBox(height: 14)],
                        Text(title, style: text.headlineMedium),
                        if (subtitle != null) ...[
                          const SizedBox(height: 10),
                          Text(subtitle!, style: text.bodyMedium?.copyWith(fontSize: 16)),
                        ],
                        const SizedBox(height: 28),
                        ...children,
                      ],
                    ),
                  ),
                ),
                if (bottom.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _spaced(bottom)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static List<Widget> _spaced(List<Widget> items) {
    final out = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      if (i > 0) out.add(const SizedBox(height: 12));
      out.add(items[i]);
    }
    return out;
  }
}
