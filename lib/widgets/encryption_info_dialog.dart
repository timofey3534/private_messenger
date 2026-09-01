import 'package:flutter/material.dart';
import '../services/theme_service.dart';

class EncryptionInfoDialog extends StatelessWidget {
  const EncryptionInfoDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Dialog(
      backgroundColor: ThemeService.transparent,
      child: TweenAnimationBuilder<double>(
        duration: const Duration(milliseconds: 400),
        tween: Tween(begin: 0.0, end: 1.0),
        builder: (context, value, child) {
          return Transform.scale(
            scale: value,
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: isDark ? ThemeService.backgroundDarkBottom : ThemeService.backgroundCard,
                borderRadius: BorderRadius.circular(25),
                boxShadow: [
                  BoxShadow(color: ThemeService.translucentBlack(0.2), blurRadius: 30, offset: const Offset(0, 15)),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary.withOpacity(0.9),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Icon(Icons.security, color: ThemeService.white, size: 24),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          'Гибридное шифрование',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: isDark ? ThemeService.white : ThemeService.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: Icon(Icons.close, color: isDark ? ThemeService.white60 : ThemeService.grey(500)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      _EncryptionInfoItem(
                        icon: Icons.vpn_key,
                        title: 'Обмен ключами RSA-2048',
                        description: 'Безопасная доставка ключей',
                      ),
                      _EncryptionInfoItem(
                        icon: Icons.lock,
                        title: 'Шифрование AES-256-GCM',
                        description: 'Быстрое шифрование сообщений',
                      ),
                      _EncryptionInfoItem(
                        icon: Icons.verified_user,
                        title: 'Сквозное шифрование',
                        description: 'Только вы и получатель видите сообщения',
                      ),
                      _EncryptionInfoItem(
                        icon: Icons.shield,
                        title: 'Прямая секретность (PFS)',
                        description: 'Каждое сообщение — свой уникальный ключ',
                      ),
                      _EncryptionInfoItem(
                        icon: Icons.refresh,
                        title: 'Эфемерные сессионные ключи',
                        description: 'Ключи удаляются после использования',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _EncryptionInfoItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;

  const _EncryptionInfoItem({
    required this.icon,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                    color: isDark ? ThemeService.white : ThemeService.textPrimary,
                  ),
                ),
                Text(
                  description,
                  style: TextStyle(
                    color: isDark ? ThemeService.white60 : ThemeService.grey(600),
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
} 