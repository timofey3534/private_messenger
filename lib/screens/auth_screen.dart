import 'package:flutter/material.dart';
import '../services/theme_service.dart';
import '../services/preset_service.dart';
import '../services/crypto_service.dart';
import '../services/storage_service.dart';
import '../services/api_service.dart';
import '../theme/preset.dart';
import '../widgets/glass/glass_card.dart';
import 'unified_home_screen.dart';
import 'qr_scanner_screen.dart';
import 'account_management_screen.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _privateKeyController = TextEditingController();
  final _cryptoService = CryptoService();
  final _storageService = StorageService();
  final _apiService = ApiService();
  final _presetService = PresetService();

  bool _isLogin = true;
  bool _isLoading = false;
  bool _showPrivateKeyField = false;
  bool _showPassword = false;

  @override
  void initState() {
    super.initState();
    _clearCurrentAccountMarker();
  }

  Future<void> _clearCurrentAccountMarker() async {
    try { await StorageService().clearCurrentAccount(); } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<GlassPreset>(
      valueListenable: _presetService.current,
      builder: (context, preset, _) {
        final isWide = MediaQuery.of(context).size.width >= 700;
        return Scaffold(
          body: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [preset.backgroundTop, preset.backgroundBottom]),
            ),
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: isWide ? 32 : 20, vertical: 24),
                  child: isWide ? _buildWide(preset) : _buildNarrow(preset),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildWide(GlassPreset p) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 980),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Left branding
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 72, height: 72,
                    decoration: BoxDecoration(gradient: LinearGradient(colors: [p.primary, p.secondary]), borderRadius: BorderRadius.circular(20)),
                    child: const Icon(Icons.shield_rounded, color: Colors.white, size: 40),
                  ),
                  const SizedBox(height: 20),
                  Text('Private Messenger', style: TextStyle(color: p.textPrimary, fontSize: 32, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text('Сквозное шифрование\nRSA-2048 + AES-256-GCM', style: TextStyle(color: p.textPrimary.withOpacity(0.7), fontSize: 16, height: 1.4)),
                  const SizedBox(height: 24),
                  _feature(p, Icons.lock, 'E2E', 'Сервер не видит plaintext'),
                  _feature(p, Icons.blur_on, 'Liquid Glass', 'Пресеты + шаринг через чат'),
                  _feature(p, Icons.speed, '120Hz', 'Balanced / Performance / Beauty'),
                ],
              ),
            ),
          ),
          // Right form
          Expanded(child: _buildFormCard(p)),
        ],
      ),
    );
  }

  Widget _buildNarrow(GlassPreset p) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64, height: 64,
          decoration: BoxDecoration(gradient: LinearGradient(colors: [p.primary, p.secondary]), borderRadius: BorderRadius.circular(18)),
          child: const Icon(Icons.shield_rounded, color: Colors.white, size: 36),
        ),
        const SizedBox(height: 16),
        Text('Private Messenger', style: TextStyle(color: p.textPrimary, fontSize: 26, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('Secure E2E Chat', style: TextStyle(color: p.textPrimary.withOpacity(0.7), fontSize: 13)),
        const SizedBox(height: 24),
        _buildFormCard(p),
      ],
    );
  }

  Widget _feature(GlassPreset p, IconData icon, String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(children: [
        Container(width: 36, height: 36, decoration: BoxDecoration(color: p.surface.withOpacity(0.12), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white12)), child: Icon(icon, color: p.primary, size: 18)),
        const SizedBox(width: 12),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700, fontSize: 13)),
          Text(subtitle, style: TextStyle(color: p.textPrimary.withOpacity(0.6), fontSize: 11)),
        ]),
      ]),
    );
  }

  Widget _buildFormCard(GlassPreset p) {
    return GlassCard(
      blur: p.blur,
      radius: p.radius,
      opacity: 0.14,
      surface: Colors.white,
      borderColor: p.primary,
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildToggle(p),
          const SizedBox(height: 20),
          _buildField(_usernameController, 'Имя пользователя', Icons.person_outline, p),
          const SizedBox(height: 12),
          _buildField(_passwordController, 'Пароль', Icons.lock_outline, p, isPassword: !_showPassword, suffix: IconButton(icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility, color: p.primary), onPressed: () => setState(() => _showPassword = !_showPassword))),
          if (_showPrivateKeyField) ...[
            const SizedBox(height: 12),
            _buildField(_privateKeyController, 'Приватный ключ (опционально)', Icons.vpn_key_outlined, p, maxLines: 3, suffix: IconButton(icon: Icon(Icons.qr_code_scanner, color: p.primary), onPressed: _scanQRCode)),
            Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () async { final k = _privateKeyController.text.trim(); if (k.isEmpty) return _showError('Введите ключ'); await _storageService.storePrivateKey(k); _showSuccess('Ключ сохранён'); }, icon: Icon(Icons.save, color: p.primary, size: 18), label: Text('Сохранить ключ', style: TextStyle(color: p.primary)))),
          ],
          const SizedBox(height: 8),
          if (_isLogin) ...[
            TextButton.icon(onPressed: () => setState(() => _showPrivateKeyField = !_showPrivateKeyField), icon: Icon(_showPrivateKeyField ? Icons.keyboard_arrow_up : Icons.vpn_key, color: p.primary, size: 18), label: Text(_showPrivateKeyField ? 'Скрыть' : 'Импорт ключа', style: TextStyle(color: p.primary))),
            TextButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountManagementScreen())), icon: Icon(Icons.manage_accounts, color: p.primary, size: 18), label: Text('Аккаунты', style: TextStyle(color: p.primary))),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity, height: 48,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _handleAuth,
              style: ElevatedButton.styleFrom(backgroundColor: p.primary, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
              child: _isLoading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : Text(_isLogin ? 'Войти' : 'Зарегистрироваться', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToggle(GlassPreset p) {
    return Container(
      decoration: BoxDecoration(color: Colors.white.withOpacity(0.08), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Expanded(child: _toggleBtn('Вход', _isLogin, () => setState(() { _isLogin = true; _showPrivateKeyField = false; }), p)),
        Expanded(child: _toggleBtn('Регистрация', !_isLogin, () => setState(() { _isLogin = false; _showPrivateKeyField = false; }), p)),
      ]),
    );
  }

  Widget _toggleBtn(String label, bool active, VoidCallback onTap, GlassPreset p) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(color: active ? p.primary : Colors.transparent, borderRadius: BorderRadius.circular(12)),
        child: Text(label, textAlign: TextAlign.center, style: TextStyle(color: active ? Colors.white : p.textPrimary.withOpacity(0.7), fontWeight: FontWeight.w700, fontSize: 14)),
      ),
    );
  }

  Widget _buildField(TextEditingController controller, String label, IconData icon, GlassPreset p, {bool isPassword = false, int maxLines = 1, Widget? suffix}) {
    return TextField(
      controller: controller,
      obscureText: isPassword,
      maxLines: maxLines,
      style: TextStyle(color: p.textPrimary, fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: p.textPrimary.withOpacity(0.6), fontSize: 13),
        prefixIcon: Icon(icon, color: p.primary, size: 20),
        suffixIcon: suffix,
        filled: true,
        fillColor: Colors.white.withOpacity(0.06),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Colors.white.withOpacity(0.08))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.primary, width: 1.5)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
    );
  }

  // Keep original auth logic
  Future<void> _handleAuth() async {
    if (_usernameController.text.trim().isEmpty || _passwordController.text.trim().isEmpty) {
      _showError('Пожалуйста, заполните все поля'); return;
    }
    setState(() => _isLoading = true);
    try {
      if (_isLogin) await _login(); else await _register();
    } catch (e) { _showError('Ошибка: $e'); } finally { if (mounted) setState(() => _isLoading = false); }
  }

  Future<void> _login() async {
    if (_privateKeyController.text.trim().isNotEmpty) {
      try { await _storageService.storePrivateKey(_privateKeyController.text.trim()); _showSuccess('Private key imported'); } catch (e) { _showError('Invalid private key'); return; }
    }
    try {
      await _apiService.websocket.connect();
      int retries = 0;
      while (!_apiService.websocket.connected && retries < 10) { await Future.delayed(const Duration(milliseconds: 500)); retries++; }
      if (!_apiService.websocket.connected) throw Exception('Failed to connect');
      final result = await _apiService.websocket.login(_usernameController.text.trim(), _passwordController.text.trim());
      if (result['success']) {
        final username = _usernameController.text.trim();
        final password = _passwordController.text.trim();
        await _storageService.storeUsername(username);
        await _storageService.storeToken(result['token']);
        final storedPrivateKey = await _storageService.getPrivateKey();
        if (storedPrivateKey != null) await _storageService.saveAccount(username, result['token'], storedPrivateKey, password: password);
        if (storedPrivateKey == null) { _showError('No private key found. Please import or register.'); return; }
        if (!mounted) return;
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => UnifiedHomeScreen(username: username)));
      } else { _showError(result['message']); }
    } catch (e) { _showError('Login failed: $e'); }
  }

  Future<void> _register() async {
    try {
      _showSuccess('Generating keys...');
      final keyPair = await _cryptoService.generateRSAKeyPair();
      final publicKeyPem = _cryptoService.exportPublicKeyToPem(keyPair.publicKey);
      final privateKeyPem = _cryptoService.exportPrivateKeyToPem(keyPair.privateKey);
      await _storageService.storePrivateKey(privateKeyPem);
      final retrievedKey = await _storageService.getPrivateKey();
      if (retrievedKey == null) throw Exception('Private key was not saved');
      await _apiService.websocket.connect();
      int retries = 0;
      while (!_apiService.websocket.connected && retries < 10) { await Future.delayed(const Duration(milliseconds: 500)); retries++; }
      if (!_apiService.websocket.connected) throw Exception('Failed to connect');
      final result = await _apiService.websocket.register(_usernameController.text.trim(), _passwordController.text.trim(), publicKeyPem);
      if (result['success']) { if (mounted) setState(() => _isLogin = true); _showSuccess('Registration successful! Please login.'); } else { _showError(result['message']); }
    } catch (e) { _showError('Registration failed: $e'); }
  }

  Future<void> _scanQRCode() async {
    Navigator.push(context, MaterialPageRoute(builder: (_) => QRScannerScreen(onScanned: (s) => setState(() => _privateKeyController.text = s))));
  }

  void _showError(String message) { if (!mounted) return; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Row(children: [const Icon(Icons.error_outline, color: Colors.white), const SizedBox(width: 12), Expanded(child: Text(message))]), backgroundColor: const Color(0xFFEF4444), behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), margin: const EdgeInsets.all(16))); }
  void _showSuccess(String message) { if (!mounted) return; ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Row(children: [const Icon(Icons.check_circle_outline, color: Colors.white), const SizedBox(width: 12), Expanded(child: Text(message))]), backgroundColor: const Color(0xFF10B981), behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), margin: const EdgeInsets.all(16))); }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _privateKeyController.dispose();
    super.dispose();
  }
}
