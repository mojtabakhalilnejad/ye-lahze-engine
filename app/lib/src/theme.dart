import 'package:material_ui/material_ui.dart';

/// Palette from docs/DESIGN.md.
const paper = Color(0xFFF3E7CC);
const card = Color(0xFFFFF9EA);
const ink = Color(0xFF2E2A26);
const orange = Color(0xFFE98A2B);
const turquoise = Color(0xFF1E9AA0);
const jade = Color(0xFF2F7D5B);
const brick = Color(0xFFA8432F);

const inkBorder = BorderSide(color: ink, width: 2.5);

ThemeData buildTheme() {
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
  );
  return ThemeData(
    fontFamily: 'Vazirmatn',
    scaffoldBackgroundColor: paper,
    colorScheme: ColorScheme.fromSeed(seedColor: jade)
        .copyWith(surface: card, onSurface: ink),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: card,
        foregroundColor: ink,
        side: inkBorder,
        shape: buttonShape,
        minimumSize: const Size(48, 48),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: orange,
        foregroundColor: ink,
        side: inkBorder,
        shape: buttonShape,
        minimumSize: const Size(48, 48),
      ),
    ),
  );
}
