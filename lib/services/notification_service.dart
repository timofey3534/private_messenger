import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
// import 'package:audioplayers/audioplayers.dart';
import 'settings_service.dart';
import 'dart:io';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();
  // Audio playback is currently disabled on desktop; keep placeholder if needed later
  // final AudioPlayer _audioPlayer = AudioPlayer();
  final SettingsService _settings = SettingsService();

  bool _isInitialized = false;

  /// Initialize notification service
  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      // Android settings
      const AndroidInitializationSettings androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');

      // iOS settings
      const DarwinInitializationSettings iosSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      // Linux settings
      const LinuxInitializationSettings linuxSettings = LinuxInitializationSettings(
        defaultActionName: 'Open notification',
      );

      const InitializationSettings initializationSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
        macOS: iosSettings,
        linux: linuxSettings,
      );

      await _notifications.initialize(
        initializationSettings,
        onDidReceiveNotificationResponse: _onNotificationTapped,
      );

      // Request permissions on supported platforms
      await _requestPermissions();

      _isInitialized = true;
      print('NotificationService: Initialized successfully');
    } catch (e) {
      print('NotificationService: Initialization error: $e');
    }
  }

  /// Request notification permissions
  Future<void> _requestPermissions() async {
    try {
      if (Platform.isAndroid) {
        final AndroidFlutterLocalNotificationsPlugin? androidImplementation =
            _notifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        await androidImplementation?.requestNotificationsPermission();
      }
    } catch (e) {
      print('NotificationService: Permission request error: $e');
    }
  }

  /// Handle notification tap
  void _onNotificationTapped(NotificationResponse response) {
    final String? payload = response.payload;
    print('NotificationService: Notification tapped with payload: $payload');
  }

  /// Show notification for new message
  Future<void> showMessageNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
    bool isGroupMessage = false,
    bool isChannelMessage = false,
  }) async {
    if (!_isInitialized) {
      await initialize();
    }
    if (!_settings.notificationsEnabled.value) {
      print('NotificationService: Notifications disabled');
      return;
    }

    try {
      const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
        'messages',
        'Messages',
        channelDescription: 'New message notifications',
        importance: Importance.high,
        priority: Priority.high,
        enableVibration: true,
        playSound: true,
      );

      const NotificationDetails details = NotificationDetails(android: androidDetails);

      await _notifications.show(
        id,
        title,
        _settings.hidePreview.value ? 'Новое сообщение' : body,
        details,
        payload: payload,
      );

      // Play sound if enabled
      if (_settings.soundEnabled.value) {
        await _playNotificationSound();
      }

      // Vibrate if enabled
      if (_settings.vibrationsEnabled.value) {
        await _vibrate();
      }

      print('NotificationService: Message notification shown');
    } catch (e) {
      print('NotificationService: Error showing notification: $e');
    }
  }

  /// Show notification for system messages
  Future<void> showSystemNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_isInitialized) {
      await initialize();
    }
    if (!_settings.notificationsEnabled.value) return;

    try {
      const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
        'system',
        'System',
        channelDescription: 'System notifications',
        importance: Importance.high,
        priority: Priority.high,
      );

      const NotificationDetails details = NotificationDetails(android: androidDetails);

      await _notifications.show(id, title, body, details, payload: payload);

      if (_settings.soundEnabled.value) {
        await _playNotificationSound();
      }
    } catch (e) {
      print('NotificationService: Error showing system notification: $e');
    }
  }

  /// Play notification sound
  Future<void> _playNotificationSound() async {
    try {
      if (!_settings.soundEnabled.value) return;
      // Simple beep sound for desktop platforms
      if (kIsWeb || Platform.isLinux || Platform.isMacOS) {
        // Try to play a simple sound - this is optional and may not work on all platforms
      }
    } catch (e) {
      print('NotificationService: Error playing sound: $e');
    }
  }

  /// Trigger vibration
  Future<void> _vibrate() async {
    try {
      if (!_settings.vibrationsEnabled.value) return;

      // Use HapticFeedback instead of Vibration for better compatibility
      await HapticFeedback.lightImpact();
    } catch (e) {
      print('NotificationService: Error vibrating: $e');
    }
  }

  /// Cancel specific notification
  Future<void> cancelNotification(int id) async {
    try {
      await _notifications.cancel(id);
    } catch (e) {
      print('NotificationService: Error canceling notification: $e');
    }
  }

  /// Cancel all notifications
  Future<void> cancelAllNotifications() async {
    try {
      await _notifications.cancelAll();
    } catch (e) {
      print('NotificationService: Error canceling all notifications: $e');
    }
  }

  /// Show local notification (legacy method for compatibility)
  Future<void> showLocalNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    await showMessageNotification(
      id: id,
      title: title,
      body: body,
      payload: payload,
    );
  }

  /// Check if notifications are enabled
  Future<bool> areNotificationsEnabled() async {
    if (Platform.isAndroid) {
      final AndroidFlutterLocalNotificationsPlugin? androidImplementation =
          _notifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await androidImplementation?.areNotificationsEnabled() ?? false;
    }
    return true; // Assume enabled on other platforms
  }

  /// Open notification settings (Android only)
  Future<void> openNotificationSettings() async {
    try {
      // This method might not be available in all versions
      print('NotificationService: Opening notification settings not supported on this platform');
    } catch (e) {
      print('NotificationService: Error opening notification settings: $e');
    }
  }
}


