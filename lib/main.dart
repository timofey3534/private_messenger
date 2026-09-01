import 'package:flutter/material.dart';
import 'services/theme_service.dart';
import 'services/settings_service.dart';
import 'services/notification_service.dart';
import 'services/auth_lock_service.dart';
import 'screens/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize all services
  final themeService = ThemeService();
  final settingsService = SettingsService();
  final notificationService = NotificationService();
  final authLockService = AuthLockService();
  
  // Load settings and theme
  await Future.wait([
    themeService.load(),
    settingsService.load(),
    notificationService.initialize(),
    authLockService.initialize(),
  ]);

  runApp(MyApp(
    themeService: themeService,
    settingsService: settingsService,
  ));
}

class MyApp extends StatelessWidget {
  final ThemeService themeService;
  final SettingsService settingsService;

  const MyApp({
    super.key,
    required this.themeService,
    required this.settingsService,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeService.themeMode,
      builder: (context, themeMode, child) {
        return ValueListenableBuilder<String>(
          valueListenable: themeService.colorPreset,
          builder: (context, colorPreset, child) {
            return ValueListenableBuilder<double>(
              valueListenable: settingsService.fontSize,
              builder: (context, fontSize, child) {
                return MaterialApp(
                  title: 'Private Messenger',
                  debugShowCheckedModeBanner: false,
                  themeMode: themeMode,
                  theme: _buildLightTheme(colorPreset, fontSize),
                  darkTheme: _buildDarkTheme(colorPreset, fontSize),
                  home: const SplashScreen(),
                );
              },
            );
          },
        );
      },
    );
  }

  /// Build light theme based on color preset
  ThemeData _buildLightTheme(String colorPreset, double fontSize) {
    final baseTheme = ThemeData.light(useMaterial3: true);
    return baseTheme.copyWith(
      textTheme: _scaleTextTheme(baseTheme.textTheme, fontSize),
      colorScheme: baseTheme.colorScheme.copyWith(
        primary: ThemeService.primaryColor,
        secondary: ThemeService.accentColor,
        tertiary: ThemeService.primaryLightColor,
      ),
      cardColor: ThemeService.backgroundCard,
      scaffoldBackgroundColor: ThemeService.appBackgroundLight,
    );
  }

  /// Build dark theme based on color preset  
  ThemeData _buildDarkTheme(String colorPreset, double fontSize) {
    final baseTheme = ThemeData.dark(useMaterial3: true);
    return baseTheme.copyWith(
      textTheme: _scaleTextTheme(baseTheme.textTheme, fontSize),
      colorScheme: baseTheme.colorScheme.copyWith(
        primary: ThemeService.primaryColor,
        secondary: ThemeService.accentColor,
        tertiary: ThemeService.primaryLightColor,
      ),
      cardColor: ThemeService.backgroundCardDark,
      scaffoldBackgroundColor: ThemeService.appBackgroundDark,
    );
  }

  /// Scale text theme based on font size setting
  TextTheme _scaleTextTheme(TextTheme baseTheme, double scale) {
    return baseTheme.copyWith(
      displayLarge: baseTheme.displayLarge?.copyWith(fontSize: (baseTheme.displayLarge?.fontSize ?? 57) * scale),
      displayMedium: baseTheme.displayMedium?.copyWith(fontSize: (baseTheme.displayMedium?.fontSize ?? 45) * scale),
      displaySmall: baseTheme.displaySmall?.copyWith(fontSize: (baseTheme.displaySmall?.fontSize ?? 36) * scale),
      headlineLarge: baseTheme.headlineLarge?.copyWith(fontSize: (baseTheme.headlineLarge?.fontSize ?? 32) * scale),
      headlineMedium: baseTheme.headlineMedium?.copyWith(fontSize: (baseTheme.headlineMedium?.fontSize ?? 28) * scale),
      headlineSmall: baseTheme.headlineSmall?.copyWith(fontSize: (baseTheme.headlineSmall?.fontSize ?? 24) * scale),
      titleLarge: baseTheme.titleLarge?.copyWith(fontSize: (baseTheme.titleLarge?.fontSize ?? 22) * scale),
      titleMedium: baseTheme.titleMedium?.copyWith(fontSize: (baseTheme.titleMedium?.fontSize ?? 16) * scale),
      titleSmall: baseTheme.titleSmall?.copyWith(fontSize: (baseTheme.titleSmall?.fontSize ?? 14) * scale),
      bodyLarge: baseTheme.bodyLarge?.copyWith(fontSize: (baseTheme.bodyLarge?.fontSize ?? 16) * scale),
      bodyMedium: baseTheme.bodyMedium?.copyWith(fontSize: (baseTheme.bodyMedium?.fontSize ?? 14) * scale),
      bodySmall: baseTheme.bodySmall?.copyWith(fontSize: (baseTheme.bodySmall?.fontSize ?? 12) * scale),
      labelLarge: baseTheme.labelLarge?.copyWith(fontSize: (baseTheme.labelLarge?.fontSize ?? 14) * scale),
      labelMedium: baseTheme.labelMedium?.copyWith(fontSize: (baseTheme.labelMedium?.fontSize ?? 12) * scale),
      labelSmall: baseTheme.labelSmall?.copyWith(fontSize: (baseTheme.labelSmall?.fontSize ?? 11) * scale),
    );
  }
}
