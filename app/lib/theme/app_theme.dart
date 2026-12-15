import 'package:material_ui/material_ui.dart';

/// Placeholder theme. Colours and type come from the designs (T013, T050).
class AppTheme {
  static const seed = Color(0xFF0B6E4F);

  static ThemeData light() => ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        useMaterial3: true,
      );
}
