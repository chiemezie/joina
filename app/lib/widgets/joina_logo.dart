import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// The Joina mark: two paths (teal and grey) meeting and going on as one (navy).
class JoinaMark extends StatelessWidget {
  const JoinaMark({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: size, height: size, child: CustomPaint(painter: _MarkPainter()));
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height, stroke = w * 0.14;
    Paint p(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    final left = Path()
      ..moveTo(w * 0.1, h * 0.1)
      ..quadraticBezierTo(w * 0.1, h * 0.55, w * 0.5, h * 0.55);
    final right = Path()
      ..moveTo(w * 0.9, h * 0.1)
      ..quadraticBezierTo(w * 0.9, h * 0.55, w * 0.5, h * 0.55);
    canvas.drawPath(right, p(const Color(0xFF8A94A6)));
    canvas.drawPath(left, p(JoinaColors.teal));
    canvas.drawLine(Offset(w * 0.5, h * 0.55), Offset(w * 0.5, h * 0.92), p(JoinaColors.navy));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class JoinaLogo extends StatelessWidget {
  const JoinaLogo({super.key, this.size = 28, this.onDark = false});

  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        JoinaMark(size: size),
        SizedBox(width: size * 0.3),
        Text(
          'joina',
          style: TextStyle(
            fontSize: size * 0.95,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
            color: onDark ? Colors.white : JoinaColors.navy,
          ),
        ),
      ],
    );
  }
}
