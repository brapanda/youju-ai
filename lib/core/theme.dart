import 'package:flutter/material.dart';

const mint = Color(0xFF10A37F);
const forest = mint;
ThemeData youjuTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: mint, brightness: brightness)
      .copyWith(
        primary: dark ? const Color(0xFF42C9A2) : mint,
        surface: dark ? const Color(0xFF000000) : Colors.white,
        onSurface: dark ? const Color(0xFFECECEC) : const Color(0xFF171717),
        onSurfaceVariant: dark
            ? const Color(0xFFA6A6A6)
            : const Color(0xFF707070),
        outlineVariant: dark
            ? const Color(0xFF303030)
            : const Color(0xFFE8E8E8),
      );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    fontFamily: 'NotoSansSC',
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      scrolledUnderElevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF171717) : const Color(0xFFF5F5F5),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide.none,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: mint.withValues(alpha: .14),
      height: 72,
    ),
    dividerColor: scheme.outlineVariant,
  );
}

extension YoujuColors on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}
