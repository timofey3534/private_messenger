/// Single source of truth for app-wide configuration.
///
/// IMPORTANT: [baseUrl] must be the same for REST ([ApiService]) and
/// WebSocket ([WebSocketService]). Change it here — both services re-export it.
class AppConfig {
  /// Production server URL (Caddy TLS, see CLAUDE.md Deployment).
  /// Keep in sync with `backend/config.py` SERVER_PORT / deployment docs.
  static const String baseUrl = 'https://messenger.example.com:2115';

  // Prevent instantiation.
  const AppConfig._();
}
