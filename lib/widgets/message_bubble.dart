import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/theme_service.dart';

class MessageBubble extends StatelessWidget {
  final bool isMe;
  final String text;
  final String? authorName;
  final String? timestampText;
  final Map<String, dynamic>? reactions;
  final Function(String emoji)? onReactionTap;
  final String? messageStatus;
  final int? messageId;

  // Action callbacks
  final VoidCallback? onAddReaction; // opens emoji picker
  final VoidCallback? onReply;
  final VoidCallback? onForward;
  final VoidCallback? onDelete;
  final bool canDelete;

  // Reply preview (resolved by parent)
  final Map<String, dynamic>? replyTo; // {'sender': String, 'text': String}

  // Legacy — kept for compat, ignored in new design
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool showAddReactionButton;

  const MessageBubble({
    super.key,
    required this.isMe,
    required this.text,
    this.authorName,
    this.timestampText,
    this.reactions,
    this.onReactionTap,
    this.messageStatus,
    this.messageId,
    this.onAddReaction,
    this.onReply,
    this.onForward,
    this.onDelete,
    this.canDelete = false,
    this.replyTo,
    // legacy
    this.onTap,
    this.onLongPress,
    this.showAddReactionButton = false,
  });

  void _showActionSheet(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _MessageActionSheet(
        isDark: isDark,
        onReact: onAddReaction,
        onReply: onReply,
        onForward: onForward,
        onCopy: () => Clipboard.setData(ClipboardData(text: text)),
        onDelete: canDelete ? onDelete : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final maxWidth = MediaQuery.of(context).size.width * 0.78;

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: GestureDetector(
        onLongPress: () => _showActionSheet(context),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                gradient: isMe
                    ? LinearGradient(colors: ThemeService.primaryGradient)
                    : LinearGradient(colors: [
                        isDark ? ThemeService.backgroundCardDark : ThemeService.grey(100),
                        isDark ? ThemeService.backgroundCardDark.withOpacity(0.8) : ThemeService.white,
                      ]),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(20),
                  topRight: const Radius.circular(20),
                  bottomLeft: Radius.circular(isMe ? 20 : 6),
                  bottomRight: Radius.circular(isMe ? 6 : 20),
                ),
                boxShadow: [
                  BoxShadow(
                    color: isMe
                        ? ThemeService.translucentPrimary(0.25)
                        : isDark
                            ? ThemeService.translucentBlack(0.3)
                            : ThemeService.translucentBlack(0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Author label (groups)
                  if (!isMe && authorName != null && authorName!.isNotEmpty) ...[
                    Text(
                      authorName!,
                      style: TextStyle(
                        color: isDark ? ThemeService.accentColor : ThemeService.primaryColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],

                  // Reply preview
                  if (replyTo != null) ...[
                    _buildReplyPreview(context, isDark),
                    const SizedBox(height: 6),
                  ],

                  // Message text
                  Text(
                    text,
                    style: TextStyle(
                      color: isMe
                          ? Colors.white
                          : isDark ? ThemeService.textDarkPrimary : ThemeService.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      height: 1.4,
                    ),
                  ),

                  // Reactions
                  if (reactions != null && reactions!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _buildReactionsBar(context, isDark),
                  ],

                  const SizedBox(height: 6),

                  // Footer: time + status + react button
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.lock,
                        size: 11,
                        color: isMe ? ThemeService.white70 : (isDark ? ThemeService.textDarkSecondary : ThemeService.grey(500)),
                      ),
                      const SizedBox(width: 3),
                      if (timestampText != null)
                        Text(
                          timestampText!,
                          style: TextStyle(
                            color: isMe ? ThemeService.white70 : (isDark ? ThemeService.textDarkSecondary : ThemeService.grey(500)),
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      if (isMe && messageStatus != null) ...[
                        const SizedBox(width: 4),
                        _buildStatusIcon(),
                      ],
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => _showActionSheet(context),
                        child: Icon(
                          Icons.add_reaction_outlined,
                          size: 16,
                          color: isMe ? ThemeService.white70 : (isDark ? ThemeService.textDarkSecondary : ThemeService.grey(500)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReplyPreview(BuildContext context, bool isDark) {
    final sender = replyTo!['sender'] as String? ?? '';
    final preview = replyTo!['text'] as String? ?? '';
    final bubbleBg = isMe
        ? Colors.white.withOpacity(0.15)
        : (isDark ? Colors.white.withOpacity(0.08) : ThemeService.primaryColor.withOpacity(0.06));
    final borderColor = isMe ? Colors.white.withOpacity(0.5) : ThemeService.primaryColor;

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: bubbleBg,
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: borderColor, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            sender,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: isMe ? Colors.white : ThemeService.primaryColor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            preview.length > 80 ? '${preview.substring(0, 80)}…' : preview,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: isMe ? Colors.white70 : (isDark ? ThemeService.textDarkSecondary : ThemeService.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusIcon() {
    IconData icon;
    Color color;
    switch (messageStatus) {
      case 'sending':  icon = Icons.schedule;  color = ThemeService.white60; break;
      case 'sent':     icon = Icons.check;     color = ThemeService.white60; break;
      case 'delivered':icon = Icons.done_all;  color = ThemeService.white70; break;
      case 'read':     icon = Icons.done_all;  color = ThemeService.successColor; break;
      default:         icon = Icons.schedule;  color = ThemeService.white60;
    }
    return Icon(icon, size: 13, color: color);
  }

  Widget _buildReactionsBar(BuildContext context, bool isDark) {
    final entries = reactions!.entries.toList()
      ..sort((a, b) {
        final bC = (b.value is Map ? (b.value as Map)['count'] as int? : 0) ?? 0;
        final aC = (a.value is Map ? (a.value as Map)['count'] as int? : 0) ?? 0;
        return bC.compareTo(aC);
      });

    return Wrap(
      spacing: 5,
      runSpacing: 4,
      alignment: isMe ? WrapAlignment.end : WrapAlignment.start,
      children: entries.map((e) {
        Map<String, dynamic> rd;
        try {
          rd = e.value is Map<String, dynamic>
              ? e.value as Map<String, dynamic>
              : Map<String, dynamic>.from(e.value as Map);
        } catch (_) { return const SizedBox.shrink(); }

        final count = (rd['count'] as int?) ?? 0;
        final hasMyReaction = (rd['hasMyReaction'] as bool?) ?? false;
        if (count == 0) return const SizedBox.shrink();

        return GestureDetector(
          onTap: () => onReactionTap?.call(e.key),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: hasMyReaction
                  ? ThemeService.primaryColor.withOpacity(0.2)
                  : (isDark ? Colors.white.withOpacity(0.1) : Colors.white.withOpacity(0.9)),
              border: Border.all(
                color: hasMyReaction ? ThemeService.primaryColor : (isDark ? ThemeService.white24 : ThemeService.grey(300)),
                width: hasMyReaction ? 1.5 : 1,
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(e.key, style: const TextStyle(fontSize: 14)),
                if (count > 1) ...[
                  const SizedBox(width: 4),
                  Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: hasMyReaction ? ThemeService.primaryColor
                          : (isDark ? ThemeService.textDarkSecondary : ThemeService.textSecondary),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

// ── Action sheet ─────────────────────────────────────────────────────────────
class _MessageActionSheet extends StatelessWidget {
  final bool isDark;
  final VoidCallback? onReact;
  final VoidCallback? onReply;
  final VoidCallback? onForward;
  final VoidCallback? onCopy;
  final VoidCallback? onDelete;

  const _MessageActionSheet({
    required this.isDark,
    this.onReact,
    this.onReply,
    this.onForward,
    this.onCopy,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).bottomSheetTheme.backgroundColor ?? (isDark ? const Color(0xFF2C2C2E) : Colors.white);
    final textColor = isDark ? Colors.white : const Color(0xFF1A1A1A);

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 32),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 6),
          Container(width: 36, height: 4,
              decoration: BoxDecoration(color: Colors.grey[400], borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 8),
          if (onReact != null)
            _action(context, Icons.add_reaction_outlined, 'Реакция', ThemeService.primaryColor, textColor, onReact!),
          if (onReply != null)
            _action(context, Icons.reply_rounded, 'Ответить', Colors.blue, textColor, onReply!),
          if (onForward != null)
            _action(context, Icons.forward_rounded, 'Переслать', Colors.green, textColor, onForward!),
          if (onCopy != null)
            _action(context, Icons.copy_rounded, 'Копировать', Colors.grey, textColor, () {
              onCopy!();
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Скопировано'), duration: Duration(seconds: 1)));
            }),
          if (onDelete != null) ...[
            Divider(height: 1, color: isDark ? Colors.white12 : Colors.black12),
            _action(context, Icons.delete_outline_rounded, 'Удалить', Colors.red, Colors.red, onDelete!,
                destructive: true),
          ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _action(BuildContext ctx, IconData icon, String label, Color iconColor,
      Color textColor, VoidCallback action, {bool destructive = false}) {
    return InkWell(
      onTap: () { Navigator.pop(ctx); action(); },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 22, color: iconColor),
            const SizedBox(width: 14),
            Text(label, style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: destructive ? Colors.red : textColor,
            )),
          ],
        ),
      ),
    );
  }
}
