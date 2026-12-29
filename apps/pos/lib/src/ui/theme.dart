import 'package:material_ui/material_ui.dart';

/// Target sentuh minimum dari docs/03-ux.
const minTouchTarget = 48.0;

ThemeData posTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF0F766E),
    primary: const Color(0xFF0F5F59),
    surface: Colors.white,
  );
  const buttonSize = Size(minTouchTarget, 56);
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(8),
  );
  const buttonText = TextStyle(fontSize: 16, fontWeight: FontWeight.w600);
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFFF5F6F7),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: buttonSize,
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: buttonSize,
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(minTouchTarget, minTouchTarget),
        textStyle: buttonText,
      ),
    ),
  );
}
