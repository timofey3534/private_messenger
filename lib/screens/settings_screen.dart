import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/theme_service.dart';
import '../services/settings_service.dart';
import '../services/auth_lock_service.dart';
import '../services/storage_service.dart';
import '../services/crypto_service.dart';
import '../services/notification_service.dart';
import '../services/preset_service.dart';
import '../services/vless_service.dart';
import '../theme/preset.dart';
import '../widgets/themed_components.dart';
import '../widgets/glass/glass_card.dart';
import 'auth_screen.dart';
import 'preset_editor_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with TickerProviderStateMixin {
  final ThemeService _themeService = ThemeService();
  final SettingsService _settingsService = SettingsService();
  final AuthLockService _authLockService = AuthLockService();
  final StorageService _storageService = StorageService();
  final CryptoService _cryptoService = CryptoService();
  final NotificationService _notificationService = NotificationService();
  final PresetService _presetService = PresetService();
  final VlessService _vlessService = VlessService();
  
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    _initializeServices();
    _animationController.forward();
  }

  Future<void> _initializeServices() async {
    await _settingsService.load();
    await _authLockService.initialize();
    await _notificationService.initialize();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: Theme.of(context).brightness == Brightness.dark
                ? ThemeService.backgroundDarkGradient
                : ThemeService.backgroundLightGradient,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              ThemedScreenHeader(
                title: 'Настройки',
                subtitle: 'Персонализация и конфигурация',
              ),
              Expanded(
                child: ThemedScreenContent(
                  child: FadeTransition(
                    opacity: _fadeAnimation,
                    child: ListView(
                      children: [
                        _buildThemeSection(),
                        const SizedBox(height: 24),
                        _buildGlassSection(),
                        const SizedBox(height: 24),
                        _buildVlessSection(),
                        const SizedBox(height: 24),
                        _buildAppearanceSection(),
                        const SizedBox(height: 24),
                        _buildNotificationSection(),
                        const SizedBox(height: 24),
                        _buildPrivacySection(),
                        const SizedBox(height: 24),
                        _buildAboutSection(),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildThemeSection() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return _buildSection(
      title: 'Тема приложения',
      icon: Icons.palette_outlined,
      children: [
        // ── Base: light / dark ──────────────────────────────────────────────
        ThemedCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Основа',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? ThemeService.textDarkSecondary : ThemeService.textSecondary,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _baseModeButton(isDark: false, label: 'Светлая', icon: Icons.wb_sunny_rounded, selectedNow: !isDark)),
                    const SizedBox(width: 12),
                    Expanded(child: _baseModeButton(isDark: true,  label: 'Тёмная',  icon: Icons.nights_stay_rounded, selectedNow: isDark)),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        // ── Accent picker ───────────────────────────────────────────────────
        ThemedCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Цвет акцента',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? ThemeService.textDarkSecondary : ThemeService.textSecondary,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 14),
                ValueListenableBuilder<String>(
                  valueListenable: _themeService.colorPreset,
                  builder: (context, current, _) {
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: ThemeService.availableAccents.map((accent) {
                        final color = ThemeService.accentSwatches[accent]!;
                        final selected = current == accent;
                        return Tooltip(
                          message: ThemeService.accentNames[accent] ?? accent,
                          child: GestureDetector(
                            onTap: () async {
                              await _themeService.setColorPreset(accent);
                              if (mounted) setState(() {});
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: selected
                                      ? (isDark ? Colors.white : Colors.black)
                                      : Colors.transparent,
                                  width: 3,
                                ),
                                boxShadow: selected
                                    ? [BoxShadow(color: color.withOpacity(0.6), blurRadius: 10, spreadRadius: 1)]
                                    : [],
                              ),
                              child: selected
                                  ? Icon(Icons.check_rounded,
                                      color: _contrastFor(color), size: 20)
                                  : null,
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
                const SizedBox(height: 10),
                ValueListenableBuilder<String>(
                  valueListenable: _themeService.colorPreset,
                  builder: (_, accent, __) => Text(
                    ThemeService.accentNames[accent] ?? accent,
                    style: TextStyle(
                      fontSize: 13,
                      color: ThemeService.primaryColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _baseModeButton({required bool isDark, required String label, required IconData icon, required bool selectedNow}) {
    final accent = ThemeService.primaryColor;
    return GestureDetector(
      onTap: () async {
        await _themeService.setBaseMode(isDark);
        if (mounted) setState(() {});
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selectedNow ? accent : accent.withOpacity(0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selectedNow ? accent : accent.withOpacity(0.2),
            width: 1.5,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: selectedNow ? Colors.white : accent, size: 26),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                color: selectedNow ? Colors.white : accent,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _contrastFor(Color bg) {
    return bg.computeLuminance() > 0.4 ? Colors.black : Colors.white;
  }

  Widget _buildGlassSection() {
    return _buildSection(
      title: 'Liquid Glass',
      icon: Icons.blur_on_rounded,
      children: [
        ValueListenableBuilder<GlassPreset>(
          valueListenable: _presetService.current,
          builder: (context, current, _) {
            return ThemedCard(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Container(width: 40, height: 40, decoration: BoxDecoration(gradient: LinearGradient(colors: [current.primary, current.secondary]), shape: BoxShape.circle)),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(current.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                        Text('by ${current.author} • blur ${current.blur.toInt()} • ${current.brightness == Brightness.dark ? 'dark' : 'light'}', style: TextStyle(color: current.textPrimary.withOpacity(0.7), fontSize: 12)),
                      ])),
                      IconButton(icon: const Icon(Icons.edit), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PresetEditorScreen(initial: current)))),
                    ]),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 90,
                      child: ValueListenableBuilder<List<GlassPreset>>(
                        valueListenable: _presetService.customs,
                        builder: (context, customs, _) {
                          final all = _presetService.allPresets;
                          return ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: all.length + 1,
                            separatorBuilder: (_, __) => const SizedBox(width: 10),
                            itemBuilder: (context, i) {
                              if (i == all.length) {
                                // Create new preset card
                                return GestureDetector(
                                  onTap: () async {
                                    final newPreset = current.copyWith(id: 'custom_${DateTime.now().millisecondsSinceEpoch}', name: 'Мой пресет ${customs.length + 1}');
                                    await Navigator.push(context, MaterialPageRoute(builder: (_) => PresetEditorScreen(initial: newPreset)));
                                  },
                                  child: Container(
                                    width: 110,
                                    decoration: BoxDecoration(
                                      color: Colors.grey[200],
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: Colors.grey[400]!, width: 1, style: BorderStyle.solid),
                                    ),
                                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                      Container(width: 32, height: 32, decoration: BoxDecoration(color: Colors.grey[400], shape: BoxShape.circle), child: const Icon(Icons.add, color: Colors.white, size: 18)),
                                      const SizedBox(height: 6),
                                      const Text('Создать', style: TextStyle(color: Colors.black87, fontSize: 11, fontWeight: FontWeight.w600)),
                                    ]),
                                  ),
                                );
                              }
                              final p = all[i];
                              final selected = p.id == current.id;
                              return GestureDetector(
                                onTap: () async => await _presetService.setCurrent(p),
                                onLongPress: () async {
                                  if (p.id.startsWith('custom_')) {
                                    final del = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('Удалить пресет?'), content: Text('Удалить "${p.name}"?'), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить', style: TextStyle(color: Colors.red)))]));
                                    if (del == true) await _presetService.deleteCustom(p.id);
                                  }
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  width: 110,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(colors: [p.backgroundTop, p.backgroundBottom], begin: Alignment.topLeft, end: Alignment.bottomRight),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: selected ? p.primary : Colors.transparent, width: 2),
                                  ),
                                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                    Container(width: 32, height: 32, decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle)),
                                    const SizedBox(height: 6),
                                    Text(p.name, style: TextStyle(color: p.textPrimary, fontSize: 11, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
                                  ]),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    ValueListenableBuilder<String>(
                      valueListenable: _presetService.perfMode,
                      builder: (context, perf, _) => Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text('Режим:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                          ...['balanced', 'performance', 'beauty', 'high'].map((m) => ChoiceChip(
                                label: Text(m, style: const TextStyle(fontSize: 11)),
                                selected: perf == m,
                                onSelected: (_) => _presetService.setPerf(m),
                              )),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildVlessSection() {
    return _buildSection(
      title: 'Антицензура (VLESS)',
      icon: Icons.shield_outlined,
      children: [
        ThemedCard(
          child: Column(
            children: [
              ValueListenableBuilder<bool>(
                valueListenable: _vlessService.isEnabled,
                builder: (context, enabled, _) => SwitchListTile.adaptive(
                  secondary: Icon(Icons.vpn_lock, color: ThemeService.primaryColor),
                  title: const Text('VLESS XHTTP Reality'),
                  subtitle: Text(enabled ? 'Трафик через Reality (messenger.example.com:443)' : 'Отключено — прямой коннект к 2115'),
                  value: enabled,
                  onChanged: (v) async {
                    if (v) {
                      final ok = await _vlessService.updateFromSubscription();
                      if (!ok && mounted) _showSnackbar(_vlessService.lastError.value ?? 'Не удалось обновить подписку');
                    }
                    await _vlessService.setEnabled(v);
                    if (mounted) setState(() {});
                  },
                ),
              ),
              const Divider(height: 1),
              ValueListenableBuilder<String?>(
                valueListenable: _vlessService.lastError,
                builder: (context, err, _) => err == null ? const SizedBox.shrink() : ListTile(
                  leading: Icon(Icons.error_outline, color: ThemeService.errorColor),
                  title: Text(err, style: TextStyle(color: ThemeService.errorColor, fontSize: 12)),
                  dense: true,
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: _vlessService.isRunning,
                builder: (context, running, _) => ListTile(
                  leading: Icon(running ? Icons.check_circle : Icons.hourglass_empty, color: running ? ThemeService.statusOnline : Colors.grey),
                  title: Text(running ? 'Прокси 127.0.0.1:10808 активен' : 'Прокси не запущен'),
                  subtitle: ValueListenableBuilder<String?>(
                    valueListenable: _vlessService.currentShareLink,
                    builder: (context, link, _) => Text(link == null ? 'Нет конфига' : '${link.substring(0, 24)}...', style: const TextStyle(fontSize: 11)),
                  ),
                  trailing: IconButton(icon: const Icon(Icons.refresh), onPressed: () async {
                    final ok = await _vlessService.updateFromSubscription();
                    if (mounted) _showSnackbar(ok ? 'Подписка обновлена' : (_vlessService.lastError.value ?? 'Ошибка'));
                    if (ok && _vlessService.isEnabled.value) await _vlessService.start();
                    if (mounted) setState(() {});
                  }),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.link, color: ThemeService.primaryColor),
                title: const Text('Ссылка подписки'),
                subtitle: FutureBuilder<String>(
                  future: _vlessService.getSubscriptionUrl(),
                  builder: (context, snap) => Text(snap.data ?? '', style: const TextStyle(fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                trailing: const Icon(Icons.edit),
                onTap: () async {
                  final ctrl = TextEditingController(text: await _vlessService.getSubscriptionUrl());
                  if (!mounted) return;
                  final newUrl = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
                    title: const Text('Ссылка подписки'),
                    content: TextField(controller: ctrl, decoration: const InputDecoration(hintText: 'https://.../sub/...'), maxLines: 3),
                    actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')), TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Сохранить'))],
                  ));
                  if (newUrl != null && newUrl.isNotEmpty) {
                    await _vlessService.setSubscriptionUrl(newUrl);
                    await _vlessService.updateFromSubscription(subUrl: newUrl);
                    if (mounted) setState(() {});
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAppearanceSection() {
    return _buildSection(
      title: 'Внешний вид',
      icon: Icons.design_services_outlined,
      children: [
        ThemedCard(
          child: Column(
            children: [
              ValueListenableBuilder<double>(
                valueListenable: _settingsService.fontSize,
                builder: (context, fontSize, child) {
                  return ListTile(
                    leading: Icon(Icons.text_fields, color: ThemeService.primaryColor),
                    title: const Text('Размер шрифта'),
                    subtitle: Text(_settingsService.getFontSizeName(fontSize)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _showFontSizeDialog,
                  );
                },
              ),
              const Divider(height: 1),
              ValueListenableBuilder<bool>(
                valueListenable: _settingsService.animationsEnabled,
                builder: (context, animationsEnabled, child) {
                  return SwitchListTile.adaptive(
                    secondary: Icon(Icons.animation, color: ThemeService.primaryColor),
                    title: const Text('Анимации'),
                    subtitle: Text(animationsEnabled ? 'Включены' : 'Отключены'),
                    value: animationsEnabled,
                    onChanged: (value) async {
                      await _settingsService.setAnimationsEnabled(value);
                      _showSnackbar(value ? 'Анимации включены' : 'Анимации отключены');
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNotificationSection() {
    return _buildSection(
      title: 'Уведомления',
      icon: Icons.notifications_outlined,
      children: [
        ThemedCard(
          child: Column(
            children: [
              ValueListenableBuilder<bool>(
                valueListenable: _settingsService.notificationsEnabled,
                builder: (context, notificationsEnabled, child) {
                  return SwitchListTile.adaptive(
                    secondary: Icon(Icons.notifications_active, color: ThemeService.primaryColor),
                    title: const Text('Push-уведомления'),
                    subtitle: const Text('Получать уведомления о новых сообщениях'),
                    value: notificationsEnabled,
                    onChanged: (value) async {
                      await _settingsService.setNotificationsEnabled(value);
                      if (value) {
                        // Test notification
                        await _notificationService.showSystemNotification(
                          id: DateTime.now().millisecondsSinceEpoch,
                          title: 'Уведомления включены',
                          body: 'Вы будете получать уведомления о новых сообщениях',
                        );
                      }
                      _showSnackbar(value ? 'Уведомления включены' : 'Уведомления отключены');
                    },
                  );
                },
              ),
              const Divider(height: 1),
              ValueListenableBuilder<bool>(
                valueListenable: _settingsService.vibrationsEnabled,
                builder: (context, vibrationsEnabled, child) {
                  return SwitchListTile.adaptive(
                    secondary: Icon(Icons.vibration, color: ThemeService.primaryColor),
                    title: const Text('Вибрация'),
                    subtitle: const Text('Вибрировать при получении сообщений'),
                    value: vibrationsEnabled,
                    onChanged: (value) async {
                      await _settingsService.setVibrationsEnabled(value);
                      _showSnackbar(value ? 'Вибрация включена' : 'Вибрация отключена');
                    },
                  );
                },
              ),
              const Divider(height: 1),
              ValueListenableBuilder<bool>(
                valueListenable: _settingsService.soundEnabled,
                builder: (context, soundEnabled, child) {
                  return SwitchListTile.adaptive(
                    secondary: Icon(Icons.volume_up, color: ThemeService.primaryColor),
                    title: const Text('Звуковые уведомления'),
                    subtitle: const Text('Проигрывать звук при получении сообщений'),
                    value: soundEnabled,
                    onChanged: (value) async {
                      await _settingsService.setSoundEnabled(value);
                      _showSnackbar(value ? 'Звук включён' : 'Звук отключён');
                    },
                  );
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.settings, color: ThemeService.primaryColor),
                title: const Text('Настройки системы'),
                subtitle: const Text('Открыть настройки уведомлений в системе'),
                trailing: const Icon(Icons.open_in_new),
                onTap: () async {
                  await _notificationService.openNotificationSettings();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPrivacySection() {
    return _buildSection(
      title: 'Приватность и безопасность',
      icon: Icons.security_outlined,
      children: [
        ThemedCard(
          child: Column(
            children: [
              ValueListenableBuilder<bool>(
                valueListenable: _authLockService.isLocked,
                builder: (context, isLocked, child) {
                  return FutureBuilder<bool>(
                    future: _authLockService.isAppLockEnabled(),
                    builder: (context, snapshot) {
                      final isEnabled = snapshot.data ?? false;
                      return ListTile(
                        leading: Icon(Icons.lock_outline, color: ThemeService.primaryColor),
                        title: const Text('Блокировка приложения'),
                        subtitle: Text(isEnabled ? 'Включена' : 'Отключена'),
                        trailing: Switch.adaptive(
                          value: isEnabled,
                          onChanged: _handleAppLockToggle,
                        ),
                      );
                    },
                  );
                },
              ),
              ValueListenableBuilder<bool>(
                valueListenable: _authLockService.biometricsAvailable,
                builder: (context, biometricsAvailable, child) {
                  if (!biometricsAvailable) return const SizedBox.shrink();
                  
                  return Column(
                    children: [
                      const Divider(height: 1),
                      FutureBuilder<bool>(
                        future: _authLockService.isBiometricsEnabled(),
                        builder: (context, snapshot) {
                          final isEnabled = snapshot.data ?? false;
                          return ListTile(
                            leading: Icon(Icons.fingerprint, color: ThemeService.primaryColor),
                            title: const Text('Биометрическая аутентификация'),
                            subtitle: const Text('Использовать отпечаток пальца или Face ID'),
                            trailing: Switch.adaptive(
                              value: isEnabled,
                              onChanged: _handleBiometricsToggle,
                            ),
                          );
                        },
                      ),
                    ],
                  );
                },
              ),
              const Divider(height: 1),
              ValueListenableBuilder<bool>(
                valueListenable: _settingsService.hidePreview,
                builder: (context, hidePreview, child) {
                  return SwitchListTile.adaptive(
                    secondary: Icon(Icons.visibility_off, color: ThemeService.primaryColor),
                    title: const Text('Скрытие превью'),
                    subtitle: const Text('Не показывать содержимое в уведомлениях'),
                    value: hidePreview,
                    onChanged: (value) async {
                      await _settingsService.setHidePreview(value);
                      _showSnackbar(value ? 'Превью скрыто' : 'Превью показывается');
                    },
                  );
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.vpn_key_outlined, color: ThemeService.primaryColor),
                title: const Text('Экспорт приватного ключа'),
                subtitle: const Text('Сделать резервную копию ключа шифрования'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _showExportPrivateKeyDialog,
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.file_upload_outlined, color: ThemeService.primaryColor),
                title: const Text('Импорт приватного ключа'),
                subtitle: const Text('Восстановить ключ из резервной копии'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _showImportPrivateKeyDialog,
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.delete_sweep, color: ThemeService.errorColor),
                title: const Text('Очистить данные'),
                subtitle: const Text('Удалить все локальные данные'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _showClearDataDialog,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showExportPrivateKeyDialog() async {
    final privateKey = await _storageService.getPrivateKey();
    if (!mounted) return;

    if (privateKey == null || privateKey.isEmpty) {
      _showSnackbar('Приватный ключ не найден');
      return;
    }

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: ThemeService.warningColor),
            const SizedBox(width: 8),
            const Text('Экспорт ключа'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Никому не передавайте приватный ключ. Тот, кто им владеет, сможет расшифровать все ваши сообщения.',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.withOpacity(0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.withOpacity(0.3)),
              ),
              child: SelectableText(
                privateKey,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Закрыть'),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('Копировать'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: privateKey));
              if (!mounted) return;
              Navigator.pop(ctx);
              _showSnackbar('Приватный ключ скопирован в буфер обмена');
            },
          ),
        ],
      ),
    );
  }

  Future<void> _showImportPrivateKeyDialog() async {
    final ctrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: ThemeService.warningColor),
            const SizedBox(width: 8),
            const Text('Импорт ключа'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Вставьте PEM-ключ целиком, включая строки BEGIN/END PRIVATE KEY.',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              maxLines: 8,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
              decoration: InputDecoration(
                hintText: '-----BEGIN PRIVATE KEY-----\n...',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                contentPadding: const EdgeInsets.all(12),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () async {
              final pem = ctrl.text.trim();
              if (pem.isEmpty) return;
              // Validate key before saving
              final key = _cryptoService.importPrivateKeyFromPem(pem);
              if (key == null) {
                _showSnackbar('Неверный формат ключа');
                return;
              }
              await _storageService.storePrivateKey(pem);
              if (!mounted) return;
              Navigator.pop(ctx);
              _showSnackbar('Приватный ключ импортирован');
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
  }

  Widget _buildAboutSection() {
    return _buildSection(
      title: 'О приложении',
      icon: Icons.info_outline,
      children: [
        ThemedCard(
          child: Column(
			children: [
              ListTile(
                leading: Icon(Icons.apps, color: ThemeService.primaryColor),
                title: const Text('Private Messenger'),
                subtitle: const Text('Версия 1.0.1'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.security, color: ThemeService.primaryColor),
                title: const Text('Шифрование'),
                subtitle: const Text('RSA-2048 + AES-256-GCM'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.code, color: ThemeService.primaryColor),
                title: const Text('Лицензия'),
                subtitle: const Text('Open Source'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showSnackbar('Лицензия: MIT'),
              ),
            ],
          ),
        ),
			],
		);
	}

  Widget _buildSection({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 12),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: Theme.of(context).brightness == Brightness.dark
                    ? ThemeService.textDarkSecondary
                    : ThemeService.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? ThemeService.textDarkPrimary
                      : ThemeService.textPrimary,
                ),
              ),
            ],
          ),
        ),
        ...children,
      ],
    );
  }

  // _showThemeSelector removed — theme is now inline in _buildThemeSection.

  void _showThemeSelector_UNUSED() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.7,
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(30),
            topRight: Radius.circular(30),
          ),
        ),
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Icon(Icons.palette, color: ThemeService.primaryColor),
                  const SizedBox(width: 12),
                  const Text(
                    'Выберите тему',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.all(20),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  childAspectRatio: 1.2,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                ),
                itemCount: ThemeService.availablePresets.length,
                itemBuilder: (context, index) {
                  final preset = ThemeService.availablePresets[index];
                  final isSelected = _themeService.colorPreset.value == preset;
                  
                  return GestureDetector(
                    onTap: () {
                      _themeService.setColorPreset(preset);
                      Navigator.pop(context);
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: isSelected
                            ? Border.all(color: ThemeService.primaryColor, width: 3)
                            : null,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(17),
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: _getPresetColors(preset),
                            ),
                          ),
                          child: Stack(
                            children: [
                              Positioned.fill(
			child: Container(
				decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.transparent,
                                        Colors.black.withOpacity(0.3),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: 12,
                                left: 12,
                                right: 12,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
					children: [
                                    Text(
                                      _getThemeDisplayName(preset),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    if (isSelected)
                                      Container(
                                        margin: const EdgeInsets.only(top: 4),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withOpacity(0.2),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: const Text(
                                          'Активна',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (isSelected)
                                const Positioned(
                                  top: 8,
                                  right: 8,
                                  child: Icon(
                                    Icons.check_circle,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
					],
				),
			),
		);
  }

  List<Color> _getPresetColors(String preset) {
    switch (preset) {
      case 'light':
        return [const Color(0xFF2563EB), const Color(0xFF1D4ED8)];
      case 'cream':
        return [const Color(0xFF92400E), const Color(0xFF78350F)];
      case 'aurora':
        return [const Color(0xFF64B5F6), const Color(0xFF1976D2)];
      case 'ocean':
        return [const Color(0xFF00ACC1), const Color(0xFF00838F)];
      case 'sunset':
        return [const Color(0xFFFF7043), const Color(0xFFD84315)];
      case 'forest':
        return [const Color(0xFF66BB6A), const Color(0xFF388E3C)];
      case 'purple_haze':
        return [const Color(0xFF9C27B0), const Color(0xFF6A1B9A)];
      case 'cosmic':
        return [const Color(0xFF5C6BC0), const Color(0xFF3949AB)];
      case 'cherry_blossom':
        return [const Color(0xFFE91E63), const Color(0xFFC2185B)];
      case 'midnight':
        return [const Color(0xFF1976D2), const Color(0xFF0D47A1)];
      case 'golden_hour':
        return [const Color(0xFFFFB300), const Color(0xFFFF8F00)];
      case 'mint_fresh':
        return [const Color(0xFF4DB6AC), const Color(0xFF00695C)];
      case 'rose_gold':
        return [const Color(0xFFAD7A99), const Color(0xFF8E4A73)];
      case 'cyberpunk':
        return [const Color(0xFF00E676), const Color(0xFF00C853)];
      default:
        return [const Color(0xFF2563EB), const Color(0xFF1D4ED8)];
    }
  }

  String _getThemeDisplayName(String preset) {
    switch (preset) {
      case 'light':
        return 'Светлая';
      case 'cream':
        return 'Кремовая';
      case 'aurora':
        return 'Северное сияние';
      case 'ocean':
        return 'Океанские глубины';
      case 'sunset':
        return 'Тропический закат';
      case 'forest':
        return 'Изумрудный лес';
      case 'purple_haze':
        return 'Фиолетовая дымка';
      case 'cosmic':
        return 'Космическая пыль';
      case 'cherry_blossom':
        return 'Цветение сакуры';
      case 'midnight':
        return 'Полночь';
      case 'golden_hour':
        return 'Золотой час';
      case 'mint_fresh':
        return 'Мятная свежесть';
      case 'rose_gold':
        return 'Розовое золото';
      case 'cyberpunk':
        return 'Киберпанк';
      default:
        return 'Неизвестная тема';
    }
  }

  void _showClearDataDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
							children: [
            Icon(Icons.warning, color: ThemeService.errorColor),
            const SizedBox(width: 12),
            const Text('Очистить данные'),
          ],
        ),
        content: const Text(
          'Это действие удалит все локальные данные, включая сообщения, настройки и ключи шифрования. Данные нельзя будет восстановить.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          ThemedButton(
            text: 'Очистить',
            backgroundColor: ThemeService.errorColor,
            width: 120,
            onPressed: () {
              Navigator.pop(context);
              _showSnackbar('Очистка данных скоро появится');
            },
          ),
        ],
      ),
    );
  }

  void _showSnackbar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
		);
	}

  void _showFontSizeDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Размер шрифта'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: SettingsService.availableFontSizes.map((size) {
            final index = SettingsService.availableFontSizes.indexOf(size);
            final name = SettingsService.fontSizeNames[index];
            return ValueListenableBuilder<double>(
              valueListenable: _settingsService.fontSize,
              builder: (context, currentSize, child) {
                return RadioListTile<double>(
                  title: Text(name, style: TextStyle(fontSize: 16 * size)),
                  value: size,
                  groupValue: currentSize,
                  onChanged: (value) async {
                    if (value != null) {
                      await _settingsService.setFontSize(value);
                      Navigator.pop(context);
                      _showSnackbar('Размер шрифта изменён на $name');
                    }
                  },
                );
              },
            );
          }).toList(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleAppLockToggle(bool value) async {
    if (value) {
      // Show biometrics option if available
      if (_authLockService.biometricsAvailable.value) {
        _showAppLockSetupDialog();
      } else {
        final success = await _authLockService.enableAppLock();
        if (success) {
          _showSnackbar('Блокировка приложения включена');
          setState(() {});
        } else {
          _showSnackbar('Не удалось включить блокировку');
        }
      }
    } else {
      final success = await _authLockService.disableAppLock();
      if (success) {
        _showSnackbar('Блокировка приложения отключена');
        setState(() {});
      } else {
        _showSnackbar('Не удалось отключить блокировку');
      }
    }
  }

  void _showAppLockSetupDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Настройка блокировки'),
        content: const Text('Хотите использовать биометрическую аутентификацию?'),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              final success = await _authLockService.enableAppLock(enableBiometrics: false);
              if (success) {
                _showSnackbar('Блокировка приложения включена');
                setState(() {});
              }
            },
            child: const Text('Только PIN'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              final success = await _authLockService.enableAppLock(enableBiometrics: true);
              if (success) {
                _showSnackbar('Блокировка приложения включена с биометрией');
                setState(() {});
              }
            },
            child: const Text('Биометрия'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleBiometricsToggle(bool value) async {
    final isAppLockEnabled = await _authLockService.isAppLockEnabled();
    if (!isAppLockEnabled) {
      _showSnackbar('Сначала включите блокировку приложения');
      return;
    }

    if (value) {
      final success = await _authLockService.enableAppLock(enableBiometrics: true);
      if (success) {
        _showSnackbar('Биометрическая аутентификация включена');
        setState(() {});
      }
    } else {
      final success = await _authLockService.enableAppLock(enableBiometrics: false);
      if (success) {
        _showSnackbar('Биометрическая аутентификация отключена');
        setState(() {});
      }
    }
  }
}


