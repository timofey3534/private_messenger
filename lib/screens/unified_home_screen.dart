import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';
import '../services/websocket_service.dart';
import '../services/crypto_service.dart';
import 'chat_screen.dart';
import 'channels_encrypted_screen.dart';
import 'auth_screen.dart';
import 'groups_chat_screen.dart';
import 'profile_manager_screen.dart';
import 'settings_screen.dart';
import 'friend_requests_screen.dart';
import '../services/notification_service.dart';
import '../services/theme_service.dart';
import '../services/preset_service.dart';
import '../widgets/themed_components.dart';
import '../widgets/glass/glass_card.dart';

class UnifiedHomeScreen extends StatefulWidget {
  final String username;
  const UnifiedHomeScreen({super.key, required this.username});

  @override
  State<UnifiedHomeScreen> createState() => _UnifiedHomeScreenState();
}

class _UnifiedHomeScreenState extends State<UnifiedHomeScreen> with TickerProviderStateMixin {
  final ApiService _api = ApiService();
  final StorageService _storage = StorageService();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final CryptoService _crypto = CryptoService();

  // 'all' | 'dms' | 'groups' | 'channels'
  String _filter = 'all';
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _listScroll = ScrollController();
  String? _token;

  // Users
  List<Map<String, dynamic>> _users = [];
  bool _loadingUsers = true;
  Map<String, int> _dmUnread = {}; // otherUsername -> 1 (has new)
  Map<String, String> _dmLastPreview = {}; // otherUsername -> preview
  // Removed unused: _dmLastPreview

  // Channels
  List<Map<String, dynamic>> _channels = [];
  bool _loadingChannels = true;
  Map<int, int> _channelUnread = {}; // channelId -> 1 (has new)
  Map<int, String> _channelLastPreview = {}; // channelId -> last post preview

  // Groups
  List<Map<String, dynamic>> _groups = [];
  bool _loadingGroups = true;
  Map<int, int> _groupUnread = {}; // groupId -> 1 (has new)
  Map<int, String> _groupLastPreview = {}; // groupId -> preview
  int _incomingFriendRequests = 0;
  
  // Track typing status for users
  Map<String, bool> _usersTyping = {}; // username -> isTyping
  
  // WebSocket listeners
  VoidCallback? _wsMessagesListener;
  VoidCallback? _wsFriendsListener;
  VoidCallback? _wsGroupsListener;
  VoidCallback? _wsChannelsListener;

  // Desktop two-panel layout
  final GlobalKey<_DetailPanelState> _detailPanelKey = GlobalKey<_DetailPanelState>();
  String? _selectedItemKey; // highlights the active chat in sidebar

  @override
  void initState() {
    super.initState();
    _init();
    _searchController.addListener(_onSearchChanged);
  }

  Future<void> _init() async {
    await _storage.loadCurrentAccount();
    _token = await _storage.getToken();

    if (_token != null) {
      await _initializeWebSocket();
    }

    await NotificationService().initialize();

    // Sync whatever is already in the WS ValueNotifiers (may be empty initially)
    _syncGroupsFromWS();
    _syncChannelsFromWS();

    // Fallback: if WS data still hasn't arrived in 6 s, stop spinners
    Future.delayed(const Duration(seconds: 6), () {
      if (!mounted) return;
      setState(() {
        _loadingGroups = false;
        _loadingChannels = false;
        _loadingUsers = false;
      });
    });

    await Future.wait([
      _loadUsers(),
      _loadChannels(),
      _loadGroups(),
    ]);
    await _loadFriendRequestsCount();
  }

  void _onSearchChanged() {
    final q = _searchController.text.trim();
    // When searching, refresh from server so newly created public groups/channels appear
    if (q.isNotEmpty) {
      _api.websocket.getGroups();
      _api.websocket.getChannels();
    }
    _loadUsers(query: q);
    _loadChannels(query: q);
    _loadGroups(query: q);
  }

  Future<void> _loadFriendRequestsCount() async {
    if (_token == null) {
      await _storage.loadCurrentAccount();
      _token = await _storage.getToken();
    }
    if (_token == null) return;
    
    // Use WebSocket data instead of HTTP API
    final websocketService = _api.websocket;
    final requests = websocketService.friendRequests.value;
    final incoming = requests.where((req) => req['to_user'] == widget.username && req['status'] == 'pending').length;
    
    if (!mounted) return;
    setState(() => _incomingFriendRequests = incoming);
  }

  Future<void> _loadUsers({String? query}) async {
    if (_token == null) {
      await _storage.loadCurrentAccount();
      _token = await _storage.getToken();
    }
    if (_token == null) return;
    // Use WebSocket data instead of HTTP API
    final websocketService = _api.websocket;
    final friends = websocketService.friends.value;
    final msgs = websocketService.messages.value;
    // Try to load private key once for decrypting previews
    String? privPem;
    var privateKey;
    try {
      privPem = await _storage.getPrivateKey();
      if (privPem != null) {
        privateKey = _crypto.importPrivateKeyFromPem(privPem);
      }
    } catch (_) {}
    final Map<String, int> dmUnread = {};
    final Map<String, String> lastPreview = {};
    for (final m in msgs) {
      final sender = m['sender'] as String?;
      final recipient = m['recipient'] as String?;
      final status = (m['status'] as String?) ?? 'sent';
      if (recipient == widget.username && sender != null && status != 'read') {
        dmUnread[sender] = (dmUnread[sender] ?? 0) + 1;
      }
      // Build last preview per counterparty
      final counterparty = sender == widget.username ? recipient : sender;
      if (counterparty == null) continue;
      final isMe = (sender == widget.username);
      String preview = '';
      // Try decrypt for both directions using user's private key
      if (privateKey != null) {
        try {
          final enc = m['encrypted_message'] as String?;
          final iv = m['iv'] as String?;
          final Map<String, dynamic>? keyMap = (m['encrypted_aes_keys'] as Map?)?.cast<String, dynamic>();
          final wrapped = keyMap != null ? (keyMap[widget.username] as String?) : null;
          if (enc != null && iv != null && wrapped != null) {
            final aesKey = _crypto.decryptAESKeyWithRSA(wrapped, privateKey);
            final text = _crypto.decryptMessageWithAES(enc, iv, aesKey).trim();
            if (text.isNotEmpty) {
              final cut = text.length > 60 ? text.substring(0, 60) + '…' : text;
              preview = isMe ? 'Вы: ' + cut : cut;
            }
          }
        } catch (_) {}
      }
      if (preview.isEmpty) {
        if (isMe) {
          final text = (m['original_text'] as String?)?.trim();
          preview = text == null || text.isEmpty ? 'Вы: [encrypted]'
            : (text.length > 60 ? 'Вы: ${text.substring(0, 60)}…' : 'Вы: $text');
        } else {
          preview = 'Encrypted message';
        }
      }
      final ts = m['timestamp']?.toString();
      final key = counterparty;
      // Keep the latest by timestamp
      if (ts != null) {
        if (!lastPreview.containsKey(key)) {
          lastPreview[key] = preview;
        } else {
          try {
            final existingTs = msgs
                .where((mm) => (mm['sender'] == key || mm['recipient'] == key))
                .map((mm) => mm['timestamp']?.toString())
                .whereType<String>()
                .fold<DateTime?>(null, (prev, t) {
                  final dt = DateTime.tryParse(t);
                  if (dt == null) return prev;
                  if (prev == null) return dt;
                  return dt.isAfter(prev) ? dt : prev;
                });
            final thisTs = DateTime.tryParse(ts);
            if (thisTs != null && existingTs != null && thisTs.isAfter(existingTs)) {
              lastPreview[key] = preview;
            }
          } catch (_) {
            lastPreview[key] = preview;
          }
        }
      }
    }
    final filtered = query == null || query.isEmpty
        ? friends
        : friends.where((u) => (u['username'] as String).toLowerCase().contains(query.toLowerCase())).toList();
    if (!mounted) return;
    setState(() {
      _users = filtered.where((u) => u['username'] != widget.username).toList();
      _loadingUsers = false;
      _dmUnread = dmUnread;
      _dmLastPreview = lastPreview;
    });
  }

  // Sync directly from WS ValueNotifier — no HTTP calls, instant.
  Future<void> _loadChannels({String? query}) async {
    _syncChannelsFromWS(query: query);
  }

  // socket.io may deliver booleans as bool OR int(1/0), so use explicit cast
  static bool _asMember(Map<String, dynamic> item) {
    final v = item['is_member'];
    if (v == null) return false;
    if (v is bool) return v;
    if (v is int) return v != 0;
    if (v is String) return v == 'true' || v == '1';
    return false;
  }

  void _syncChannelsFromWS({String? query}) {
    if (!mounted) return;
    final q = (query ?? _searchController.text).trim().toLowerCase();
    final all = _api.websocket.channels.value;
    final List<Map<String, dynamic>> filtered;
    if (q.isEmpty) {
      filtered = all.where(_asMember).toList();
    } else {
      filtered = all
          .where((c) => (c['name'] as String? ?? '').toLowerCase().contains(q))
          .toList();
    }
    setState(() {
      _channels = filtered;
      _loadingChannels = false;
    });
  }

  Future<void> _loadGroups({String? query}) async {
    _syncGroupsFromWS(query: query);
  }

  void _syncGroupsFromWS({String? query}) {
    if (!mounted) return;
    final q = (query ?? _searchController.text).trim().toLowerCase();
    final all = _api.websocket.groups.value;
    final List<Map<String, dynamic>> filtered;
    if (q.isEmpty) {
      filtered = all.where(_asMember).toList();
    } else {
      filtered = all
          .where((g) => (g['name'] as String? ?? '').toLowerCase().contains(q))
          .toList();
    }
    setState(() {
      _groups = filtered;
      _loadingGroups = false;
    });
  }

  Future<void> _createChannelDialog() async {
    final nameCtrl = TextEditingController();
    bool adminsOnly = false;
    bool isPublic = true;
    final inviteHoursCtrl = TextEditingController(text: '24');
    final inviteMaxUsesCtrl = TextEditingController(text: '0');
    await showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Создать канал'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Название')),
                const SizedBox(height: 8),
                SwitchListTile(
                  value: adminsOnly,
                  onChanged: (v) => setDialogState(() => adminsOnly = v),
                  title: const Text('Только админы могут публиковать'),
                ),
                SwitchListTile(
                  value: isPublic,
                  onChanged: (v) => setDialogState(() => isPublic = v),
                  title: const Text('Публичный канал'),
                ),
                if (!isPublic) ...[
                  const Divider(),
                  const Text('Код приглашения (для приватных каналов)'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: inviteHoursCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Истекает через часы (0 = никогда)')
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: inviteMaxUsesCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Максимум использований (0 = без ограничений)')
                  ),
                ]
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogCtx), child: const Text('Отмена')),
            TextButton(
              onPressed: () async {
                if (_token == null) return;
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                final settings = {'admins_only_post': adminsOnly};
                final created = await _api.createChannel(_token!, name, settings: settings, isPublic: isPublic);
                if (!mounted) return;
                if (created != null && !isPublic) {
                  final id = (created['id'] as num?)?.toInt();
                  if (id != null) {
                    final hours = int.tryParse(inviteHoursCtrl.text.trim()) ?? 0;
                    final maxUses = int.tryParse(inviteMaxUsesCtrl.text.trim()) ?? 0;
                    await _api.createChannelInvite(
                      _token!,
                      id,
                      expiresInHours: hours > 0 ? hours : null,
                      maxUses: maxUses > 0 ? maxUses : null,
                    );
                  }
                }
                Navigator.pop(dialogCtx);
                _loadChannels(query: _searchController.text.trim());
              },
              child: const Text('Создать'),
            )
          ],
        ),
      ),
    );
  }

  Future<void> _createGroupDialog() async {
    final nameCtrl = TextEditingController();
    bool isPublic = true;
    String encryptionMode = 'per_participant';
    await showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Создать группу'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Название')),
                const SizedBox(height: 12),
                const Text('Доступ', style: TextStyle(fontWeight: FontWeight.bold)),
                SwitchListTile(
                  value: isPublic,
                  onChanged: (v) => setDialogState(() => isPublic = v),
                  title: const Text('Публичная группа'),
                  subtitle: Text(isPublic ? 'Любой может вступить' : 'Только по приглашению'),
                  contentPadding: EdgeInsets.zero,
                ),
                const SizedBox(height: 8),
                const Text('Шифрование', style: TextStyle(fontWeight: FontWeight.bold)),
                RadioListTile<String>(
                  title: const Text('Per-participant (E2E)'),
                  subtitle: const Text('Максимальная защита, медленнее'),
                  value: 'per_participant',
                  groupValue: encryptionMode,
                  onChanged: (v) => setDialogState(() => encryptionMode = v!),
                  contentPadding: EdgeInsets.zero,
                ),
                RadioListTile<String>(
                  title: const Text('Общий ключ'),
                  subtitle: const Text('Быстро, история видна новым участникам'),
                  value: 'shared_key',
                  groupValue: encryptionMode,
                  onChanged: (v) => setDialogState(() => encryptionMode = v!),
                  contentPadding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogCtx), child: const Text('Отмена')),
            TextButton(
              onPressed: () async {
                if (_token == null) return;
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                final result = await _api.createGroup(_token!, name,
                  isPublic: isPublic, encryptionMode: encryptionMode);
                if (!mounted) return;
                Navigator.pop(dialogCtx);
                if (result != null) {
                  final groupId = (result['id'] as num?)?.toInt();
                  if (groupId != null) {
                    // Auto-join the room via WebSocket so creator gets real-time updates
                    _api.websocket.joinGroup(groupId);
                    _api.websocket.getGroups();
                  }
                  _loadGroups(query: _searchController.text.trim());
                }
              },
              child: const Text('Создать'),
            )
          ],
        ),
      ),
    );
  }

  String _itemKey(Map<String, dynamic> item) {
    final type = item['_type'] as String? ?? '';
    if (type == 'dm') return 'dm_${item['username']}';
    return '${type}_${item['id']}';
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    if (width >= 700) return _buildDesktopLayout(context);
    return _buildMobileLayout(context);
  }

  // ── Mobile layout (current full-screen design) ─────────────────────────────
  Widget _buildMobileLayout(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: PresetService().current,
      builder: (context, preset, _) {
        final isDark = preset.brightness == Brightness.dark;
        final bgColor = preset.backgroundBottom;
        final surfaceColor = preset.surface.withOpacity(preset.opacity);

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: bgColor,
      drawer: _buildSideDrawer(),
      floatingActionButton: FloatingActionButton(
        onPressed: _showNewChatMenu,
        backgroundColor: ThemeService.primaryColor,
        child: const Icon(Icons.edit, color: Colors.white),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              color: surfaceColor,
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.menu),
                        onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                      ),
                      Expanded(child: _buildSearchField(isDark)),
                      if (_incomingFriendRequests > 0) _buildFriendRequestBadge(),
                    ],
                  ),
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      children: [
                        _filterChip('all', 'Все'),
                        _filterChip('dms', 'Личные'),
                        _filterChip('groups', 'Группы'),
                        _filterChip('channels', 'Каналы'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  await Future.wait([
                    _loadUsers(query: _searchController.text.trim()),
                    _loadChannels(query: _searchController.text.trim()),
                    _loadGroups(query: _searchController.text.trim()),
                  ]);
                },
                child: _buildUnifiedList(surfaceColor),
              ),
            ),
          ],
        ),
      ),
        );
      },
    );
  }

  // ── Desktop layout (TG-style: sidebar left, chat right) ───────────────────
  Widget _buildDesktopLayout(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: PresetService().current,
      builder: (context, preset, _) {
        final isDark = preset.brightness == Brightness.dark;
        final sidebarBg = preset.surface.withOpacity(preset.opacity);
        final dividerColor = Theme.of(context).dividerColor;
        final backgroundColor = preset.backgroundBottom;

        return Scaffold(
          backgroundColor: backgroundColor,
      floatingActionButton: FloatingActionButton(
        onPressed: _showNewChatMenu,
        backgroundColor: ThemeService.primaryColor,
        child: const Icon(Icons.edit, color: Colors.white),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      body: Row(
        children: [
          // ── Left sidebar — Liquid Glass when blur>0 ──────────────────
          SizedBox(
            width: 320,
            child: ValueListenableBuilder(
              valueListenable: PresetService().current,
              builder: (context, preset, _) {
                final isGlass = preset.blur > 0 && PresetService().perfMode.value != 'performance';
                final glassChild = Material(
                  color: isGlass ? Colors.transparent : sidebarBg,
                  child: Column(
                    children: [
                      _buildSidebarHeader(isDark),
                  // Search
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                    child: _buildSearchField(isDark),
                  ),
                  // Filter chips
                  SizedBox(
                    height: 38,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      children: [
                        _filterChip('all', 'Все'),
                        _filterChip('dms', 'Личные'),
                        _filterChip('groups', 'Группы'),
                        _filterChip('channels', 'Каналы'),
                      ],
                    ),
                  ),
                  // Chat list
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () async {
                        await Future.wait([
                          _loadUsers(query: _searchController.text.trim()),
                          _loadChannels(query: _searchController.text.trim()),
                          _loadGroups(query: _searchController.text.trim()),
                        ]);
                      },
                      child: _buildUnifiedList(sidebarBg),
                    ),
                  ),
                ],
              ),
            );
                if (isGlass) {
                  return GlassCard(
                    blur: preset.blur,
                    radius: 0,
                    opacity: preset.opacity,
                    surface: preset.surface,
                    borderColor: preset.primary,
                    glassBorder: preset.glassBorder,
                    shadows: preset.shadows,
                    child: glassChild,
                  );
                }
                return glassChild;
              },
            ),
          ),
          // ── Divider ───────────────────────────────────────────────
          Container(width: 1, color: dividerColor),
          // ── Right panel: stable Navigator in its own widget ──────
          Expanded(
            child: _DetailPanel(key: _detailPanelKey),
          ),
        ],
      ),
        );
      },
    );
  }

  Widget _buildSidebarHeader(bool isDark) {
    final textColor = isDark ? Colors.white : const Color(0xFF1A1A1A);
    final subColor = isDark ? Colors.grey[500]! : Colors.grey[600]!;

    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          // ── Avatar ───────────────────────────────────────────────
          Container(
            width: 38, height: 38,
            decoration: BoxDecoration(
              color: ThemeService.primaryColor,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                widget.username.isNotEmpty ? widget.username[0].toUpperCase() : 'P',
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17),
              ),
            ),
          ),
          const SizedBox(width: 10),

          // ── Name + status ─────────────────────────────────────────
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.username,
                  style: TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 15, color: textColor),
                  overflow: TextOverflow.ellipsis,
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7, height: 7,
                      margin: const EdgeInsets.only(right: 4),
                      decoration: const BoxDecoration(
                        color: ThemeService.statusOnline,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Text('онлайн',
                        style: TextStyle(fontSize: 11, color: subColor)),
                  ],
                ),
              ],
            ),
          ),

          // ── Action buttons ────────────────────────────────────────
          if (_incomingFriendRequests > 0) _buildFriendRequestBadge(),

          // ⋮ Three-dot menu
          PopupMenuButton<_SidebarAction>(
            tooltip: 'Меню',
            offset: const Offset(0, 40),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            onSelected: _handleSidebarAction,
            icon: Icon(Icons.more_vert, size: 20, color: subColor),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: _SidebarAction.editProfile,
                child: _menuItem(
                    Icons.manage_accounts_outlined, 'Редактировать профиль',
                    ThemeService.primaryColor),
              ),
              const PopupMenuDivider(height: 1),
              PopupMenuItem(
                value: _SidebarAction.settings,
                child: _menuItem(Icons.settings_outlined, 'Настройки', subColor),
              ),
              const PopupMenuDivider(height: 1),
              PopupMenuItem(
                value: _SidebarAction.logout,
                child: _menuItem(Icons.logout, 'Выйти', Colors.red,
                    textColor: Colors.red),
              ),
            ],
          ),

          // ✏ New chat / compose
          IconButton(
            icon: Icon(Icons.create_outlined, size: 20,
                color: ThemeService.primaryColor),
            tooltip: 'Новый чат',
            onPressed: _showNewChatMenu,
          ),
        ],
      ),
    );
  }

  Widget _menuItem(IconData icon, String label, Color iconColor,
      {Color? textColor}) {
    return Row(
      children: [
        Icon(icon, size: 18, color: iconColor),
        const SizedBox(width: 10),
        Text(label,
            style: TextStyle(
                color: textColor,
                fontSize: 14,
                fontWeight: FontWeight.w500)),
      ],
    );
  }

  void _handleSidebarAction(_SidebarAction action) {
    switch (action) {
      case _SidebarAction.editProfile:
        _detailPanelKey.currentState?.openScreen(const ProfileManagerScreen());
        break;
      case _SidebarAction.settings:
        _detailPanelKey.currentState?.openScreen(const _DesktopSettingsWrapper());
        break;
      case _SidebarAction.logout:
        _confirmLogout();
        break;
    }
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Выйти из аккаунта?'),
        content: const Text('Вы уверены? Потребуется повторный вход.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Выйти'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _storage.clearAll();
    _api.websocket.disconnect();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const AuthScreen()),
      (_) => false,
    );
  }

  // Welcome pane is now rendered by _DetailPanel/_WelcomePane below the class.

  Widget _buildSearchField(bool isDark) {
    return ValueListenableBuilder(
      valueListenable: PresetService().current,
      builder: (context, preset, _) {
        final fillColor = Theme.of(context).inputDecorationTheme.fillColor ??
            preset.surface.withOpacity(0.08);
        return TextField(
          controller: _searchController,
          decoration: InputDecoration(
            hintText: 'Поиск',
            prefixIcon: const Icon(Icons.search, size: 20),
            filled: true,
            fillColor: fillColor,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
            contentPadding: const EdgeInsets.symmetric(vertical: 8),
            isDense: true,
          ),
        );
      },
    );
  }

  Widget _buildFriendRequestBadge() {
    return Stack(
      children: [
        IconButton(
          icon: const Icon(Icons.person_add_outlined),
          onPressed: () {
            final isWide = MediaQuery.of(context).size.width >= 700;
            if (isWide) {
              _detailPanelKey.currentState?.openScreen(const FriendRequestsScreen());
            } else {
              Navigator.push(context,
                MaterialPageRoute(builder: (_) => const FriendRequestsScreen()))
                  .then((_) => _loadFriendRequestsCount());
            }
          },
        ),
        Positioned(
          right: 8, top: 8,
          child: Container(
            width: 8, height: 8,
            decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
          ),
        ),
      ],
    );
  }

  Widget _filterChip(String value, String label) {
    final active = _filter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () => setState(() => _filter = value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          decoration: BoxDecoration(
            color: active ? ThemeService.primaryColor : ThemeService.primaryColor.withOpacity(0.12),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: active ? Colors.white : ThemeService.primaryColor,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUnifiedList(Color surfaceColor) {
    final items = <Map<String, dynamic>>[];

    if (_filter == 'all' || _filter == 'dms') {
      for (final u in _users) items.add({...u, '_type': 'dm'});
    }
    if (_filter == 'all' || _filter == 'groups') {
      for (final g in _groups) items.add({...g, '_type': 'group'});
    }
    if (_filter == 'all' || _filter == 'channels') {
      for (final c in _channels) items.add({...c, '_type': 'channel'});
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: items.isEmpty ? _buildChatListEmpty() : _buildList(items, surfaceColor),
    );
  }

  Widget _buildChatListEmpty() {
    final isLoading = (_filter == 'all' || _filter == 'groups')   && _loadingGroups
                   || (_filter == 'all' || _filter == 'channels') && _loadingChannels
                   || (_filter == 'all' || _filter == 'dms')      && _loadingUsers;
    if (isLoading) {
      return const Center(key: ValueKey('loading'), child: CircularProgressIndicator());
    }
    final searching = _searchController.text.trim().isNotEmpty;
    return ListView(
      key: ValueKey('empty_$searching'),
      children: [
        const SizedBox(height: 80),
        Center(child: Icon(
          searching ? Icons.search_off : Icons.chat_bubble_outline,
          size: 64, color: Colors.grey)),
        const SizedBox(height: 12),
        Center(child: Text(
          searching ? 'Ничего не найдено' : 'Нет чатов',
          style: TextStyle(color: Colors.grey[600], fontSize: 16))),
        if (!searching) ...[
          const SizedBox(height: 8),
          Center(child: Text(
            'Найдите группы и каналы через поиск',
            style: TextStyle(color: Colors.grey[500], fontSize: 13))),
        ],
      ],
    );
  }

  Widget _buildList(List<Map<String, dynamic>> items, Color surfaceColor) {
    return ListView.separated(
      key: const ValueKey('list'),
      controller: _listScroll,
      padding: const EdgeInsets.only(bottom: 80),
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
      itemBuilder: (context, index) => _AnimatedChatItem(
        key: ValueKey(_itemKey(items[index])),
        delay: Duration(milliseconds: (index * 25).clamp(0, 250)),
        child: _buildChatItem(items[index], surfaceColor),
      ),
    );
  }

  Widget _buildChatItem(Map<String, dynamic> item, Color surfaceColor) {
    final type = item['_type'] as String;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    String name;
    String preview;
    int unread;
    bool isOnline = false;
    bool isPublic = true;
    bool isMember = false;
    IconData typeIcon;
    Color avatarColor;

    if (type == 'dm') {
      name = item['username'] as String? ?? '';
      isOnline = item['is_online'] == true;
      preview = _dmLastPreview[name] ?? '';
      unread = _dmUnread[name] ?? 0;
      typeIcon = Icons.person;
      avatarColor = ThemeService.accentViolet;
    } else if (type == 'group') {
      name = item['name'] as String? ?? '';
      isPublic = item['is_public'] == true;
      isMember = _asMember(item);
      final id = (item['id'] as num?)?.toInt() ?? -1;
      preview = _groupLastPreview[id] ?? '';
      unread = _groupUnread[id] ?? 0;
      typeIcon = Icons.group;
      avatarColor = const Color(0xFF34C759);
    } else {
      name = item['name'] as String? ?? '';
      isPublic = item['is_public'] == true;
      isMember = _asMember(item);
      final id = (item['id'] as num?)?.toInt() ?? -1;
      preview = _channelLastPreview[id] ?? '';
      unread = _channelUnread[id] ?? 0;
      typeIcon = Icons.campaign;
      avatarColor = const Color(0xFF007AFF);
    }

    final isSelected = _selectedItemKey == _itemKey(item);
    final selectedBg = isDark
        ? ThemeService.primaryColor.withOpacity(0.18)
        : ThemeService.primaryColor.withOpacity(0.10);

    return Material(
      color: isSelected ? selectedBg : surfaceColor,
      child: InkWell(
        onTap: () => _openChat(item, type),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              // Avatar
              Stack(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: avatarColor.withOpacity(0.15),
                    child: name.isNotEmpty
                        ? Text(name[0].toUpperCase(),
                            style: TextStyle(color: avatarColor, fontWeight: FontWeight.bold, fontSize: 18))
                        : Icon(typeIcon, color: avatarColor),
                  ),
                  if (type == 'dm' && isOnline)
                    Positioned(
                      right: 0, bottom: 0,
                      child: Container(
                        width: 12, height: 12,
                        decoration: BoxDecoration(
                          color: const Color(0xFF34C759),
                          shape: BoxShape.circle,
                          border: Border.all(color: surfaceColor, width: 2),
                        ),
                      ),
                    ),
                  if (type != 'dm' && !isPublic)
                    Positioned(
                      right: -2, bottom: -2,
                      child: Icon(Icons.lock, size: 13, color: Colors.grey[500]),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              // Name + preview
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                      style: TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 16,
                        // Dim non-member search results slightly
                        color: (type != 'dm' && !isMember)
                            ? (isDark ? Colors.grey[400] : Colors.grey[700])
                            : null,
                      ),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            type == 'dm' && (_usersTyping[name] == true)
                                ? 'печатает...'
                                : preview.isNotEmpty ? preview
                                : type == 'group'
                                    ? (isMember ? 'Группа' : 'Публичная группа')
                                    : type == 'channel'
                                        ? (isMember ? 'Канал' : 'Публичный канал')
                                        : 'Нет сообщений',
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: (_usersTyping[name] == true)
                                  ? ThemeService.primaryColor
                                  : isDark ? Colors.grey[500] : Colors.grey[500],
                              fontStyle: (_usersTyping[name] == true)
                                  ? FontStyle.italic : FontStyle.normal,
                            ),
                          ),
                        ),
                        if (unread > 0)
                          Container(
                            margin: const EdgeInsets.only(left: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: ThemeService.primaryColor,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text('$unread',
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              // Join button for non-member search results
              if (type != 'dm' && !isMember) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => _openChat(item, type),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: ThemeService.primaryColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: ThemeService.primaryColor.withOpacity(0.4)),
                    ),
                    child: Text(
                      type == 'group' ? 'Вступить' : 'Подписаться',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: ThemeService.primaryColor,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _openChat(Map<String, dynamic> item, String type) {
    final isWide = MediaQuery.of(context).size.width >= 700;
    final key = _itemKey({...item, '_type': type});

    Widget? screen;
    if (type == 'dm') {
      screen = ChatScreen(currentUser: widget.username, otherUser: item['username'] as String);
    } else if (type == 'group') {
      final isMember = _asMember(item);
      final isPublic = item['is_public'] == true;
      if (!isMember && !isPublic) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Группа приватная')));
        return;
      }
      if (!isMember && isPublic) {
        _api.joinGroup(_token!, (item['id'] as num).toInt()).then((_) => _loadGroups());
      }
      screen = GroupsChatScreen(
        groupId: (item['id'] as num).toInt(),
        groupName: item['name'] as String? ?? '',
        encryptionMode: item['encryption_mode'] as String? ?? 'per_participant',
      );
    } else {
      final isMember = _asMember(item);
      final isPublic = item['is_public'] == true;
      if (!isMember && !isPublic) {
        _showInviteCodeDialog((item['id'] as num).toInt());
        return;
      }
      if (!isMember && isPublic) {
        _api.joinChannel(_token!, (item['id'] as num).toInt()).then((_) => _loadChannels());
      }
      screen = Scaffold(
        appBar: AppBar(title: Text(item['name'] ?? 'Канал')),
        body: ChannelsEncryptedScreen(initialChannelId: (item['id'] as num).toInt()),
      );
    }

    if (isWide) {
      setState(() => _selectedItemKey = key);
      _detailPanelKey.currentState?.openScreen(screen!);
    } else {
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen!));
    }
  }

  void _showNewChatMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => Material(
        color: Theme.of(context).bottomSheetTheme.backgroundColor ?? Theme.of(context).cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey[400], borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 16),
              ListTile(
              leading: const CircleAvatar(backgroundColor: Color(0xFF007AFF),
                child: Icon(Icons.person, color: Colors.white)),
              title: const Text('Новое сообщение', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Написать другу'),
              onTap: () { Navigator.pop(context); setState(() => _filter = 'dms'); },
            ),
            ListTile(
              leading: const CircleAvatar(backgroundColor: Color(0xFF34C759),
                child: Icon(Icons.group_add, color: Colors.white)),
              title: const Text('Создать группу', style: TextStyle(fontWeight: FontWeight.w600)),
              onTap: () { Navigator.pop(context); _createGroupDialog(); },
            ),
            ListTile(
              leading: CircleAvatar(backgroundColor: ThemeService.primaryColor,
                child: const Icon(Icons.campaign, color: Colors.white)),
              title: const Text('Создать канал', style: TextStyle(fontWeight: FontWeight.w600)),
              onTap: () { Navigator.pop(context); _createChannelDialog(); },
            ),
            ListTile(
              leading: const CircleAvatar(backgroundColor: Colors.orange,
                child: Icon(Icons.person_add, color: Colors.white)),
              title: const Text('Добавить друга', style: TextStyle(fontWeight: FontWeight.w600)),
              onTap: () async {
                Navigator.pop(context);
                final ctrl = TextEditingController();
                await showDialog(context: context,
                  builder: (dCtx) => AlertDialog(
                    title: const Text('Добавить друга'),
                    content: TextField(controller: ctrl,
                      decoration: const InputDecoration(hintText: 'Имя пользователя')),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text('Отмена')),
                      TextButton(onPressed: () async {
                        final u = ctrl.text.trim();
                        if (_token == null || u.isEmpty) return;
                        final ok = await _api.sendFriendRequest(_token!, u);
                        Navigator.pop(dCtx);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(ok ? 'Заявка отправлена' : 'Не удалось отправить')));
                        _loadFriendRequestsCount();
                      }, child: const Text('Отправить')),
                    ],
                  ));
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
      ),
    );
  }

  // ── Legacy helpers still used by drawer ───────────────────────────────────
  Widget _buildOldHeader(BuildContext context) {
    // unused — kept to avoid breaking drawer references during transition
    return const SizedBox.shrink();
  }

  // Unused — removed old tab UI
  Widget _legacyPlaceholder(BuildContext context) {
    return const SizedBox.shrink();
  }

  Widget _wrapRefresh(Widget child, ScrollController controller, Future<void> Function() onRefresh) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: PrimaryScrollController(
        controller: controller,
        child: child,
      ),
    );
  }

  Widget _buildUsersTab() {
    if (_loadingUsers) return const Center(child: CircularProgressIndicator());
    if (_users.isEmpty) {
      return _buildEmptyState('Нет пользователей найдено');
    }
    return ListView.builder(
      itemCount: _users.length,
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 80),
      itemBuilder: (context, index) {
        final u = _users[index];
        final bool isOnline = u['is_online'] == true;
        final username = u['username'] as String;
        return ThemedCard(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ChatScreen(currentUser: widget.username, otherUser: username),
              ),
            );
          },
          child: Row(
            children: [
              Stack(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: ThemeService.avatarBgSoft,
                    child: Text(
                      username.substring(0, 1).toUpperCase(),
                      style: TextStyle(
                        color: ThemeService.accentViolet,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: isOnline ? ThemeService.statusOnline : ThemeService.statusOffline,
                        shape: BoxShape.circle,
                        border: Border.all(color: ThemeService.white, width: 2),
                      ),
                    ),
                  )
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      username,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    const SizedBox(height: 4),
                    Builder(
                      builder: (ctx) {
                        final preview = (_dmLastPreview[username] ?? '').trim();
                        final isTyping = _usersTyping[username] == true;
                        final statusText = isOnline ? 'Онлайн' : 'Офлайн';
                        final textColor = Theme.of(context).brightness == Brightness.dark
                            ? ThemeService.textDarkSecondary
                            : ThemeService.textSecondary;
                        
                        print('🎨 [UnifiedHome] Building UI for user: $username');
                        print('   - isTyping: $isTyping');
                        print('   - _usersTyping[$username]: ${_usersTyping[username]}');
                        print('   - preview: "$preview"');
                        
                        // Show typing indicator if user is typing
                        if (isTyping) {
                          print('   ✅ Showing typing indicator for $username');
                          return Row(
                            children: [
                              Icon(
                                Icons.edit,
                                size: 14,
                                color: ThemeService.accentViolet,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'печатает...',
                                style: TextStyle(
                                  color: ThemeService.accentViolet,
                                  fontStyle: FontStyle.italic,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          );
                        }
                        
                        print('   ❌ Not showing typing indicator, showing status instead');
                        
                        return Row(
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isOnline ? Icons.circle : Icons.circle_outlined,
                                  size: 10,
                                  color: isOnline ? ThemeService.statusOnline : ThemeService.statusOffline,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  statusText,
                                  style: TextStyle(color: textColor),
                                ),
                              ],
                            ),
                            if (preview.isNotEmpty) ...[
                              const SizedBox(width: 12),
                              Container(
                                constraints: const BoxConstraints(maxWidth: 180),
                                child: Text(
                                  preview,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.75),
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if ((_dmUnread[username] ?? 0) > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: ThemeService.badgeUnreadBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${_dmUnread[username]}',
                        style: const TextStyle(
                          color: ThemeService.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildChannelsTab() {
    if (_loadingChannels) return const Center(child: CircularProgressIndicator());
    if (_channels.isEmpty) {
      return _buildEmptyState('Нет каналов найдено');
    }
    return ListView.builder(
      itemCount: _channels.length,
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 80),
      itemBuilder: (context, index) {
        final ch = _channels[index];
        final bool isMember = _asMember(ch);
        final bool isPublic = ch['is_public'] == true;
        return ThemedCard(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: Text(ch['name'] ?? 'Канал')),
                  body: ChannelsEncryptedScreen(initialChannelId: ch['id'] as int),
                ),
              ),
            );
          },
          child: Row(
            children: [
              Stack(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: ThemeService.avatarBgSoft,
                    child: Icon(Icons.campaign, color: ThemeService.accentViolet),
                  ),
                  if (!isPublic)
                    const Positioned(
                      right: -2,
                      bottom: -2,
                      child: Icon(Icons.lock, size: 14, color: ThemeService.statusOffline),
                    ),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ch['name'] ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    const SizedBox(height: 4),
                    if ((_channelLastPreview[ch['id'] as int? ?? -1] ?? '').toString().isNotEmpty) ...[
                      Text(
                        (_channelLastPreview[ch['id'] as int] ?? '').trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface.withOpacity(0.75),
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        ThemedStatusChip(
                          text: isPublic ? 'Публичный' : 'Приватный',
                          color: isPublic ? ThemeService.chipPublicBg : ThemeService.chipPrivateBg,
                        ),
                        if ((_channelUnread[ch['id'] as int? ?? -1] ?? 0) > 0)
                          ThemedStatusChip(
                            text: 'новые',
                            color: ThemeService.badgeUnreadBg,
                          ),
                        if (isMember)
                          ThemedStatusChip(
                            text: 'Вы участник',
                            color: ThemeService.chipMemberBg,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _buildChannelActions(ch, isMember, isPublic),
            ],
          ),
        );
      },
    );
  }

  Widget _buildGroupsTab() {
    if (_loadingGroups) return const Center(child: CircularProgressIndicator());
    if (_groups.isEmpty) {
      return _buildEmptyState('Нет групп найдено');
    }
    return ListView.builder(
      itemCount: _groups.length,
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 80),
      itemBuilder: (context, index) {
        final g = _groups[index];
        final bool isMember = _asMember(g);
        final bool isPublic = g['is_public'] == true;
        return ThemedCard(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => GroupsChatScreen(
                  groupId: g['id'] as int,
                  groupName: g['name'] as String? ?? 'Группа',
                  encryptionMode: g['encryption_mode'] as String? ?? 'per_participant',
                ),
              ),
            );
          },
          child: Row(
            children: [
              Stack(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: ThemeService.avatarBgSoft,
                    child: Icon(Icons.group, color: ThemeService.accentViolet),
                  ),
                  if (!isPublic)
                    const Positioned(
                      right: -2,
                      bottom: -2,
                      child: Icon(Icons.lock, size: 14, color: ThemeService.statusOffline),
                    ),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      g['name'] ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    const SizedBox(height: 4),
                    if ((_groupLastPreview[g['id'] as int? ?? -1] ?? '').toString().isNotEmpty) ...[
                      Text(
                        (_groupLastPreview[g['id'] as int] ?? '').trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface.withOpacity(0.75),
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        ThemedStatusChip(
                          text: isPublic ? 'Публичная' : 'Приватная',
                          color: isPublic ? ThemeService.chipPublicBg : ThemeService.chipPrivateBg,
                        ),
                        if ((_groupUnread[g['id'] as int? ?? -1] ?? 0) > 0)
                          ThemedStatusChip(
                            text: 'новые',
                            color: ThemeService.badgeUnreadBg,
                          ),
                        if (isMember)
                          ThemedStatusChip(
                            text: 'Вы участник',
                            color: ThemeService.chipMemberBg,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _buildGroupActions(g, isMember),
            ],
          ),
        );
      },
    );
  }

  Widget _buildChannelActions(Map<String, dynamic> ch, bool isMember, bool isPublic) {
    if (!isMember && isPublic) {
      return ThemedButton(
        text: 'Вступить',
        width: 80,
        onPressed: () async {
          if (_token == null) return;
          final ok = await _api.joinChannel(_token!, ch['id'] as int);
          if (ok) _loadChannels(query: _searchController.text.trim());
        },
      );
    } else if (isMember) {
      return Icon(Icons.check_circle, color: ThemeService.statusOnline);
    } else if (!isPublic) {
      return ThemedButton(
        text: 'Есть код?',
        isSecondary: true,
        width: 90,
        onPressed: () => _showInviteCodeDialog(ch['id'] as int),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildGroupActions(Map<String, dynamic> g, bool isMember) {
    if (!isMember) {
      return ThemedButton(
        text: 'Вступить',
        width: 80,
        onPressed: () async {
          if (_token == null) return;
          final ok = await _api.joinGroup(_token!, g['id'] as int);
          if (ok) _loadGroups(query: _searchController.text.trim());
        },
      );
    } else {
      return Icon(Icons.check_circle, color: ThemeService.statusOnline);
    }
  }

  void _showInviteCodeDialog(int channelId) async {
    if (_token == null) return;
    final codeCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.vpn_key, color: ThemeService.primaryColor),
            const SizedBox(width: 12),
            const Text('Вступить по приглашению'),
          ],
        ),
        content: ThemedTextField(
          controller: codeCtrl,
          hintText: 'Введите код приглашения',
          prefixIcon: Icons.key,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx),
            child: const Text('Отмена'),
          ),
          ThemedButton(
            text: 'Вступить',
            width: 100,
            onPressed: () async {
              final code = codeCtrl.text.trim();
              if (code.isEmpty) return;
              final resp = await _api.joinChannelWithInvite(_token!, code);
              Navigator.pop(dCtx);
              final ok = resp != null && (resp['status'] == 'joined');
              if (ok) {
                _loadChannels(query: _searchController.text.trim());
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Вы присоединились к каналу'))
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Неверное или просроченное приглашение'))
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(String text) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.inbox_outlined, size: 64, color: Colors.grey),
          const SizedBox(height: 12),
          Text(text, style: TextStyle(color: Colors.grey[600], fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Future<void> _initializeWebSocket() async {
    try {
      print('UnifiedHomeScreen: Initializing WebSocket...');
      
      // Load token if not already loaded
      if (_token == null) {
        await _storage.loadCurrentAccount();
        _token = await _storage.getToken();
        print('UnifiedHomeScreen: Token loaded: ${_token != null ? "✓" : "✗"}');
      }
      
      final websocketService = _api.websocket;
      
      // Connect and wait until actually connected (waitForConnection is called inside connect())
      if (!websocketService.connected) {
        print('UnifiedHomeScreen: Connecting to WebSocket...');
        await websocketService.connect();
        print('UnifiedHomeScreen: WebSocket connected: ${websocketService.connected}');
      }

      // Authenticate (always re-authenticate to handle account switches & server restarts)
      if (_token != null) {
        print('UnifiedHomeScreen: Authenticating WebSocket for ${widget.username}...');
        await websocketService.authenticate(_token!, widget.username);
        print('UnifiedHomeScreen: WebSocket authenticated for ${widget.username}');
        
        // Setup callbacks for friend requests
        websocketService.onFriendRequestReceived = _handleFriendRequestReceived;
        websocketService.onFriendRequestResponse = _handleFriendRequestResponse;
        
        // Setup typing indicator callback
        websocketService.onUserTyping = (username, typingTo, isTyping) {
          print('🔔 [UnifiedHome] Typing event received:');
          print('   - username: $username');
          print('   - typingTo: $typingTo');
          print('   - isTyping: $isTyping');
          print('   - current user: ${widget.username}');
          print('   - condition check: typingTo ($typingTo) == widget.username (${widget.username}) = ${typingTo == widget.username}');
          
          // Check if the typing event is addressed to the current user
          if (typingTo == widget.username) {
            print('   ✅ Condition passed, updating state');
            if (!mounted) {
              print('   ❌ Widget not mounted, skipping setState');
              return;
            }
            setState(() {
              if (isTyping) {
                _usersTyping[username] = true;
                print('   ✅ Added $username to typing users');
                print('   - Updated _usersTyping: $_usersTyping');
              } else {
                _usersTyping.remove(username);
                print('   ✅ Removed $username from typing users');
                print('   - Updated _usersTyping: $_usersTyping');
              }
            });
            
            // Force a rebuild after 100ms to ensure UI updates
            Future.delayed(const Duration(milliseconds: 100), () {
              if (mounted) {
                setState(() {
                  print('   🔄 Forcing UI rebuild for typing indicator');
                });
              }
            });
          } else {
            print('   ❌ Condition failed: event not for this user (typingTo: $typingTo, current: ${widget.username})');
          }
        };
        
        // Listen to friends data changes and update UI
        websocketService.friends.addListener(_onFriendsDataChanged);
        
        // Listen to message changes to update contact list with previews and unread counts
        _wsMessagesListener = () {
          if (mounted) _loadUsers(query: _searchController.text.trim());
        };
        websocketService.messages.addListener(_wsMessagesListener!);

        // Refresh groups/channels immediately when WS data arrives (sync, no HTTP)
        _wsGroupsListener = () => _syncGroupsFromWS();
        websocketService.groups.addListener(_wsGroupsListener!);

        _wsChannelsListener = () => _syncChannelsFromWS();
        websocketService.channels.addListener(_wsChannelsListener!);

        // onUpdate callback
        websocketService.onNewMessage = (messageData) {
          if (mounted) {
            _loadUsers(query: _searchController.text.trim());
            _loadFriendRequestsCount();
          }
        };

        // Load initial data
        websocketService.getFriendRequests();
        websocketService.getFriends();
        websocketService.getAllUsers();
        websocketService.getChannels();
        websocketService.getGroups();
      }
      
    } catch (e) {
      print('UnifiedHomeScreen: WebSocket initialization error: $e');
    }
  }

  void _handleFriendRequestReceived(Map<String, dynamic> requestData) {
    print('UnifiedHomeScreen: Friend request received from ${requestData['from_user'] ?? ''}');
    
    // Update friend requests count
    setState(() {
      _incomingFriendRequests = (_incomingFriendRequests) + 1;
    });
    
    // Could show a notification here
  }

  void _handleFriendRequestResponse(Map<String, dynamic> responseData) {
    print('UnifiedHomeScreen: Friend request response: ${responseData['action'] ?? ''}');
    
    // Refresh users list if friend was accepted
    if (responseData['action'] == 'accept') {
      _loadUsers();
    }
  }

  void _onFriendsDataChanged() {
    print('UnifiedHomeScreen: Friends data changed, refreshing UI...');
    if (mounted) {
      _loadUsers();
    }
  }

  @override
  void dispose() {
    // Remove listeners
    final websocketService = _api.websocket;
    websocketService.friends.removeListener(_onFriendsDataChanged);
    
    if (_wsMessagesListener != null) {
      websocketService.messages.removeListener(_wsMessagesListener!);
    }
    if (_wsGroupsListener != null) {
      websocketService.groups.removeListener(_wsGroupsListener!);
    }
    if (_wsChannelsListener != null) {
      websocketService.channels.removeListener(_wsChannelsListener!);
    }
    
    // Clear callbacks
    websocketService.onNewMessage = null;
    websocketService.onFriendRequestReceived = null;
    websocketService.onFriendRequestResponse = null;
    websocketService.onUserTyping = null;
    
    _searchController.dispose();
    _listScroll.dispose();
    super.dispose();
  }

  // Определяет контрастный цвет текста на основе яркости фонового цвета
  Color _getContrastTextColor(Color backgroundColor) {
    // Рассчитываем относительную яркость цвета
    final luminance = backgroundColor.computeLuminance();
    // Если цвет светлый (яркость > 0.5), используем темный текст
    // Если цвет темный (яркость <= 0.5), используем светлый текст
    return luminance > 0.5 ? ThemeService.textPrimary : ThemeService.white;
  }

  Widget _buildSideDrawer() {
    final username = widget.username;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? ThemeService.white : ThemeService.textPrimary;
    final textColorSecondary = isDark ? ThemeService.white70 : ThemeService.textSecondary;
    final iconColor = isDark ? ThemeService.white70 : ThemeService.textSecondary;
    final dividerColor = isDark ? ThemeService.white24 : ThemeService.textLight.withOpacity(0.3);
    
    return Drawer(
      width: 300,
      backgroundColor: ThemeService.transparent,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: Theme.of(context).brightness == Brightness.dark
                ? ThemeService.backgroundDarkGradient
                : ThemeService.backgroundLightGradient,
          ),
        ),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: isDark 
                            ? ThemeService.translucentWhite(0.12)
                            : ThemeService.translucentBlack(0.08),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          username.isNotEmpty ? username.substring(0, 1).toUpperCase() : '?',
                          style: TextStyle(
                            color: textColor, 
                            fontSize: 20, 
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            username, 
                            style: TextStyle(
                              color: textColor, 
                              fontSize: 18, 
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Secure Messenger', 
                            style: TextStyle(
                              color: textColorSecondary, 
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                ),
              ),
              Divider(color: dividerColor, height: 1),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    _drawerItem(icon: Icons.person_outline, label: 'Мой профиль', onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileManagerScreen()));
                    }),
                    _drawerItem(icon: Icons.account_balance_wallet_outlined, label: 'Кошелёк', onTap: () {
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Скоро доступно')));
                    }),
                    Divider(color: dividerColor, height: 1),
                    _drawerItem(icon: Icons.campaign_outlined, label: 'Создать канал', onTap: () {
                      Navigator.pop(context);
                      _createChannelDialog();
                    }),
                    _drawerItem(icon: Icons.group_add_outlined, label: 'Создать группу', onTap: () {
                      Navigator.pop(context);
                      _createGroupDialog();
                    }),
                    _drawerItem(icon: Icons.person_add_alt_1_outlined, label: 'Добавить друга', onTap: () async {
                      Navigator.pop(context);
                      final controller = TextEditingController();
                      await showDialog(
                        context: context,
                        builder: (dCtx) => AlertDialog(
                          title: const Text('Добавить друга'),
                          content: TextField(
                            controller: controller,
                            decoration: const InputDecoration(hintText: 'Имя пользователя'),
                          ),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text('Отмена')),
                            TextButton(
                              onPressed: () async {
                                final u = controller.text.trim();
                                if (_token == null || u.isEmpty) return;
                                final ok = await _api.sendFriendRequest(_token!, u);
                                Navigator.pop(dCtx);
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'Заявка отправлена' : 'Не удалось отправить заявку')));
                                _loadFriendRequestsCount();
                              },
                              child: const Text('Отправить'),
                            ),
                          ],
                        ),
                      );
                    }),
                    _drawerItem(icon: Icons.contacts_outlined, label: 'Контакты', badgeCount: _incomingFriendRequests, onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const FriendRequestsScreen()),
                      ).then((_) => _loadFriendRequestsCount());
                    }),
                    _drawerItem(icon: Icons.call_outlined, label: 'Звонки', onTap: () {
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Calls are coming soon')));
                    }),
                    _drawerItem(icon: Icons.bookmark_border, label: 'Избранное', onTap: () {
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Favorites are coming soon')));
                    }),
                    _drawerItem(icon: Icons.settings_outlined, label: 'Настройки', onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));
                    }),
                    const SizedBox(height: 12),
                    _drawerItem(icon: Icons.person_add_alt_1_outlined, label: 'Пригласить друзей', onTap: () async {
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invite link copied')));
                    }),
                    _drawerItem(icon: Icons.rocket_launch_outlined, label: 'Возможности Private Messenger', onTap: () {
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Opening features')));
                    }),
                  ],
                ),
              ),
              Divider(color: dividerColor, height: 1),
              _drawerItem(icon: Icons.logout, label: 'Выйти', onTap: () async {
                await _storage.clearAll();
                if (!mounted) return;
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (_) => const AuthScreen()),
                  (route) => false,
                );
              }),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _drawerItem({required IconData icon, required String label, int badgeCount = 0, required VoidCallback onTap}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? ThemeService.white : ThemeService.textPrimary;
    final iconColor = isDark ? ThemeService.white70 : ThemeService.textSecondary;
    
    return Theme(
      data: Theme.of(context).copyWith(
        splashColor: ThemeService.primaryColor.withOpacity(0.2),
        highlightColor: ThemeService.primaryColor.withOpacity(0.1),
      ),
      child: ListTile(
        leading: Icon(icon, color: iconColor),
        title: Row(
          children: [
            Expanded(
              child: Text(
                label, 
                style: TextStyle(
                  color: textColor, 
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (badgeCount > 0) _CountBadge(count: badgeCount),
          ],
        ),
        onTap: onTap,
        dense: false,
        horizontalTitleGap: 8,
        iconColor: iconColor,
        visualDensity: const VisualDensity(vertical: -1),
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  final int count;
  const _CountBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    final text = count > 99 ? '99+' : '$count';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
      decoration: BoxDecoration(
        color: ThemeService.badgeUnreadBg,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(color: ThemeService.translucentBlack(0.15), blurRadius: 4, offset: const Offset(0, 2)),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        style: TextStyle(color: ThemeService.white, fontSize: 10, fontWeight: FontWeight.w700),
        textAlign: TextAlign.center,
      ),
    );
  }
}

enum _SidebarAction { editProfile, settings, logout }

// Thin wrapper so Settings can be pushed into the desktop right-panel Navigator
class _DesktopSettingsWrapper extends StatelessWidget {
  const _DesktopSettingsWrapper();

  @override
  Widget build(BuildContext context) {
    return const SettingsScreen();
  }
}

// ── Stable right-panel host ───────────────────────────────────────────────────
// The Navigator key lives INSIDE _DetailPanelState so it never moves in the
// element tree when the parent rebuilds (theme change, typing update, etc.).
// onGenerateRoute is a static method → stable reference, no route reprocessing.
class _DetailPanel extends StatefulWidget {
  const _DetailPanel({super.key});

  @override
  State<_DetailPanel> createState() => _DetailPanelState();
}

class _DetailPanelState extends State<_DetailPanel> {
  Widget? _screen;

  void openScreen(Widget screen) {
    setState(() => _screen = screen);
  }

  void _close() => setState(() => _screen = null);

  @override
  Widget build(BuildContext context) {
    final screen = _screen;
    // No inner Navigator with single route — use pages API so pop never leaves
    // history empty (fixes '_history.isNotEmpty' on desktop).
    final Widget child;
    if (screen == null) {
      child = const KeyedSubtree(key: ValueKey('welcome'), child: _WelcomePane());
    } else {
      child = KeyedSubtree(
        key: ValueKey(screen.hashCode),
        child: Navigator(
          pages: [MaterialPage(child: screen)],
          onPopPage: (route, result) {
            if (!route.didPop(result)) return false;
            _close();
            return true;
          },
        ),
      );
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: child,
      ),
      child: child,
    );
  }
}

// ── Animated list item wrapper ────────────────────────────────────────────────
// Fades + slides in when first inserted into the list. Re-uses cached state on
// subsequent rebuilds so items don't re-animate on every parent setState().
class _AnimatedChatItem extends StatefulWidget {
  final Widget child;
  final Duration delay;
  const _AnimatedChatItem({super.key, required this.child, this.delay = Duration.zero});

  @override
  State<_AnimatedChatItem> createState() => _AnimatedChatItemState();
}

class _AnimatedChatItemState extends State<_AnimatedChatItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );
  late final Animation<double> _opacity =
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, 0.12),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.delay, () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}

// ── Welcome placeholder ────────────────────────────────────────────────────────
class _WelcomePane extends StatelessWidget {
  const _WelcomePane();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: PresetService().current,
      builder: (context, preset, _) {
        final isDark = preset.brightness == Brightness.dark;
        return Scaffold(
          backgroundColor: preset.backgroundBottom,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: ThemeService.primaryColor.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.lock_outline_rounded, size: 40, color: ThemeService.primaryColor),
            ),
            const SizedBox(height: 20),
            Text(
              'Private Messenger',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : const Color(0xFF1A1A1A),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Выберите чат слева',
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.grey[500] : Colors.grey[600],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Сообщения зашифрованы end-to-end',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.grey[600] : Colors.grey[500],
              ),
            ),
          ],
        ),
      ),
        );
      },
    );
  }
}


