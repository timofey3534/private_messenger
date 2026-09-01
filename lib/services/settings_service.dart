import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsService {
  static const String _keyFontSize = 'font_size';
  static const String _keyAnimationsEnabled = 'animations_enabled';
  static const String _keyNotificationsEnabled = 'notifications_enabled';
  static const String _keyVibrationsEnabled = 'vibrations_enabled';
  static const String _keySoundEnabled = 'sound_enabled';
  static const String _keyAppLockEnabled = 'app_lock_enabled';
  static const String _keyHidePreview = 'hide_preview';
  static const String _keyBiometricsEnabled = 'biometrics_enabled';

  // Font sizes
  static const double fontSizeSmall = 0.85;
  static const double fontSizeNormal = 1.0;
  static const double fontSizeLarge = 1.15;
  static const double fontSizeExtraLarge = 1.3;

  // Observables for real-time updates
  final ValueNotifier<double> fontSize = ValueNotifier<double>(fontSizeNormal);
  final ValueNotifier<bool> animationsEnabled = ValueNotifier<bool>(true);
  final ValueNotifier<bool> notificationsEnabled = ValueNotifier<bool>(true);
  final ValueNotifier<bool> vibrationsEnabled = ValueNotifier<bool>(true);
  final ValueNotifier<bool> soundEnabled = ValueNotifier<bool>(true);
  final ValueNotifier<bool> appLockEnabled = ValueNotifier<bool>(false);
  final ValueNotifier<bool> hidePreview = ValueNotifier<bool>(false);
  final ValueNotifier<bool> biometricsEnabled = ValueNotifier<bool>(false);

  static final SettingsService _instance = SettingsService._internal();
  factory SettingsService() => _instance;
  SettingsService._internal();

  /// Load all settings from SharedPreferences
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      fontSize.value = prefs.getDouble(_keyFontSize) ?? fontSizeNormal;
      animationsEnabled.value = prefs.getBool(_keyAnimationsEnabled) ?? true;
      notificationsEnabled.value = prefs.getBool(_keyNotificationsEnabled) ?? true;
      vibrationsEnabled.value = prefs.getBool(_keyVibrationsEnabled) ?? true;
      soundEnabled.value = prefs.getBool(_keySoundEnabled) ?? true;
      appLockEnabled.value = prefs.getBool(_keyAppLockEnabled) ?? false;
      hidePreview.value = prefs.getBool(_keyHidePreview) ?? false;
      biometricsEnabled.value = prefs.getBool(_keyBiometricsEnabled) ?? false;
      
      print('SettingsService: Settings loaded successfully');
    } catch (e) {
      print('SettingsService: Error loading settings: $e');
    }
  }

  /// Set font size
  Future<void> setFontSize(double size) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyFontSize, size);
      fontSize.value = size;
      print('SettingsService: Font size set to $size');
    } catch (e) {
      print('SettingsService: Error setting font size: $e');
    }
  }

  /// Toggle animations
  Future<void> setAnimationsEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyAnimationsEnabled, enabled);
      animationsEnabled.value = enabled;
      print('SettingsService: Animations enabled: $enabled');
    } catch (e) {
      print('SettingsService: Error setting animations: $e');
    }
  }

  /// Toggle notifications
  Future<void> setNotificationsEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyNotificationsEnabled, enabled);
      notificationsEnabled.value = enabled;
      print('SettingsService: Notifications enabled: $enabled');
    } catch (e) {
      print('SettingsService: Error setting notifications: $e');
    }
  }

  /// Toggle vibrations
  Future<void> setVibrationsEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyVibrationsEnabled, enabled);
      vibrationsEnabled.value = enabled;
      print('SettingsService: Vibrations enabled: $enabled');
    } catch (e) {
      print('SettingsService: Error setting vibrations: $e');
    }
  }

  /// Toggle sound notifications
  Future<void> setSoundEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keySoundEnabled, enabled);
      soundEnabled.value = enabled;
      print('SettingsService: Sound enabled: $enabled');
    } catch (e) {
      print('SettingsService: Error setting sound: $e');
    }
  }

  /// Toggle app lock
  Future<void> setAppLockEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyAppLockEnabled, enabled);
      appLockEnabled.value = enabled;
      print('SettingsService: App lock enabled: $enabled');
    } catch (e) {
      print('SettingsService: Error setting app lock: $e');
    }
  }

  /// Toggle hide preview in notifications
  Future<void> setHidePreview(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyHidePreview, enabled);
      hidePreview.value = enabled;
      print('SettingsService: Hide preview enabled: $enabled');
    } catch (e) {
      print('SettingsService: Error setting hide preview: $e');
    }
  }

  /// Toggle biometric authentication
  Future<void> setBiometricsEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyBiometricsEnabled, enabled);
      biometricsEnabled.value = enabled;
      print('SettingsService: Biometrics enabled: $enabled');
    } catch (e) {
      print('SettingsService: Error setting biometrics: $e');
    }
  }

  /// Clear all settings data
  Future<void> clearAllData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      
      // Reset to defaults
      fontSize.value = fontSizeNormal;
      animationsEnabled.value = true;
      notificationsEnabled.value = true;
      vibrationsEnabled.value = true;
      soundEnabled.value = true;
      appLockEnabled.value = false;
      hidePreview.value = false;
      biometricsEnabled.value = false;
      
      print('SettingsService: All settings data cleared');
    } catch (e) {
      print('SettingsService: Error clearing settings data: $e');
    }
  }

  /// Get font size name
  String getFontSizeName(double size) {
    if (size <= fontSizeSmall) return 'Маленький';
    if (size <= fontSizeNormal) return 'Обычный';
    if (size <= fontSizeLarge) return 'Большой';
    return 'Очень большой';
  }

  /// Get all available font sizes
  static const List<double> availableFontSizes = [
    fontSizeSmall,
    fontSizeNormal,
    fontSizeLarge,
    fontSizeExtraLarge,
  ];

  /// Get font size names
  static const List<String> fontSizeNames = [
    'Маленький',
    'Обычный',
    'Большой',
    'Очень большой',
  ];
} 