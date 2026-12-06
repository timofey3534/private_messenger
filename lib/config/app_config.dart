/// Single source of truth for app-wide configuration.
///
/// IMPORTANT: [baseUrl] must be the same for REST ([ApiService]) and
/// WebSocket ([WebSocketService]). Both services re-export it.
///
/// The backend address is supplied at build/run time and is NEVER hardcoded:
///   flutter run --dart-define=BASE_URL=https://your-host:8443
///   flutter build apk --dart-define=BASE_URL=https://your-host:8443
///
/// Without `--dart-define` the app points at the local development server.
class AppConfig {
  /// Backend base URL (REST + Socket.IO), provided via `--dart-define=BASE_URL=...`.
  static const String baseUrl = String.fromEnvironment(
    'BASE_URL',
    defaultValue: 'http://localhost:38237',
  );

  // Prevent instantiation.
  const AppConfig._();
}
