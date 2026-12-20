import 'package:material_ui/material_ui.dart';

/// Joina's look, taken from the product owner's design ideas: teal actions,
/// navy text, light grey page, white rounded cards, mint chips.
class JoinaColors {
  static const teal = Color(0xFF2DD4C0);
  static const tealDark = Color(0xFF14A898);
  static const navy = Color(0xFF0B1F3A);
  static const ink = Color(0xFF101828);
  static const muted = Color(0xFF667085);
  static const page = Color(0xFFF7F8FA);
  static const card = Colors.white;
  static const mint = Color(0xFFDDF8F3);
  static const mintText = Color(0xFF0F6B5F);
  static const line = Color(0xFFD8DEE8);
  static const softLine = Color(0xFFE7EBF1);
  static const danger = Color(0xFFC0362C);
  static const dangerSoft = Color(0xFFFDECEA);
  static const warnSoft = Color(0xFFFFF4E0);
}

class AppTheme {
  static ThemeData light() {
    const radius = BorderRadius.all(Radius.circular(14));
    final scheme = ColorScheme.fromSeed(
      seedColor: JoinaColors.teal,
      primary: JoinaColors.teal,
      onPrimary: JoinaColors.navy,
      secondary: JoinaColors.navy,
      onSecondary: Colors.white,
      surface: JoinaColors.card,
      onSurface: JoinaColors.ink,
      error: JoinaColors.danger,
    );
    final base = ThemeData(colorScheme: scheme, useMaterial3: true, fontFamily: 'Inter');
    final text = base.textTheme.apply(bodyColor: JoinaColors.ink, displayColor: JoinaColors.navy);
    return base.copyWith(
      scaffoldBackgroundColor: JoinaColors.page,
      textTheme: text.copyWith(
        displaySmall: text.displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -1, color: JoinaColors.navy),
        headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.8, color: JoinaColors.navy),
        headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5, color: JoinaColors.navy),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: JoinaColors.navy),
        bodyMedium: text.bodyMedium?.copyWith(color: JoinaColors.muted, height: 1.45, fontSize: 15),
        bodyLarge: text.bodyLarge?.copyWith(color: JoinaColors.ink, height: 1.45),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: JoinaColors.teal,
          foregroundColor: JoinaColors.navy,
          disabledBackgroundColor: JoinaColors.teal.withValues(alpha: 0.45),
          disabledForegroundColor: JoinaColors.navy.withValues(alpha: 0.6),
          minimumSize: const Size.fromHeight(56),
          shape: const RoundedRectangleBorder(borderRadius: radius),
          textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 17, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: JoinaColors.navy,
          backgroundColor: Colors.white,
          minimumSize: const Size.fromHeight(56),
          side: const BorderSide(color: JoinaColors.line, width: 1.5),
          shape: const RoundedRectangleBorder(borderRadius: radius),
          textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 17, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: JoinaColors.navy,
          textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        labelStyle: TextStyle(color: JoinaColors.muted),
        floatingLabelStyle: TextStyle(color: JoinaColors.muted, fontWeight: FontWeight.w600),
        helperStyle: TextStyle(color: JoinaColors.muted),
        border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: JoinaColors.line, width: 1.5)),
        enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: JoinaColors.line, width: 1.5)),
        focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: JoinaColors.teal, width: 2)),
        errorBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: JoinaColors.danger, width: 1.5)),
        focusedErrorBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: JoinaColors.danger, width: 2)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: const Color(0xFFE9EDF3),
          foregroundColor: JoinaColors.navy,
          selectedBackgroundColor: JoinaColors.navy,
          selectedForegroundColor: Colors.white,
          side: BorderSide.none,
          minimumSize: const Size.fromHeight(52),
          textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w700),
          shape: const RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: JoinaColors.teal),
    );
  }
}
