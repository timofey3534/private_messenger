import 'package:flutter/material.dart';
import '../services/storage_service.dart';
import '../services/theme_service.dart';

typedef EmojiSelected = void Function(String emoji);

class ReactionPicker {
  static const List<String> defaultEmojis = [
    '👍', '❤️', '😂', '😮', '😢', '👎', '🔥', '🎉', '😍', '🙏'
  ];

  static const List<String> extendedEmojis = [
    '👍','👎','❤️','🧡','💛','💚','💙','💜','🤍','🤎','🖤','💖','💔','💕','💞','💘','💝',
    '😂','🤣','😊','😇','🙂','😉','😍','😘','😜','🤪','😎','🤩','🥳','😮','😯','😲','😳',
    '😢','😭','😔','😞','😩','😤','😡','🤬','🤯','😱','😅','😆','😋','🤤','🤗','🤝','👏','🙌',
    '🔥','🎉','✨','💯','✅','❌','⚠️','⭐','🌟','🫶','🤙','👍🏻','👍🏿','🙏🏻','🙏🏿'
  ];

  // Track most recently used emojis (session-only)
  static final List<String> _recent = <String>[];
  static String? _recentOwner;
  static bool _recentsLoaded = false;
  // Expose read-only snapshot for UI
  static List<String> recentEmojisForPanel([int max = 24]) => List<String>.from(_recent.take(max));
  static Future<void> _ensureRecentsLoaded() async {
    try {
      final storage = StorageService();
      final username = await storage.getUsername();
      final ownerChanged = username != _recentOwner;
      if (!_recentsLoaded || ownerChanged) {
        _recentOwner = username;
        if (username != null) {
          final saved = await storage.getRecentEmojis(username);
          _recent
            ..clear()
            ..addAll(saved.take(24));
        } else {
          _recent.clear();
        }
        _recentsLoaded = true;
      }
    } catch (_) {
      // keep previous recents if any
      _recentsLoaded = true;
    }
  }
  static void _addRecent(String emoji) {
    _recent.remove(emoji);
    _recent.insert(0, emoji);
    // Keep unique and cap size
    final seen = <String>{};
    final unique = <String>[];
    for (final e in _recent) {
      if (seen.add(e)) unique.add(e);
      if (unique.length >= 24) break;
    }
    _recent
      ..clear()
      ..addAll(unique);
    // Persist per account if we know the owner
    final owner = _recentOwner;
    if (owner != null && owner.isNotEmpty) {
      // Fire-and-forget; persistence is best-effort
      StorageService().setRecentEmojis(owner, _recent);
    }
  }

  static List<String> _frequentStrip() {
    // Prefer recents, fallback to defaults; cap at 6
    final List<String> base = _recent.isNotEmpty ? _recent : defaultEmojis;
    final seen = <String>{};
    final out = <String>[];
    for (final e in base) {
      if (seen.add(e)) out.add(e);
      if (out.length >= 6) break;
    }
    return out;
  }

  static Future<void> show({
    required BuildContext anchorContext,
    required EmojiSelected onSelected,
  }) async {
    // Load recents for current account (once per app session)
    await _ensureRecentsLoaded();
    OverlayState? overlay;
    try {
      overlay = Overlay.of(anchorContext, rootOverlay: true);
    } catch (_) {
      overlay = Overlay.maybeOf(anchorContext);
    }
    // Fallback: if overlay is not available, open full picker as bottom sheet
    if (overlay == null) {
      final emoji = await _showExtendedPicker(anchorContext);
      if (emoji != null && emoji.isNotEmpty) {
        _addRecent(emoji);
        onSelected(emoji);
      }
      return;
    }

    final box = anchorContext.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) {
      final emoji = await _showExtendedPicker(anchorContext);
      if (emoji != null && emoji.isNotEmpty) {
        _addRecent(emoji);
        onSelected(emoji);
      }
      return;
    }

    final anchorSize = box.size;
    final anchorTopLeft = box.localToGlobal(Offset.zero);
    final mediaSize = MediaQuery.of(anchorContext).size;

    final strip = _frequentStrip();
    final pickerWidth = (strip.length * 36.0) + 48.0; // emojis + arrow btn
    const pickerHeight = 56.0;

    // Улучшенное позиционирование с учетом границ экрана
    double left = anchorTopLeft.dx + (anchorSize.width / 2) - (pickerWidth / 2);
    left = left.clamp(16.0, mediaSize.width - pickerWidth - 16.0); // Больше отступ от краев
    
    double top = anchorTopLeft.dy - pickerHeight - 12.0; // Больше отступ от сообщения
    final showAbove = top > MediaQuery.of(anchorContext).padding.top + 16;
    if (!showAbove) {
      top = anchorTopLeft.dy + anchorSize.height + 12.0;
      // Проверяем, что не выходим за нижнюю границу
      if (top + pickerHeight > mediaSize.height - MediaQuery.of(anchorContext).padding.bottom - 16) {
        top = mediaSize.height - MediaQuery.of(anchorContext).padding.bottom - pickerHeight - 16;
      }
    }

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) {
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => entry.remove(),
              ),
            ),
            Positioned(
              left: left,
              top: top,
              child: _ReactionBubble(
                emojis: strip,
                onSelected: (e) {
                  _addRecent(e);
                  onSelected(e);
                  entry.remove();
                },
                onMore: () async {
                  // Keep quick strip and open a compact panel directly under it
                  final categories = _emojiCategories();
                  final double panelHeight = 260.0;
                  final double panelWidth = (pickerWidth < 340.0 ? 340.0 : pickerWidth).clamp(340.0, mediaSize.width - 32.0);
                  
                  // Улучшенное позиционирование панели
                  double panelTop = top + pickerHeight + 8.0;
                  double panelLeft = left + (pickerWidth / 2) - (panelWidth / 2);
                  panelLeft = panelLeft.clamp(16.0, mediaSize.width - panelWidth - 16.0);
                  
                  // Проверяем, поместится ли панель снизу
                  final bottomSpace = mediaSize.height - MediaQuery.of(anchorContext).padding.bottom - panelTop;
                  if (bottomSpace < panelHeight + 16) {
                    // Если не помещается снизу, показываем сверху от quick strip
                    panelTop = top - panelHeight - 8.0;
                    // Если и сверху не помещается, показываем максимально возможную высоту
                    if (panelTop < MediaQuery.of(anchorContext).padding.top + 16) {
                      panelTop = MediaQuery.of(anchorContext).padding.top + 16;
                      // Уменьшаем высоту панели если нужно
                      final availableHeight = top - panelTop - 8.0;
                      if (availableHeight < panelHeight) {
                        // В этом случае используем доступное пространство
                        panelTop = MediaQuery.of(anchorContext).padding.top + 16;
                      }
                    }
                  }

                  late OverlayEntry panelEntry;
                  panelEntry = OverlayEntry(
                    builder: (ctx) {
                      return Stack(
                        children: [
                          // This backdrop only closes the panel, not the quick strip
                          Positioned.fill(
                            child: GestureDetector(
                              behavior: HitTestBehavior.translucent,
                              onTap: () => panelEntry.remove(),
                            ),
                          ),
                          Positioned(
                            left: panelLeft,
                            top: panelTop,
                            width: panelWidth,
                            child: _ExpandedEmojiPanel(
                              categories: categories,
                              onClose: () => panelEntry.remove(),
                              onSelected: (e) {
                                _addRecent(e);
                                onSelected(e);
                                // Close both panel and quick strip after selection
                                panelEntry.remove();
                                entry.remove();
                              },
                              targetHeight: panelHeight,
                            ),
                          ),
                        ],
                      );
                    },
                  );
                  overlay!.insert(panelEntry);
                },
              ),
            ),
          ],
        );
      },
    );

    overlay.insert(entry);
  }

  static Future<String?> _showExtendedPicker(BuildContext context) async {
    final categories = _emojiCategories();
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: ThemeService.backgroundCard,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: DefaultTabController(
            length: categories.length,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 8),
                Container(
                  height: 44,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: ThemeService.grey(100),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TabBar(
                    isScrollable: true,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 10),
                    indicator: BoxDecoration(
                      color: ThemeService.white,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(color: ThemeService.translucentBlack(0.05), blurRadius: 6, offset: const Offset(0, 3)),
                      ],
                    ),
                    labelColor: ThemeService.textPrimary,
                    unselectedLabelColor: ThemeService.textSecondary,
                    tabs: [
                      for (final cat in categories)
                        Tab(
                          height: 36,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(cat.icon, size: 18),
                              const SizedBox(width: 6),
                              Text(cat.title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: MediaQuery.of(ctx).size.height * 0.45,
                  child: TabBarView(
                    children: [
                      for (final cat in categories)
                        GridView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 8,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                          ),
                          itemCount: cat.emojis.length,
                          itemBuilder: (c, i) {
                            final e = cat.emojis[i];
                            return InkWell(
                              onTap: () => Navigator.pop(ctx, e),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Colors.grey[100],
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(e, style: const TextStyle(fontSize: 20)),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
  }

  static List<_EmojiCategory> _emojiCategories() {
    // Minimal, representative categories; can be extended
    final recent = _recent.isEmpty ? defaultEmojis.take(12).toList() : _recent.take(24).toList();
    return [
      _EmojiCategory('Recent', Icons.history, recent),
      _EmojiCategory('Smileys', Icons.emoji_emotions_outlined, [
        '😀','😃','😄','😁','😆','😅','🤣','😂','🙂','🙃','😉','😊','😇','🥰','😍','🤩','😘','😗','☺️','😚','😙','🥲','😋','😛','😜','🤪','😝','🤑','🤗','🤭','🤫','🤔','🤐','🤨','😐','😑','😶','😏','😒','🙄','😬','🤥','😌','😪','🤤','😴','😷','🤒','🤕','🤢','🤮','🤧','🥵','🥶','🥴','😵','🤯','🤠','🥳','😎','🤓','🧐','😕','😟','🙁','☹️','😮','😯','😲','😳','🥺','😦','😧','😨','😰','😥','😢','😭','😱','😖','😣','😞','😓','😩','😫','🥱','😤','😡','😠','🤬','😈','👿','💀','☠️'
      ]),
      _EmojiCategory('Gestures', Icons.back_hand_outlined, [
        '👍','👎','👊','✊','✌️','🤞','🤟','🤘','👌','🤌','👈','👉','👆','👇','☝️','✋','🖐️','🖖','👋','🤙','💪','🙏','🫶','👏','🙌','🫰','🤝','✍️','💅'
      ]),
      _EmojiCategory('Activities', Icons.sports_esports_outlined, [
        '⚽','🏀','🏈','⚾','🎾','🏐','🏉','🎱','🏓','🏸','🥅','🏒','🏑','🥍','🏏','⛳','🪁','🎣','🎽','🎿','🛷','🥌','🎯','🥊','🥋','🎮','🕹️','🎲','♟️','🧩','🎼','🎤','🎧','🎷','🎸','🎹','🎺','🎻','🥁','🎬','🎨','🎭','🎪','🎟️','🎫'
      ]),
      _EmojiCategory('Symbols', Icons.emoji_symbols_outlined, [
        '❤️','🧡','💛','💚','💙','💜','🤎','🖤','🤍','💘','💝','💖','💗','💓','💞','💕','💟','❣️','💔','🔥','✨','💫','⭐','🌟','💥','💯','💢','💤','🕳️','🎉','🎊','⚠️','✅','❌','❓','❗','🔞','♻️','⛔','🚫','🔔','🔕'
      ]),
      _EmojiCategory('Objects', Icons.lightbulb_outline, [
        '💡','🔦','🕯️','📱','💻','⌨️','🖥️','🖨️','🖱️','💿','📷','🎥','📺','📻','☎️','⏰','⌚','📡','🔋','🔌','💳','💰','🧯','🪑','🧸','📦','✉️','📦','📌','✂️','🖌️','🧪','🔬','🔭','⚙️','🧰','🔧','🔨'
      ]),
    ];
  }
}

class _ReactionBubble extends StatefulWidget {
  final List<String> emojis;
  final EmojiSelected onSelected;
  final VoidCallback onMore;
  const _ReactionBubble({required this.emojis, required this.onSelected, required this.onMore});

  @override
  State<_ReactionBubble> createState() => _ReactionBubbleState();
}

class _ReactionBubbleState extends State<_ReactionBubble> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 200))..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final emojis = widget.emojis;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return FadeTransition(
      opacity: CurvedAnimation(parent: _controller, curve: Curves.easeOut),
      child: Material(
        elevation: 10,
        color: ThemeService.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? ThemeService.textPrimary : ThemeService.backgroundCard,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(color: ThemeService.translucentBlack(0.08), blurRadius: 12, offset: const Offset(0, 6)),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int i = 0; i < emojis.length; i++)
                _AnimatedEmoji(
                  delay: Duration(milliseconds: 20 * i),
                  child: InkWell(
                    onTap: () => widget.onSelected(emojis[i]),
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                      child: Text(emojis[i], style: const TextStyle(fontSize: 22)),
                    ),
                  ),
                ),
              const SizedBox(width: 6),
              _AnimatedEmoji(
                delay: Duration(milliseconds: 20 * emojis.length),
                child: InkWell(
                  onTap: widget.onMore,
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    child: Icon(Icons.keyboard_arrow_down, size: 22, color: isDark ? ThemeService.white60 : ThemeService.grey(500)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnimatedEmoji extends StatefulWidget {
  final Duration delay;
  final Widget child;
  const _AnimatedEmoji({required this.delay, required this.child});

  @override
  State<_AnimatedEmoji> createState() => _AnimatedEmojiState();
}

class _AnimatedEmojiState extends State<_AnimatedEmoji> {
  double _scale = 0.8;

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.delay, () {
      if (!mounted) return;
      setState(() => _scale = 1.0);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _scale,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutBack,
      child: widget.child,
    );
  }
}

class _EmojiCategory {
  final String title;
  final IconData icon;
  final List<String> emojis;
  _EmojiCategory(this.title, this.icon, this.emojis);
}

class _ExpandedEmojiPanel extends StatefulWidget {
  final List<_EmojiCategory> categories;
  final VoidCallback onClose;
  final EmojiSelected onSelected;
  final double targetHeight;
  const _ExpandedEmojiPanel({required this.categories, required this.onClose, required this.onSelected, this.targetHeight = 220});

  @override
  State<_ExpandedEmojiPanel> createState() => _ExpandedEmojiPanelState();
}

class _ExpandedEmojiPanelState extends State<_ExpandedEmojiPanel> with SingleTickerProviderStateMixin {
  double _height = 0;
  int _tabIndex = 0;
  final ScrollController _listCtrl = ScrollController();
  final List<GlobalKey> _sectionKeys = <GlobalKey>[];
  final List<double> _sectionTops = <double>[];
  bool _measured = false;

  @override
  void initState() {
    super.initState();
    // Animate open after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _height = widget.targetHeight;
      });
      _ensureSectionOffsets();
    });
    _listCtrl.addListener(_onScroll);
  }

  @override
  void dispose() {
    _listCtrl.removeListener(_onScroll);
    _listCtrl.dispose();
    super.dispose();
  }

  void _ensureSectionOffsets() {
    if (_measured) return;
    _sectionTops.clear();
    for (final key in _sectionKeys) {
      final ctx = key.currentContext;
      if (ctx == null) {
        _sectionTops.add(double.infinity);
        continue;
      }
      final box = ctx.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) {
        _sectionTops.add(double.infinity);
        continue;
      }
      final dy = box.localToGlobal(Offset.zero).dy;
      _sectionTops.add(dy);
    }
    _measured = true;
  }

  void _onScroll() {
    // Update selected category based on which section header is nearest to top
    if (_sectionTops.isEmpty) return;
    // Convert global tops to scroll-space tops on first use
    // Recompute relative tops lazily
    // We approximate by capturing initial global baseline
  }

  void _scrollToSection(int index) {
    if (index < 0 || index >= _sectionKeys.length) return;
    final key = _sectionKeys[index];
    final ctx = key.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      alignment: 0.0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cats = widget.categories;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final recentRow = ReactionPicker.recentEmojisForPanel(18);
    // Prepare keys for sections
    if (_sectionKeys.length != cats.length) {
      _sectionKeys
        ..clear()
        ..addAll(List.generate(cats.length, (_) => GlobalKey()));
      // offsets will be measured on next frame
      _measured = false;
    }
    return Material(
      color: ThemeService.transparent,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        height: _height,
        decoration: BoxDecoration(
          color: isDark ? ThemeService.backgroundDarkTop.withOpacity(0.96) : ThemeService.backgroundCard,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: ThemeService.translucentBlack(0.08), blurRadius: 12, offset: const Offset(0, 6))],
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 8),
              // Category chips that update on scroll
              SizedBox(
                height: 40,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  scrollDirection: Axis.horizontal,
                  itemBuilder: (c, i) {
                    final selected = i == _tabIndex;
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _scrollToSection(i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: selected
                              ? (isDark ? ThemeService.textPrimary : ThemeService.backgroundCard)
                              : (isDark ? ThemeService.backgroundDarkBottom : ThemeService.grey(100)),
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: selected
                              ? [BoxShadow(color: ThemeService.translucentBlack(0.05), blurRadius: 6, offset: const Offset(0, 3))]
                              : const [],
                        ),
                        height: 36,
                        alignment: Alignment.center,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(cats[i].icon, size: 18, color: isDark ? ThemeService.white : ThemeService.textPrimary),
                            const SizedBox(width: 6),
                            Text(
                              cats[i].title,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: isDark ? ThemeService.white : ThemeService.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemCount: cats.length,
                ),
              ),
              if (recentRow.isNotEmpty) ...[
                const SizedBox(height: 6),
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    scrollDirection: Axis.horizontal,
                    itemBuilder: (c, i) => InkWell(
                      onTap: () => widget.onSelected(recentRow[i]),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isDark ? ThemeService.backgroundDarkBottom : ThemeService.grey(100),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(recentRow[i], style: const TextStyle(fontSize: 20)),
                      ),
                    ),
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemCount: recentRow.length,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Expanded(
                child: NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    WidgetsBinding.instance.addPostFrameCallback((_) => _updateCategoryByScroll());
                    return false;
                  },
                  child: ListView(
                    controller: _listCtrl,
                    padding: const EdgeInsets.only(bottom: 8),
                    children: [
                      for (int ci = 0; ci < cats.length; ci++) ...[
                        _CategoryHeader(key: _sectionKeys[ci], title: cats[ci].title),
                        GridView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 8,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                          ),
                          itemCount: cats[ci].emojis.length,
                          itemBuilder: (c, i) {
                            final e = cats[ci].emojis[i];
                            return InkWell(
                              onTap: () => widget.onSelected(e),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: isDark ? ThemeService.backgroundDarkBottom : ThemeService.grey(100),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(e, style: const TextStyle(fontSize: 20)),
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _updateCategoryByScroll() {
    // Find the section whose header is closest to the top inside the list viewport
    double minDelta = double.infinity;
    int best = _tabIndex;
    for (int i = 0; i < _sectionKeys.length; i++) {
      final ctx = _sectionKeys[i].currentContext;
      if (ctx == null) continue;
      final box = ctx.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) continue;
      final dy = box.localToGlobal(Offset.zero, ancestor: context.findRenderObject()).dy;
      final delta = (dy - 8.0).abs(); // 8px top padding baseline
      if (delta < minDelta) {
        minDelta = delta;
        best = i;
      }
    }
    if (best != _tabIndex) {
      setState(() => _tabIndex = best);
    }
  }
}

class _CategoryHeader extends StatelessWidget {
  final String title;
  const _CategoryHeader({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white70 : const Color(0xFF1F2937),
            ),
          ),
        ],
      ),
    );
  }
}


