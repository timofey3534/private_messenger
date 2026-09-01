/// Single source of truth for app-wide configuration.
///
/// IMPORTANT: [baseUrl] must be the same for REST ([ApiService]) and
/// WebSocket ([WebSocketService]). Change it here — both services re-export it.
class AppConfig {
  /// Production server URL (Caddy TLS, see CLAUDE.md Deployment).
  /// Keep in sync with `backend/config.py` SERVER_PORT / deployment docs.
  static const String baseUrl = 'https://messenger.example.com:2115';

  /// VLESS subscription URL for XHTTP Reality transport (RKN bypass).
  /// Override via --dart-define=VLESS_SUB_URL=... or paste in Settings.
  /// Kept empty by default to avoid leaking the secret link in public builds.
  static const String vlessSubscriptionUrl = String.fromEnvironment(
    'VLESS_SUB_URL',
    defaultValue: '',
  );

  // Prevent instantiation.
  const AppConfig._();
}
