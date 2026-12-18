import 'package:flutter/material.dart';

import 'tokens.dart';

ThemeData buildMelobiTheme() {
  const t = MelobiTokens();
  final scheme =
      ColorScheme.fromSeed(
        seedColor: t.turmeric,
        brightness: Brightness.light,
      ).copyWith(
        primary: t.ink,
        onPrimary: t.white,
        secondary: t.turmeric,
        onSecondary: t.ink,
        surface: const Color(0xFFFFFBF0),
        onSurface: t.ink,
      );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    extensions: const [t],
    textTheme: Typography.blackMountainView
        .apply(bodyColor: t.ink, displayColor: t.ink)
        .copyWith(
          bodyLarge: TextStyle(fontSize: t.textBody),
          titleLarge: TextStyle(
            fontSize: t.textTitle,
            fontWeight: FontWeight.w700,
          ),
          displaySmall: TextStyle(
            fontSize: t.textDisplay,
            fontWeight: FontWeight.w800,
          ),
        ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: Size(t.childTouch, t.childTouch),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(t.radiusMd),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: Size(t.minTouch, t.minTouch),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(t.radiusMd),
        ),
      ),
    ),
    materialTapTargetSize: MaterialTapTargetSize.padded,
  );
}
