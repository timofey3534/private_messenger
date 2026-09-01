import 'package:flutter/material.dart';
import 'services/theme_service.dart';
import 'services/settings_service.dart';
import 'services/notification_service.dart';
import 'services/auth_lock_service.dart';
import 'services/preset_service.dart';
import 'services/vless_service.dart';
import 'theme/glass_theme.dart';
import 'screens/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize all services
  final themeService = ThemeService();
  final settingsService = SettingsService();
  final notificationService = NotificationService();
  final authLockService = AuthLockService();
  final presetService = PresetService();
  final vlessService = VlessService();
  
  // Load settings and theme
  await Future.wait([
    themeService.load(),
    settingsService.load(),
    presetService.load('system'),
    vlessService.load(),
    notificationService.initialize(),
    authLockService.initialize(),
  ]);

  // Keep legacy ThemeService in sync with Glass preset (for old screens)
  presetService.current.addListener(() {
    themeService.applyPreset(presetService.current.value);
  });
  themeService.applyPreset(presetService.current.value);

  // Auto-start VLESS proxy if enabled (RKN bypass)
  if (vlessService.isEnabled.value) {
    // Don't block startup — run in background
    // ignore: unawaited_futures
    vlessService.start();
  }

  runApp(MyApp(
    themeService: themeService,
    settingsService: settingsService,
    presetService: presetService,
  ));
}

class MyApp extends StatelessWidget {
  final ThemeService themeService;
  final SettingsService settingsService;
  final PresetService presetService;

  const MyApp({
    super.key,
    required this.themeService,
    required this.settingsService,
    required this.presetService,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: presetService.current,
      builder: (context, preset, _) {
        return ValueListenableBuilder<double>(
          valueListenable: settingsService.fontSize,
          builder: (context, fontSize, child) {
            final glassTheme = GlassTheme.fromPreset(preset);
            // Apply font scale
            final scaled = glassTheme.copyWith(
              textTheme: _scaleTextTheme(glassTheme.textTheme, fontSize * preset.density),
            );
            return MaterialApp(
              title: 'Private Messenger',
              debugShowCheckedModeBanner: false,
              theme: scaled,
              darkTheme: scaled,
              themeMode: ThemeMode.dark,
              home: const SplashScreen(),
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
