import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:io';

class AuthLockService {
  static const String _keyAppLocked = 'app_locked';
  static const String _keyBiometricsEnabled = 'biometrics_enabled';
  static const String _keyLockTimeout = 'lock_timeout';
  static const String _keyLastActiveTime = 'last_active_time';

  final LocalAuthentication _localAuth = LocalAuthentication();
  final ValueNotifier<bool> isLocked = ValueNotifier<bool>(false);
  final ValueNotifier<bool> biometricsAvailable = ValueNotifier<bool>(false);
  
  static final AuthLockService _instance = AuthLockService._internal();
  factory AuthLockService() => _instance;
  AuthLockService._internal();

  /// Initialize the service
  Future<void> initialize() async {
    await _checkBiometricSupport();
    await _loadLockState();
  }

  /// Check if biometric authentication is available
  Future<void> _checkBiometricSupport() async {
    try {
      final bool isAvailable = await _localAuth.canCheckBiometrics;
      final bool isDeviceSupported = await _localAuth.isDeviceSupported();
      biometricsAvailable.value = isAvailable && isDeviceSupported;
      
      if (biometricsAvailable.value) {
        final List<BiometricType> availableBiometrics = await _localAuth.getAvailableBiometrics();
        print('AuthLockService: Available biometrics: $availableBiometrics');
      }
    } catch (e) {
      print('AuthLockService: Error checking biometric support: $e');
      biometricsAvailable.value = false;
    }
  }

  /// Load lock state from preferences
  Future<void> _loadLockState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final bool appLocked = prefs.getBool(_keyAppLocked) ?? false;
      
      if (appLocked) {
        final int? lastActiveTime = prefs.getInt(_keyLastActiveTime);
        final int lockTimeout = prefs.getInt(_keyLockTimeout) ?? 300000; // 5 minutes default
        
        if (lastActiveTime != null) {
          final int timeSinceLastActive = DateTime.now().millisecondsSinceEpoch - lastActiveTime;
          if (timeSinceLastActive > lockTimeout) {
            isLocked.value = true;
          }
        } else {
          isLocked.value = true;
        }
      }
    } catch (e) {
      print('AuthLockService: Error loading lock state: $e');
    }
  }

  /// Enable app lock with optional biometric authentication
  Future<bool> enableAppLock({bool enableBiometrics = false}) async {
    try {
      if (enableBiometrics && !biometricsAvailable.value) {
        print('AuthLockService: Biometrics not available');
        return false;
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyAppLocked, true);
      await prefs.setBool(_keyBiometricsEnabled, enableBiometrics);
      
      isLocked.value = false; // Don't lock immediately after enabling
      await _updateLastActiveTime();
      
      print('AuthLockService: App lock enabled (biometrics: $enableBiometrics)');
      return true;
    } catch (e) {
      print('AuthLockService: Error enabling app lock: $e');
      return false;
    }
  }

  /// Disable app lock
  Future<bool> disableAppLock() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyAppLocked, false);
      await prefs.setBool(_keyBiometricsEnabled, false);
      
      isLocked.value = false;
      
      print('AuthLockService: App lock disabled');
      return true;
    } catch (e) {
      print('AuthLockService: Error disabling app lock: $e');
      return false;
    }
  }

  /// Check if app lock is enabled
  Future<bool> isAppLockEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_keyAppLocked) ?? false;
    } catch (e) {
      print('AuthLockService: Error checking app lock state: $e');
      return false;
    }
  }

  /// Check if biometrics are enabled
  Future<bool> isBiometricsEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_keyBiometricsEnabled) ?? false;
    } catch (e) {
      print('AuthLockService: Error checking biometrics state: $e');
      return false;
    }
  }

  /// Authenticate user with biometrics or password
  Future<bool> authenticate({String? password}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final bool biometricsEnabled = prefs.getBool(_keyBiometricsEnabled) ?? false;

      if (biometricsEnabled && biometricsAvailable.value) {
        return await _authenticateWithBiometrics();
      } else {
        // For now, we'll use a simple PIN/password system
        // In a real app, you'd want to implement proper password authentication
        return await _authenticateWithPassword(password);
      }
    } catch (e) {
      print('AuthLockService: Error during authentication: $e');
      return false;
    }
  }

  /// Authenticate with biometrics
  Future<bool> _authenticateWithBiometrics() async {
    try {
      final bool didAuthenticate = await _localAuth.authenticate(
        localizedReason: 'Подтвердите свою личность для разблокировки приложения',
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
        ),
      );

      if (didAuthenticate) {
        isLocked.value = false;
        await _updateLastActiveTime();
        print('AuthLockService: Biometric authentication successful');
      }

      return didAuthenticate;
    } on PlatformException catch (e) {
      print('AuthLockService: Biometric authentication error: $e');
      return false;
    }
  }

  /// Authenticate with password/PIN
  Future<bool> _authenticateWithPassword(String? password) async {
    // This is a simplified implementation
    // In a real app, you'd want to store a hashed password or use a proper authentication system
    if (password == null || password.isEmpty) {
      return false;
    }

    // For demo purposes, accept any 4+ character password
    if (password.length >= 4) {
      isLocked.value = false;
      await _updateLastActiveTime();
      print('AuthLockService: Password authentication successful');
      return true;
    }

    return false;
  }

  /// Lock the app
  Future<void> lockApp() async {
    isLocked.value = true;
    print('AuthLockService: App locked');
  }

  /// Update last active time
  Future<void> _updateLastActiveTime() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_keyLastActiveTime, DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      print('AuthLockService: Error updating last active time: $e');
    }
  }

  /// Update last active time (called when user interacts with app)
  Future<void> updateActivity() async {
    if (!isLocked.value) {
      await _updateLastActiveTime();
    }
  }

  /// Set lock timeout in milliseconds
  Future<void> setLockTimeout(int timeoutMs) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_keyLockTimeout, timeoutMs);
      print('AuthLockService: Lock timeout set to ${timeoutMs}ms');
    } catch (e) {
      print('AuthLockService: Error setting lock timeout: $e');
    }
  }

  /// Get available biometric types
  Future<List<BiometricType>> getAvailableBiometrics() async {
    try {
      if (!biometricsAvailable.value) return [];
      return await _localAuth.getAvailableBiometrics();
    } catch (e) {
      print('AuthLockService: Error getting available biometrics: $e');
      return [];
    }
  }

  /// Get biometric type name
  String getBiometricTypeName(BiometricType type) {
    switch (type) {
      case BiometricType.face:
        return 'Face ID';
      case BiometricType.fingerprint:
        return 'Отпечаток пальца';
      case BiometricType.iris:
        return 'Сканер радужки';
      case BiometricType.weak:
        return 'Слабая биометрия';
      case BiometricType.strong:
        return 'Сильная биометрия';
    }
  }

  /// Check if device supports biometrics for the current platform
  bool get supportsBiometrics {
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS || Platform.isMacOS || Platform.isWindows;
  }
} 