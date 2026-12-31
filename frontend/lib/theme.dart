import 'package:flutter/material.dart';

abstract final class Palette {
  static const green = Color(0xff35765B);
  static const yellow = Color(0xffF4C430);
  static const sage = Color(0xffDCE9DD);
  static const butter = Color(0xffF8EAB8);
  static const ivory = Color(0xffF8F9F4);
  static const ink = Color(0xff24352E);
  static const muted = Color(0xff53685C);
  static const white = Colors.white;
  static const shade = Color(0xff14160F);
}

abstract final class Space {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0, xl = 24.0, xxl = 32.0;
  static const radius = 18.0, maxWidth = 720.0, catalogWidth = 1120.0;
}

final _focusRing = WidgetStateProperty.resolveWith(
  (states) => states.contains(WidgetState.focused)
      ? const BorderSide(color: Palette.ink, width: 2)
      : null,
);

TextStyle landTitle(double size) => TextStyle(
  fontFamily: 'Alexandria',
  fontWeight: FontWeight.w700,
  fontSize: size,
  height: 1.35,
  color: Palette.white,
);

final roundButton = IconButton.styleFrom(
  backgroundColor: Palette.white,
  foregroundColor: Palette.green,
  elevation: 1,
);

ThemeData laminaTheme(bool arabic) {
  final theme = ThemeData(
    useMaterial3: true,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    fontFamily: arabic ? 'Plex' : 'Inter',
    fontFamilyFallback: [arabic ? 'Inter' : 'Plex'],
    colorScheme: ColorScheme.fromSeed(seedColor: Palette.green).copyWith(
      primary: Palette.green,
      surface: Palette.white,
      onSurface: Palette.ink,
      secondaryContainer: Palette.butter,
    ),
    scaffoldBackgroundColor: Palette.ivory,
  );
  TextStyle style(
    double size, {
    bool bold = false,
    Color color = Palette.ink,
  }) => TextStyle(
    fontSize: size,
    height: arabic && !bold ? 1.7 : 1.45,
    color: color,
    letterSpacing: 0,
    fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
  );
  return theme.copyWith(
    hoverColor: Palette.green.withValues(alpha: 0.06),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size.square(48),
        foregroundColor: Palette.green,
      ).copyWith(side: _focusRing),
    ),
    textButtonTheme: TextButtonThemeData(style: ButtonStyle(side: _focusRing)),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        side: WidgetStateProperty.resolveWith(
          (states) =>
              _focusRing.resolve(states) ??
              const BorderSide(color: Palette.green),
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
      ).copyWith(side: _focusRing),
    ),
    textTheme: theme.textTheme.merge(
      TextTheme(
        headlineSmall: style(arabic ? 23 : 22, bold: true),
        titleLarge: style(19, bold: true),
        titleMedium: style(16, bold: true),
        bodyLarge: style(16, color: Palette.muted),
        bodyMedium: style(14, color: Palette.muted),
        bodySmall: style(12, color: Palette.muted),
      ),
    ),
  );
}
