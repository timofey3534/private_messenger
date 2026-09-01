import 'package:flutter/material.dart';
import 'preset.dart';

class GlassTheme {
  static ThemeData fromPreset(GlassPreset p) {
    final isDark = p.brightness == Brightness.dark;
    final base = isDark ? ThemeData.dark(useMaterial3: true) : ThemeData.light(useMaterial3: true);
    final colorScheme = ColorScheme.fromSeed(
      seedColor: p.primary,
      brightness: p.brightness,
      primary: p.primary,
      secondary: p.secondary,
      surface: p.surface,
    );
    return base.copyWith(
      scaffoldBackgroundColor: p.backgroundBottom,
      colorScheme: colorScheme,
      textTheme: _textTheme(base.textTheme, p),
      appBarTheme: AppBarTheme(
        backgroundColor: p.surface.withOpacity(p.opacity),
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(color: p.textPrimary, fontSize: 18 * p.density, fontWeight: FontWeight.w700),
        iconTheme: IconThemeData(color: p.textPrimary),
      ),
      cardTheme: CardThemeData(
        color: p.surface.withOpacity(p.opacity),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(p.radius)),
        elevation: p.shadows ? 8 : 0,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface.withOpacity(0.9),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(p.radius)),
      ),
    );
  }

  static TextTheme _textTheme(TextTheme base, GlassPreset p) {
    final family = p.fontFamily == 'system' ? null : p.fontFamily;
    TextStyle s(TextStyle? t) => (t ?? const TextStyle()).copyWith(fontFamily: family);
    return base.copyWith(
      displayLarge: s(base.displayLarge),
      titleLarge: s(base.titleLarge),
      bodyLarge: s(base.bodyLarge),
      bodyMedium: s(base.bodyMedium),
      labelLarge: s(base.labelLarge),
    );
  }
}
