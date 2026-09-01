import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart' as http_io;
import 'package:flutter_vless/flutter_vless.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';

/// VLESS XHTTP Reality transport for RKN evasion.
///
/// Uses `flutter_vless` (Xray) in `proxyOnly` mode — no VPN permission needed.
/// When enabled, a local SOCKS5 proxy is started (default 127.0.0.1:10808)
/// and the app's REST (`http`) + WebSocket (`socket_io_client`) are routed
/// through it. The VLESS itself is fetched from the subscription link
/// (base64 `vless://` share link via `https://messenger.example.com:2096/...`).
///
/// Subscription update: `updateFromSubscription()` fetches the link, parses
/// via `FlutterVless.parseMany`, and stores the raw share link for `start()`.
///
/// This keeps the messenger's traffic inside the Reality XHTTP tunnel —
/// RKN sees only `TLS` to `www.mtv.fi` (SNI) with `XHTTP` over `443`,
/// not `WebSocket` to `:2115`.
class VlessService {
  static final VlessService _i = VlessService._internal();
  factory VlessService() => _i;
  VlessService._internal();

  static const _kEnabled = 'vless_enabled';
  static const _kSubUrl = 'vless_sub_url';
  static const _kShareLink = 'vless_share_link';
  static const _kSocksPort = 10808;

  final ValueNotifier<bool> isRunning = ValueNotifier(false);
  final ValueNotifier<bool> isEnabled = ValueNotifier(false);
  final ValueNotifier<String?> lastError = ValueNotifier(null);
  final ValueNotifier<String?> currentShareLink = ValueNotifier(null);
  final ValueNotifier<VlessStatus> status = ValueNotifier(VlessStatus());

  late final FlutterVless _vless = FlutterVless(
    onStatusChanged: (s) {
      status.value = s;
      isRunning.value = s.connectionState.name.toLowerCase() == 'connected';
    },
  );
  bool _initialized = false;

  /// Default subscription URL — override in Settings or via --dart-define
  /// The real link is secret, so we keep a placeholder and let the user paste it.
  String get defaultSubUrl => AppConfig.vlessSubscriptionUrl;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    isEnabled.value = prefs.getBool(_kEnabled) ?? false;
    final sub = prefs.getString(_kSubUrl) ?? defaultSubUrl;
    final share = prefs.getString(_kShareLink);
    currentShareLink.value = share;
    if (sub.isNotEmpty) {
      await prefs.setString(_kSubUrl, sub);
    }
    // Initialize Xray
    try {
      await _vless.initializeVless(
        notificationIconResourceType: 'mipmap',
        notificationIconResourceName: 'ic_launcher',
        providerBundleIdentifier: 'dev.private.messenger',
        groupIdentifier: 'group.dev.private.messenger',
      );
      _initialized = true;
    } catch (e) {
      if (kDebugMode) print('Vless init error: $e');
    }
  }

  Future<void> setEnabled(bool enabled) async {
    isEnabled.value = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEnabled, enabled);
    if (enabled) {
      await start();
    } else {
      await stop();
    }
  }

  Future<void> setSubscriptionUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSubUrl, url);
  }

  String? get subscriptionUrl {
    // Sync read not possible async, so we read from prefs via currentShareLink fallback?
    // Caller should use getSubscriptionUrl()
    return null;
  }

  Future<String> getSubscriptionUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kSubUrl) ?? defaultSubUrl;
  }

  /// Fetch subscription link (base64 `vless://...`) and store the share link.
  Future<bool> updateFromSubscription({String? subUrl}) async {
    try {
      final url = subUrl ?? await getSubscriptionUrl();
      if (url.isEmpty) {
        lastError.value = 'Subscription URL empty';
        return false;
      }
      final resp = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
      if (resp.statusCode != 200) {
        lastError.value = 'Sub fetch ${resp.statusCode}';
        return false;
      }
      final body = resp.body.trim();
      if (body.isEmpty) {
        lastError.value = 'Sub empty';
        return false;
      }
      String shareLink = body;
      if (!body.startsWith('vless://') && !body.startsWith('vmess://')) {
        try {
          final decoded = utf8.decode(base64Decode(body.trim()));
          if (decoded.startsWith('vless://') || decoded.startsWith('vmess://')) {
            shareLink = decoded.trim();
          }
        } catch (_) {}
      }
      // Validate via parse — try single first, then many
      final parsed = FlutterVless.parse(shareLink);
      if (parsed == null) {
        final many = FlutterVless.parseMany(body);
        if (many.isEmpty) {
          lastError.value = 'Parse failed';
          return false;
        }
        // Prefer the xhttp-messenger one if multiple
        final xhttp = many.where((p) => (p.shareLink ?? '').contains('xhttp')).toList();
        shareLink = (xhttp.isNotEmpty ? xhttp.first : many.first).shareLink ?? body;
      } else {
        // Ensure we store the normalized shareLink
        shareLink = parsed.shareLink ?? shareLink;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kShareLink, shareLink);
      currentShareLink.value = shareLink;
      lastError.value = null;
      return true;
    } catch (e) {
      lastError.value = 'Sub error: $e';
      return false;
    }
  }

  /// Start local SOCKS5 proxy via Xray. Call after updateFromSubscription or if share link already stored.
  Future<bool> start() async {
    try {
      if (!_initialized) {
        try {
          await _vless.initializeVless(
            notificationIconResourceType: 'mipmap',
            notificationIconResourceName: 'ic_launcher',
            providerBundleIdentifier: 'dev.private.messenger',
            groupIdentifier: 'group.dev.private.messenger',
          );
          _initialized = true;
        } catch (_) {}
      }
      String? share = currentShareLink.value;
      if (share == null || share.isEmpty) {
        final prefs = await SharedPreferences.getInstance();
        share = prefs.getString(_kShareLink);
      }
      if (share == null || share.isEmpty) {
        final ok = await updateFromSubscription();
        if (!ok) return false;
        final prefs = await SharedPreferences.getInstance();
        share = prefs.getString(_kShareLink);
        currentShareLink.value = share;
      }
      if (share == null || share.isEmpty) {
        lastError.value = 'No share link';
        return false;
      }
      if (isRunning.value) {
        try { await _vless.stopVless(); } catch (_) {}
      }
      final parsed = FlutterVless.parse(share);
      if (parsed == null) {
        lastError.value = 'Parse failed';
        return false;
      }
      // Use the generated Xray config — proxyOnly keeps it as local SOCKS without VPN tunnel
      await _vless.startVless(
        remark: parsed.remark,
        config: parsed.getFullConfiguration(),
        proxyOnly: true,
      );
      isRunning.value = true;
      lastError.value = null;
      installGlobalProxy();
      return true;
    } catch (e) {
      lastError.value = 'Start error: $e';
      isRunning.value = false;
      return false;
    }
  }

  Future<void> stop() async {
    try {
      await _vless.stopVless();
    } catch (_) {}
    isRunning.value = false;
    installGlobalProxy();
  }

  /// SOCKS5 proxy URL for http/WebSocket clients when enabled & running
  String get socksProxyUrl => 'socks5://127.0.0.1:$_kSocksPort';
  String get httpProxyUrl => 'http://127.0.0.1:$_kSocksPort';

  /// SOCKS5 HttpClient for http/WebSocket when VLESS is enabled
  http.Client createHttpClient() {
    if (!isEnabled.value || !isRunning.value) {
      return http.Client();
    }
    final httpClient = HttpClient();
    httpClient.findProxy = (uri) => 'PROXY 127.0.0.1:$_kSocksPort';
    httpClient.badCertificateCallback = (cert, host, port) => true;
    return http_io.IOClient(httpClient);
  }

  HttpClient createRawHttpClient() {
    final c = HttpClient();
    if (isEnabled.value && isRunning.value) {
      c.findProxy = (uri) => 'PROXY 127.0.0.1:$_kSocksPort';
      c.badCertificateCallback = (cert, host, port) => true;
    }
    return c;
  }

  /// Install global HttpOverrides so WebSocket (socket_io_client) also goes through SOCKS
  void installGlobalProxy() {
    if (isEnabled.value && isRunning.value) {
      HttpOverrides.global = _VlessProxyOverrides();
    } else {
      HttpOverrides.global = null;
    }
  }
}

class _VlessProxyOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.findProxy = (uri) => 'PROXY 127.0.0.1:10808';
    client.badCertificateCallback = (cert, host, port) => true;
    return client;
  }
}

  /// Cleans up Base64 decode helper (avoid import clash)
  List<int> base64Decode(String s) {
    // Handle url-safe and missing padding
    var norm = s.replaceAll('-', '+').replaceAll('_', '/');
    while (norm.length % 4 != 0) norm += '=';
    return base64.decode(norm);
  }
}
