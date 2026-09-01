import 'dart:convert';
import 'package:flutter/material.dart';

/// Liquid Glass preset — fully customizable, serializable, shareable via E2EE chat.
/// Export: base64(json) string that can be sent as `type: preset_share` message.
class GlassPreset {
  final String id; // e.g. 'ios26', 'midnight', 'custom_123'
  final String name; // display name
  final String author; // creator username
  final Brightness brightness;
  final Color primary;
  final Color secondary;
  final Color backgroundTop;
  final Color backgroundBottom;
  final Color surface; // card surface
  final Color textPrimary;
  final double blur; // 0..30
  final double radius; // 8..32
  final double opacity; // 0.1..1.0 surface opacity
  final double saturation; // 0..2
  final String fontFamily; // 'system', 'inter', 'manrope'
  final double density; // 0.8..1.2
  final bool shadows;
  final bool glassBorder; // thin white border
  final DateTime createdAt;

  const GlassPreset({
    required this.id,
    required this.name,
    required this.author,
    required this.brightness,
    required this.primary,
    required this.secondary,
    required this.backgroundTop,
    required this.backgroundBottom,
    required this.surface,
    required this.textPrimary,
    required this.blur,
    required this.radius,
    required this.opacity,
    required this.saturation,
    required this.fontFamily,
    required this.density,
    required this.shadows,
    required this.glassBorder,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'author': author,
        'brightness': brightness == Brightness.dark ? 'dark' : 'light',
        'primary': primary.value,
        'secondary': secondary.value,
        'backgroundTop': backgroundTop.value,
        'backgroundBottom': backgroundBottom.value,
        'surface': surface.value,
        'textPrimary': textPrimary.value,
        'blur': blur,
        'radius': radius,
        'opacity': opacity,
        'saturation': saturation,
        'fontFamily': fontFamily,
        'density': density,
        'shadows': shadows,
        'glassBorder': glassBorder,
        'createdAt': createdAt.toIso8601String(),
      };

  factory GlassPreset.fromJson(Map<String, dynamic> j) => GlassPreset(
        id: j['id'] as String,
        name: j['name'] as String,
        author: j['author'] as String? ?? 'unknown',
        brightness: (j['brightness'] == 'dark') ? Brightness.dark : Brightness.light,
        primary: Color(j['primary'] as int),
        secondary: Color(j['secondary'] as int),
        backgroundTop: Color(j['backgroundTop'] as int),
        backgroundBottom: Color(j['backgroundBottom'] as int),
        surface: Color(j['surface'] as int),
        textPrimary: Color(j['textPrimary'] as int),
        blur: (j['blur'] as num).toDouble(),
        radius: (j['radius'] as num).toDouble(),
        opacity: (j['opacity'] as num).toDouble(),
        saturation: (j['saturation'] as num?)?.toDouble() ?? 1.0,
        fontFamily: j['fontFamily'] as String? ?? 'system',
        density: (j['density'] as num?)?.toDouble() ?? 1.0,
        shadows: j['shadows'] as bool? ?? true,
        glassBorder: j['glassBorder'] as bool? ?? true,
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
      );

  /// Shareable string: `preset:base64(json)` — E2EE encrypted like any message
  String toShareString() {
    final jsonStr = json.encode(toJson());
    return 'preset:${base64Encode(utf8.encode(jsonStr))}';
  }

  static GlassPreset? tryFromShareString(String s) {
    try {
      if (!s.startsWith('preset:')) return null;
      final b64 = s.substring(7);
      final jsonStr = utf8.decode(base64Decode(b64));
      final j = json.decode(jsonStr) as Map<String, dynamic>;
      return GlassPreset.fromJson(j);
    } catch (_) {
      return null;
    }
  }

  GlassPreset copyWith({
    String? id,
    String? name,
    Brightness? brightness,
    Color? primary,
    Color? secondary,
    Color? backgroundTop,
    Color? backgroundBottom,
    Color? surface,
    Color? textPrimary,
    double? blur,
    double? radius,
    double? opacity,
    double? saturation,
    String? fontFamily,
    double? density,
    bool? shadows,
    bool? glassBorder,
  }) =>
      GlassPreset(
        id: id ?? this.id,
        name: name ?? this.name,
        author: author,
        brightness: brightness ?? this.brightness,
        primary: primary ?? this.primary,
        secondary: secondary ?? this.secondary,
        backgroundTop: backgroundTop ?? this.backgroundTop,
        backgroundBottom: backgroundBottom ?? this.backgroundBottom,
        surface: surface ?? this.surface,
        textPrimary: textPrimary ?? this.textPrimary,
        blur: blur ?? this.blur,
        radius: radius ?? this.radius,
        opacity: opacity ?? this.opacity,
        saturation: saturation ?? this.saturation,
        fontFamily: fontFamily ?? this.fontFamily,
        density: density ?? this.density,
        shadows: shadows ?? this.shadows,
        glassBorder: glassBorder ?? this.glassBorder,
        createdAt: createdAt,
      );

  // Quick presets
  static GlassPreset ios26(String author) => GlassPreset(
        id: 'ios26',
        name: 'iOS 26 Glass',
        author: author,
        brightness: Brightness.dark,
        primary: const Color(0xFF7C3AED),
        secondary: const Color(0xFF06B6D4),
        backgroundTop: const Color(0xFF0F172A),
        backgroundBottom: const Color(0xFF1E1B4B),
        surface: const Color(0x1AFFFFFF),
        textPrimary: Colors.white,
        blur: 20,
        radius: 24,
        opacity: 0.12,
        saturation: 1.4,
        fontFamily: 'system',
        density: 1.0,
        shadows: true,
        glassBorder: true,
        createdAt: DateTime.now(),
      );

  static GlassPreset midnight(String author) => GlassPreset(
        id: 'midnight',
        name: 'Midnight Neon',
        author: author,
        brightness: Brightness.dark,
        primary: const Color(0xFF00FF88),
        secondary: const Color(0xFF00D1FF),
        backgroundTop: const Color(0xFF020617),
        backgroundBottom: const Color(0xFF0F172A),
        surface: const Color(0x0DFFFFFF),
        textPrimary: Colors.white,
        blur: 16,
        radius: 20,
        opacity: 0.08,
        saturation: 1.2,
        fontFamily: 'system',
        density: 0.95,
        shadows: false,
        glassBorder: false,
        createdAt: DateTime.now(),
      );

  static GlassPreset neon(String author) => GlassPreset(
        id: 'neon',
        name: 'Neon Cyber',
        author: author,
        brightness: Brightness.dark,
        primary: const Color(0xFFFF2E63),
        secondary: const Color(0xFF08D9D6),
        backgroundTop: const Color(0xFF252A34),
        backgroundBottom: const Color(0xFF1A1A2E),
        surface: const Color(0x1AFFFFFF),
        textPrimary: Colors.white,
        blur: 24,
        radius: 28,
        opacity: 0.15,
        saturation: 1.6,
        fontFamily: 'manrope',
        density: 1.05,
        shadows: true,
        glassBorder: true,
        createdAt: DateTime.now(),
      );
}
