import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/preset.dart';

class ThemeService {
  static final ThemeService _instance = ThemeService._internal();
  factory ThemeService() => _instance;
  ThemeService._internal();

  static const String _brightnessKey = 'brightness'; // 'light' | 'dark'
  static const String _accentKey = 'accent';

  final ValueNotifier<ThemeMode> themeMode = ValueNotifier<ThemeMode>(ThemeMode.light);
  final ValueNotifier<String> colorPreset = ValueNotifier<String>('blue');

  // ── Accent catalogue ──────────────────────────────────────────────────────

  static const List<String> availableAccents = [
    'blue', 'violet', 'indigo', 'cyan', 'teal', 'green',
    'lime', 'amber', 'orange', 'red', 'pink', 'rose',
  ];

  static const Map<String, String> accentNames = {
    'blue':   'Синий',
    'violet': 'Фиолетовый',
    'indigo': 'Индиго',
    'cyan':   'Голубой',
    'teal':   'Бирюзовый',
    'green':  'Зелёный',
    'lime':   'Лаймовый',
    'amber':  'Янтарный',
    'orange': 'Оранжевый',
    'red':    'Красный',
    'pink':   'Розовый',
    'rose':   'Пурпурный',
  };

  // Primary color shown in the accent picker
  static const Map<String, Color> accentSwatches = {
    'blue':   Color(0xFF2563EB),
    'violet': Color(0xFF7C3AED),
    'indigo': Color(0xFF4F46E5),
    'cyan':   Color(0xFF0891B2),
    'teal':   Color(0xFF0D9488),
    'green':  Color(0xFF16A34A),
    'lime':   Color(0xFF65A30D),
    'amber':  Color(0xFFD97706),
    'orange': Color(0xFFEA580C),
    'red':    Color(0xFFDC2626),
    'pink':   Color(0xFFDB2777),
    'rose':   Color(0xFFBE123C),
  };

  // ── Legacy compatibility (preset = accent for old callers) ────────────────
  static const List<String> availablePresets = availableAccents;
  static const Map<String, String> presetNames = accentNames;

  // ── Load / save ───────────────────────────────────────────────────────────

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final brightness = prefs.getString(_brightnessKey) ?? 'light';
      final accent = prefs.getString(_accentKey) ?? 'blue';

      final isDark = brightness == 'dark';
      themeMode.value = isDark ? ThemeMode.dark : ThemeMode.light;
      colorPreset.value = availableAccents.contains(accent) ? accent : 'blue';
      _apply(colorPreset.value, isDark);
    } catch (_) {}
  }

  Future<void> setBaseMode(bool isDark, {bool persist = true}) async {
    themeMode.value = isDark ? ThemeMode.dark : ThemeMode.light;
    _apply(colorPreset.value, isDark);
    if (persist) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_brightnessKey, isDark ? 'dark' : 'light');
      } catch (_) {}
    }
  }

  Future<void> setColorPreset(String accent, {bool persist = true}) async {
    if (!availableAccents.contains(accent)) return;
    colorPreset.value = accent;
    _apply(accent, themeMode.value == ThemeMode.dark);
    if (persist) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_accentKey, accent);
      } catch (_) {}
    }
  }

  // ── Core palette ──────────────────────────────────────────────────────────

  static Color _primary = const Color(0xFF2563EB);
  static Color _primaryDark = const Color(0xFF1D4ED8);
  static Color _primaryLight = const Color(0xFF93C5FD);
  static Color _accent = const Color(0xFF3B82F6);
  static List<Color> _primaryGradient = [const Color(0xFF2563EB), const Color(0xFF1D4ED8)];
  static List<Color> _bgLight = [const Color(0xFFFFFFFF), const Color(0xFFF8FAFC)];
  static List<Color> _bgDark = [const Color(0xFF1E293B), const Color(0xFF0F172A)];

  void _apply(String accentKey, bool isDark) {
    // Each accent: [primary, primaryDark, primaryLight, accentVariant]
    final palette = _palettes[accentKey] ?? _palettes['blue']!;
    _primary = isDark ? palette[2] : palette[0];       // lighter in dark mode
    _primaryDark = isDark ? palette[0] : palette[1];
    _primaryLight = palette[3];
    _accent = palette[2];
    _primaryGradient = isDark
        ? [palette[2], palette[0]]
        : [palette[0], palette[1]];
    _bgLight = [palette[4], palette[5]];
    _bgDark = [palette[6], palette[7]];
  }

  /// Sync legacy ThemeService palette from GlassPreset — keeps old screens
  /// (which still use ThemeService.primaryColor etc.) in sync with new Glass.
  void applyPreset(GlassPreset p) {
    _primary = p.primary;
    _primaryDark = p.primary.withOpacity(0.85);
    _primaryLight = p.secondary;
    _accent = p.secondary;
    _primaryGradient = [p.primary, p.secondary];
    _bgLight = [p.backgroundTop, p.backgroundBottom];
    _bgDark = [p.backgroundTop, p.backgroundBottom];
  }

  // accent -> [p, pDark, pLight, accentVariant, bgLight1, bgLight2, bgDark1, bgDark2]
  static const Map<String, List<Color>> _palettes = {
    'blue': [
      Color(0xFF2563EB), Color(0xFF1D4ED8), Color(0xFF60A5FA), Color(0xFF3B82F6),
      Color(0xFFF0F7FF), Color(0xFFF8FAFC),
      Color(0xFF1E3A5F), Color(0xFF0F172A),
    ],
    'violet': [
      Color(0xFF7C3AED), Color(0xFF6D28D9), Color(0xFFA78BFA), Color(0xFF8B5CF6),
      Color(0xFFF5F3FF), Color(0xFFF8F7FF),
      Color(0xFF2E1065), Color(0xFF1A0A3E),
    ],
    'indigo': [
      Color(0xFF4F46E5), Color(0xFF4338CA), Color(0xFF818CF8), Color(0xFF6366F1),
      Color(0xFFEEF2FF), Color(0xFFF8F9FF),
      Color(0xFF1E1B4B), Color(0xFF0E0B2B),
    ],
    'cyan': [
      Color(0xFF0891B2), Color(0xFF0E7490), Color(0xFF22D3EE), Color(0xFF06B6D4),
      Color(0xFFECFEFF), Color(0xFFF5FEFF),
      Color(0xFF0C3547), Color(0xFF061520),
    ],
    'teal': [
      Color(0xFF0D9488), Color(0xFF0F766E), Color(0xFF2DD4BF), Color(0xFF14B8A6),
      Color(0xFFF0FDFA), Color(0xFFF5FFFD),
      Color(0xFF042F2E), Color(0xFF021A1A),
    ],
    'green': [
      Color(0xFF16A34A), Color(0xFF15803D), Color(0xFF4ADE80), Color(0xFF22C55E),
      Color(0xFFF0FDF4), Color(0xFFF5FFFA),
      Color(0xFF052E16), Color(0xFF021A0B),
    ],
    'lime': [
      Color(0xFF65A30D), Color(0xFF4D7C0F), Color(0xFFA3E635), Color(0xFF84CC16),
      Color(0xFFF7FEE7), Color(0xFFFBFFF0),
      Color(0xFF1A2E05), Color(0xFF0F1A03),
    ],
    'amber': [
      Color(0xFFD97706), Color(0xFFB45309), Color(0xFFFBBF24), Color(0xFFF59E0B),
      Color(0xFFFFFBEB), Color(0xFFFFFDF5),
      Color(0xFF451A03), Color(0xFF271002),
    ],
    'orange': [
      Color(0xFFEA580C), Color(0xFFC2410C), Color(0xFFFB923C), Color(0xFFF97316),
      Color(0xFFFFF7ED), Color(0xFFFFFAF5),
      Color(0xFF431407), Color(0xFF280C04),
    ],
    'red': [
      Color(0xFFDC2626), Color(0xFFB91C1C), Color(0xFFF87171), Color(0xFFEF4444),
      Color(0xFFFFF1F1), Color(0xFFFFF5F5),
      Color(0xFF450A0A), Color(0xFF280606),
    ],
    'pink': [
      Color(0xFFDB2777), Color(0xFFBE185D), Color(0xFFF472B6), Color(0xFFEC4899),
      Color(0xFFFDF2F8), Color(0xFFFFF5FB),
      Color(0xFF500724), Color(0xFF2E0415),
    ],
    'rose': [
      Color(0xFFBE123C), Color(0xFF9F1239), Color(0xFFFB7185), Color(0xFFF43F5E),
      Color(0xFFFFF1F2), Color(0xFFFFF5F6),
      Color(0xFF4C0519), Color(0xFF2A030E),
    ],
  };

  // ── Getters ───────────────────────────────────────────────────────────────

  static Color get primaryColor => _primary;
  static Color get primaryDarkColor => _primaryDark;
  static Color get primaryLightColor => _primaryLight;
  static Color get accentColor => _accent;
  static List<Color> get primaryGradient => _primaryGradient;
  static List<Color> get backgroundGradientLight => _bgLight;
  static List<Color> get backgroundGradientDark => _bgDark;

  static List<Color> get secondaryGradient => [accentColor, primaryColor, primaryDarkColor];
  static List<Color> get subtleGradient => [
    primaryLightColor.withOpacity(0.3),
    primaryColor.withOpacity(0.1),
  ];

  // Legacy aliases
  static List<Color> get backgroundDarkGradient => _bgDark;
  static List<Color> get backgroundLightGradient => _bgLight;
  static Color get appBackgroundLight => _bgLight.last;
  static Color get appBackgroundDark => _bgDark.last;

  // ── Static palette ─────────────────────────────────────────────────────────

  static const Color backgroundDarkTop = Color(0xFF0F0F23);
  static const Color backgroundDarkMid = Color(0xFF16213E);
  static const Color backgroundDarkBottom = Color(0xFF1A1A2E);

  static const Color white = Colors.white;
  static const Color white70 = Colors.white70;
  static const Color white60 = Colors.white60;
  static const Color white24 = Colors.white24;
  static const Color black = Colors.black;
  static const Color black54 = Colors.black54;
  static const Color transparent = Colors.transparent;
  static const Color onPrimaryText = Colors.white;

  static const Color textPrimary = Color(0xFF1A1A1A);
  static const Color textSecondary = Color(0xFF525252);
  static const Color textLight = Color(0xFF737373);
  static const Color textDarkPrimary = Color(0xFFFAFAFA);
  static const Color textDarkSecondary = Color(0xFFD4D4D4);
  static const Color textDarkLight = Color(0xFFA3A3A3);

  static const Color backgroundPrimary = Color(0xFFF8FAFC);
  static const Color backgroundSecondary = Color(0xFFF1F5F9);
  static const Color backgroundCard = Colors.white;
  static const Color backgroundCardDark = Color(0xFF1E1E1E);
  static const Color backgroundOverlay = Color(0x80000000);

  static const Color statusOnline = Color(0xFF22C55E);
  static const Color statusOffline = Color(0xFF6B7280);
  static const Color statusAway = Color(0xFFF59E0B);
  static const Color statusBusy = Color(0xFFEF4444);

  static const Color successColor = Color(0xFF10B981);
  static const Color warningColor = Color(0xFFFF6B35);
  static const Color errorColor = Color(0xFFEF4444);
  static const Color infoColor = Color(0xFF3B82F6);

  static Color get avatarBgSoft => primaryLightColor.withOpacity(0.1);
  static Color get chipPublicBg => successColor.withOpacity(0.8);
  static Color get chipPrivateBg => warningColor.withOpacity(0.8);
  static Color get chipMemberBg => infoColor.withOpacity(0.8);
  static Color get chipPendingBg => warningColor.withOpacity(0.6);
  static Color get badgeUnreadBg => errorColor;
  static Color get accentViolet => accentColor;

  static Color get buttonPrimary => primaryColor;
  static Color get buttonSecondary => backgroundSecondary;
  static Color get buttonDanger => errorColor;
  static Color get buttonText => white;

  static Color get inputBackground => backgroundSecondary;
  static Color get inputBorder => primaryLightColor.withOpacity(0.3);
  static Color get inputFocusBorder => primaryColor;

  static Color get friendsSelectionColor => primaryDarkColor;
  static Color get channelsSelectionColor => primaryDarkColor;
  static Color get groupsSelectionColor => primaryDarkColor;

  static List<Color> get drawerGradient => [
    backgroundDarkTop,
    backgroundDarkMid,
    backgroundDarkBottom,
  ];

  static const double borderRadiusSmall = 8.0;
  static const double borderRadiusMedium = 12.0;
  static const double borderRadiusLarge = 16.0;
  static const double borderRadiusExtraLarge = 20.0;
  static const double borderRadiusHuge = 24.0;
  static const double borderRadiusRound = 999.0;

  static List<BoxShadow> get cardShadow => [
    BoxShadow(color: primaryColor.withOpacity(0.1), blurRadius: 24, offset: const Offset(0, 8)),
    BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 16, offset: const Offset(0, 4)),
  ];
  static List<BoxShadow> get buttonShadow => [
    BoxShadow(color: primaryColor.withOpacity(0.4), blurRadius: 20, offset: const Offset(0, 10)),
  ];
  static List<BoxShadow> get floatingShadow => [
    BoxShadow(color: primaryColor.withOpacity(0.15), blurRadius: 32, offset: const Offset(0, 16)),
  ];
  static List<BoxShadow> get glowShadow => [
    BoxShadow(color: accentColor.withOpacity(0.3), blurRadius: 24, spreadRadius: 4),
  ];

  static const TextStyle headingLarge = TextStyle(
    fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white,
    letterSpacing: -0.5, height: 1.2,
  );
  static const TextStyle headingMedium = TextStyle(
    fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white,
    letterSpacing: -0.3, height: 1.3,
  );
  static const TextStyle headingSmall = TextStyle(
    fontSize: 20, fontWeight: FontWeight.w600, color: textPrimary,
    letterSpacing: -0.2, height: 1.4,
  );
  static const TextStyle bodyLarge = TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: textPrimary, height: 1.5);
  static const TextStyle bodyMedium = TextStyle(fontSize: 16, fontWeight: FontWeight.w400, color: textPrimary, height: 1.5);
  static const TextStyle bodySmall = TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: textSecondary, height: 1.4);
  static const TextStyle caption = TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: textLight, height: 1.3);

  static ButtonStyle get primaryButtonStyle => ElevatedButton.styleFrom(
    backgroundColor: Colors.transparent, shadowColor: Colors.transparent,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(borderRadiusLarge)),
    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24), elevation: 0,
  );
  static ButtonStyle get secondaryButtonStyle => ElevatedButton.styleFrom(
    backgroundColor: backgroundSecondary, foregroundColor: textPrimary,
    shadowColor: Colors.transparent,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(borderRadiusLarge)),
    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24), elevation: 0,
  );

  static InputDecoration get inputDecoration => InputDecoration(
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(borderRadiusLarge), borderSide: BorderSide.none),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(borderRadiusLarge), borderSide: BorderSide(color: backgroundSecondary, width: 1)),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(borderRadiusLarge), borderSide: BorderSide(color: primaryColor, width: 2)),
    filled: true, fillColor: backgroundSecondary,
    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
    labelStyle: const TextStyle(color: textSecondary),
    hintStyle: TextStyle(color: textLight),
  );

  static BoxDecoration get cardDecoration => BoxDecoration(
    color: backgroundCard, borderRadius: BorderRadius.circular(borderRadiusLarge), boxShadow: cardShadow,
  );
  static BoxDecoration get cardDecorationDark => BoxDecoration(
    color: backgroundCardDark, borderRadius: BorderRadius.circular(borderRadiusLarge),
    boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.3), blurRadius: 16, offset: const Offset(0, 8))],
  );
  static BoxDecoration get primaryGradientDecoration => BoxDecoration(
    gradient: LinearGradient(colors: primaryGradient, begin: Alignment.topLeft, end: Alignment.bottomRight),
    borderRadius: BorderRadius.circular(borderRadiusLarge), boxShadow: buttonShadow,
  );
  static BoxDecoration get backgroundGradientDecorationLight => BoxDecoration(
    gradient: LinearGradient(colors: backgroundGradientLight, begin: Alignment.topCenter, end: Alignment.bottomCenter),
  );
  static BoxDecoration get backgroundGradientDecorationDark => BoxDecoration(
    gradient: LinearGradient(colors: backgroundGradientDark, begin: Alignment.topCenter, end: Alignment.bottomCenter),
  );

  static Color grey(int shade) => Color(0xFF000000 + (shade << 16) + (shade << 8) + shade);
  static Color translucentWhite(double opacity) => white.withOpacity(opacity);
  static Color translucentBlack(double opacity) => black.withOpacity(opacity);
  static Color translucentPrimary(double opacity) => primaryColor.withOpacity(opacity);
  static Color greenAccent(double opacity) => accentColor.withOpacity(opacity);
}
