import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/preset.dart';

class PresetService {
  static final PresetService _i = PresetService._internal();
  factory PresetService() => _i;
  PresetService._internal();

  static const _currentKey = 'glass_current_preset';
  static const _customKey = 'glass_custom_presets';
  static const _perfKey = 'perf_mode'; // balanced, performance, beauty, high

  final ValueNotifier<GlassPreset> current = ValueNotifier(GlassPreset.ios26('system'));
  final ValueNotifier<List<GlassPreset>> customs = ValueNotifier([]);
  final ValueNotifier<String> perfMode = ValueNotifier('balanced'); // balanced|performance|beauty|high

  Future<void> load(String username) async {
    final prefs = await SharedPreferences.getInstance();
    final perf = prefs.getString(_perfKey) ?? 'balanced';
    perfMode.value = perf;

    final curStr = prefs.getString(_currentKey);
    if (curStr != null) {
      try {
        final j = json.decode(curStr) as Map<String, dynamic>;
        current.value = GlassPreset.fromJson(j);
      } catch (_) {}
    } else {
      current.value = GlassPreset.ios26(username);
    }

    final customStr = prefs.getString(_customKey);
    if (customStr != null) {
      try {
        final list = (json.decode(customStr) as List).cast<Map<String, dynamic>>();
        customs.value = list.map(GlassPreset.fromJson).toList();
      } catch (_) {}
    }
  }

  Future<void> setCurrent(GlassPreset p) async {
    current.value = p;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_currentKey, json.encode(p.toJson()));
  }

  Future<void> saveCustom(GlassPreset p) async {
    final list = List<GlassPreset>.from(customs.value);
    final idx = list.indexWhere((e) => e.id == p.id);
    if (idx >= 0) list[idx] = p; else list.add(p);
    customs.value = list;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_customKey, json.encode(list.map((e) => e.toJson()).toList()));
  }

  Future<void> deleteCustom(String id) async {
    final list = List<GlassPreset>.from(customs.value)..removeWhere((e) => e.id == id);
    customs.value = list;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_customKey, json.encode(list.map((e) => e.toJson()).toList()));
  }

  Future<void> setPerf(String mode) async {
    perfMode.value = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_perfKey, mode);
  }

  // For chat sharing: produce encrypted-share string via CryptoService (caller encrypts)
  String exportShare(GlassPreset p) => p.toShareString();
  GlassPreset? importShare(String s) => GlassPreset.tryFromShareString(s);

  List<GlassPreset> get allPresets => [
        GlassPreset.ios26('system'),
        GlassPreset.midnight('system'),
        GlassPreset.neon('system'),
        ...customs.value,
      ];

  bool get isHighPerf => perfMode.value == 'performance';
  bool get isBeauty => perfMode.value == 'beauty';
  bool get isHighHz => perfMode.value == 'high';
  double get effectiveBlur => isHighPerf ? 0 : current.value.blur;
}
