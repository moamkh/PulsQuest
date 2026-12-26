import 'package:flutter/material.dart';

abstract final class QuestColors {
  static const ink = Color(0xFF101223);
  static const panel = Color(0xFF191C32);
  static const raised = Color(0xFF222640);
  static const mint = Color(0xFF68F4CE);
  static const lavender = Color(0xFFBAA2FF);
  static const apricot = Color(0xFFFFB270);
  static const white = Color(0xFFF7F6FF);
  static const muted = Color(0xFFA9ADC6);
  static const outline = Color(0xFF3A3F5C);
  static const danger = Color(0xFFFF7D91);
}

ThemeData buildQuestTheme() {
  const scheme = ColorScheme.dark(
    surface: QuestColors.ink,
    onSurface: QuestColors.white,
    primary: QuestColors.mint,
    onPrimary: QuestColors.ink,
    secondary: QuestColors.lavender,
    onSecondary: QuestColors.ink,
    tertiary: QuestColors.apricot,
    onTertiary: QuestColors.ink,
    error: QuestColors.danger,
    surfaceContainer: QuestColors.panel,
    surfaceContainerHigh: QuestColors.raised,
    outline: Color(0xFF3A3F5C),
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: QuestColors.ink,
    fontFamily: 'Roboto',
    appBarTheme: const AppBarTheme(
      backgroundColor: QuestColors.ink,
      foregroundColor: QuestColors.white,
      centerTitle: false,
      elevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 22,
        fontWeight: FontWeight.w800,
      ),
    ),
    cardTheme: CardThemeData(
      color: QuestColors.panel,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: QuestColors.raised,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      labelStyle: const TextStyle(color: QuestColors.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: QuestColors.raised,
      contentTextStyle: TextStyle(color: QuestColors.white),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

Color sectionColor(QuestSectionLike section) => switch (section) {
  QuestSectionLike.general => QuestColors.mint,
  QuestSectionLike.body => QuestColors.lavender,
  QuestSectionLike.food => QuestColors.apricot,
};

enum QuestSectionLike { general, body, food }
