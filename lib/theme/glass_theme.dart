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
        backgroundColor: isDark ? p.backgroundBottom.withOpacity(0.96) : Colors.white.withOpacity(0.96),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(p.radius)),
        titleTextStyle: TextStyle(color: isDark ? Colors.white : const Color(0xFF1A1A1A), fontSize: 18, fontWeight: FontWeight.w700),
        contentTextStyle: TextStyle(color: isDark ? Colors.white70 : const Color(0xFF333333), fontSize: 14, height: 1.4),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark ? p.backgroundBottom : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(p.radius))),
      ),
      listTileTheme: ListTileThemeData(
        textColor: isDark ? Colors.white : const Color(0xFF1A1A1A),
        iconColor: p.primary,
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
