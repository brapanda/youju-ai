import 'package:flutter/material.dart';

const mint = Color(0xFF10A37F);
const forest = mint;
const appFont = 'Huninn';
const appFontFallback = ['NotoSansSC'];
ThemeData youjuTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: mint, brightness: brightness)
      .copyWith(
        primary: dark ? const Color(0xFF87D7BE) : const Color(0xFF147A60),
        surface: dark ? const Color(0xFF14161B) : const Color(0xFFFAFAFA),
        onSurface: dark ? const Color(0xFFF0F0F2) : const Color(0xFF202329),
        onSurfaceVariant: dark
            ? const Color(0xFF9EA4AE)
            : const Color(0xFF737984),
        outlineVariant: dark
            ? const Color(0xFF34373D)
            : const Color(0xFFE0E3E5),
      );
  final base = ThemeData(
    brightness: brightness,
    useMaterial3: true,
    fontFamily: appFont,
    fontFamilyFallback: appFontFallback,
  );
  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
    textTheme: base.textTheme
        .apply(
          fontFamily: appFont,
          fontFamilyFallback: appFontFallback,
          bodyColor: scheme.onSurface,
          displayColor: scheme.onSurface,
        )
        .copyWith(
          bodyMedium: TextStyle(
            fontFamily: appFont,
            fontFamilyFallback: appFontFallback,
            fontSize: 14,
            height: 1.45,
            color: scheme.onSurface,
          ),
          bodySmall: TextStyle(
            fontFamily: appFont,
            fontFamilyFallback: appFontFallback,
            fontSize: 12,
            height: 1.4,
            color: scheme.onSurfaceVariant,
          ),
          titleLarge: TextStyle(
            fontFamily: appFont,
            fontFamilyFallback: appFontFallback,
            fontSize: 22,
            fontWeight: FontWeight.w600,
            height: 1.3,
            color: scheme.onSurface,
          ),
        ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: appFont,
        fontFamilyFallback: appFontFallback,
        fontSize: 21,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark
          ? Colors.white.withValues(alpha: .04)
          : Colors.white.withValues(alpha: .7),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      hintStyle: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14),
    ),
    cardTheme: CardThemeData(
      color: dark ? const Color(0xFF23252B) : Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .6)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: scheme.onSurface),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant.withValues(alpha: .6),
      thickness: .6,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF34373D) : const Color(0xFF30343B),
    ),
    dividerColor: scheme.outlineVariant,
  );
}

extension YoujuColors on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}
