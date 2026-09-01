import 'package:flutter/material.dart';
import '../services/theme_service.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';
import 'package:qr_flutter/qr_flutter.dart';

class ProfileManagerScreen extends StatefulWidget {
  const ProfileManagerScreen({super.key});

  @override
  State<ProfileManagerScreen> createState() => _ProfileManagerScreenState();
}

class _ProfileManagerScreenState extends State<ProfileManagerScreen> {
  final ApiService _api = ApiService();
  final StorageService _storage = StorageService();
  String? _token;
  final _bioCtrl = TextEditingController();
  bool _shareCreatedAt = true;
  bool _shareLastSeen = true;
  bool _shareBio = true;
  bool _publicBio = false;
  bool _loading = true;
  bool _saving = false;
  String? _privateKey;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    _token = await _storage.getToken();
    if (_token == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final prof = await _api.getProfile(_token!);
    _privateKey = await _storage.getPrivateKey();
    if (!mounted) return;
    setState(() {
      _bioCtrl.text = prof?['bio'] ?? '';
      final p = (prof?['privacy'] as Map?)?.cast<String, dynamic>() ?? {};
      _shareCreatedAt = p['share_created_at'] ?? true;
      _shareLastSeen  = p['share_last_seen']  ?? true;
      _shareBio       = p['share_bio']         ?? true;
      _publicBio      = p['public_bio']        ?? false;
      _loading = false;
    });
  }

  Future<void> _save() async {
    if (_token == null) return;
    setState(() => _saving = true);
    final ok = await _api.updateProfile(_token!,
      bio: _bioCtrl.text.trim(),
      privacy: {
        'share_created_at': _shareCreatedAt,
        'share_last_seen':  _shareLastSeen,
        'share_bio':        _shareBio,
        'public_bio':       _publicBio,
      },
    );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? 'Сохранено' : 'Ошибка сохранения')),
    );
  }

  void _showQr() {
    if (_privateKey == null || _privateKey!.isEmpty) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('QR приватного ключа'),
        content: SizedBox(
          width: 260, height: 260,
          child: Center(
            child: QrImageView(
              data: _privateKey!,
              version: QrVersions.auto,
              size: 240,
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Закрыть')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1C1C1E) : const Color(0xFFF2F2F7);
    final cardBg = isDark ? const Color(0xFF2C2C2E) : Colors.white;
    final labelColor = isDark ? ThemeService.textDarkSecondary : ThemeService.textSecondary;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        title: const Text('Редактировать профиль',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
        actions: [
          if (_saving)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else
            TextButton(
              onPressed: _save,
              child: Text('Сохранить',
                  style: TextStyle(color: ThemeService.primaryColor, fontWeight: FontWeight.w600)),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // ── Bio ───────────────────────────────────────────────────────
                _sectionLabel('О себе', labelColor),
                _card(
                  cardBg,
                  child: TextField(
                    controller: _bioCtrl,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: 'Расскажите о себе...',
                      hintStyle: TextStyle(color: labelColor),
                      border: InputBorder.none,
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // ── Privacy ───────────────────────────────────────────────────
                _sectionLabel('Приватность', labelColor),
                _card(
                  cardBg,
                  child: Column(
                    children: [
                      _switchTile(
                        label: 'Показывать дату регистрации',
                        value: _shareCreatedAt,
                        onChanged: (v) => setState(() => _shareCreatedAt = v),
                        cardBg: cardBg,
                      ),
                      _divider(isDark),
                      _switchTile(
                        label: 'Показывать время последнего входа',
                        value: _shareLastSeen,
                        onChanged: (v) => setState(() => _shareLastSeen = v),
                        cardBg: cardBg,
                      ),
                      _divider(isDark),
                      _switchTile(
                        label: 'Показывать описание друзьям',
                        value: _shareBio,
                        onChanged: (v) => setState(() => _shareBio = v),
                        cardBg: cardBg,
                      ),
                      _divider(isDark),
                      _switchTile(
                        label: 'Публичное описание',
                        subtitle: 'Видно всем пользователям',
                        value: _publicBio,
                        onChanged: (v) => setState(() => _publicBio = v),
                        cardBg: cardBg,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // ── Key ───────────────────────────────────────────────────────
                if (_privateKey != null && _privateKey!.isNotEmpty) ...[
                  _sectionLabel('Безопасность', labelColor),
                  _card(
                    cardBg,
                    child: ListTile(
                      leading: Icon(Icons.qr_code_2, color: ThemeService.primaryColor),
                      title: const Text('Показать QR приватного ключа',
                          style: TextStyle(fontWeight: FontWeight.w500)),
                      subtitle: Text('Сканируйте для переноса на другое устройство',
                          style: TextStyle(fontSize: 12, color: labelColor)),
                      trailing: Icon(Icons.chevron_right, color: labelColor),
                      onTap: _showQr,
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ],
            ),
    );
  }

  Widget _sectionLabel(String text, Color color) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 6),
    child: Text(text.toUpperCase(),
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
            color: color, letterSpacing: 0.6)),
  );

  Widget _card(Color bg, {required Widget child}) => Container(
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );

  Widget _divider(bool isDark) => Divider(
    height: 1, indent: 16, endIndent: 0,
    color: isDark ? Colors.white10 : Colors.black12,
  );

  Widget _switchTile({
    required String label,
    String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    required Color cardBg,
  }) {
    return SwitchListTile.adaptive(
      title: Text(label, style: const TextStyle(fontSize: 15)),
      subtitle: subtitle != null
          ? Text(subtitle, style: TextStyle(fontSize: 12, color: ThemeService.textSecondary))
          : null,
      value: value,
      onChanged: onChanged,
      activeColor: ThemeService.primaryColor,
    );
  }
}
