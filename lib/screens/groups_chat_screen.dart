import 'profile_screen.dart';
import 'package:flutter/material.dart';
import '../services/theme_service.dart';
import 'dart:async';
import 'dart:typed_data';
import '../services/api_service.dart';
import '../services/storage_service.dart';
import '../services/crypto_service.dart';
import '../services/notification_service.dart';
import '../widgets/reaction_picker.dart';
import '../widgets/message_bubble.dart';
import 'package:flutter/services.dart';
import 'group_management_screen.dart';

class GroupsChatScreen extends StatefulWidget {
  final int groupId;
  final String groupName;
  final String encryptionMode; // 'per_participant' | 'shared_key'
  const GroupsChatScreen({
    super.key,
    required this.groupId,
    required this.groupName,
    this.encryptionMode = 'per_participant',
  });

  @override
  State<GroupsChatScreen> createState() => _GroupsChatScreenState();
}

class _GroupsChatScreenState extends State<GroupsChatScreen> with TickerProviderStateMixin {
  final ApiService _api = ApiService();
  final StorageService _storage = StorageService();
  final CryptoService _crypto = CryptoService();
  String? _token;
  String? _username;
  List<Map<String, dynamic>> _messages = [];
  // Decryption cache to avoid re-decrypting on every rebuild
  final Map<String, String> _decryptedCache = {};
  String? _lastMessagesFingerprint;
  final TextEditingController _controller = TextEditingController();
  final ScrollController _inputScrollController = ScrollController();
  bool _isMember = false;
  bool _isSending = false;
  final ScrollController _scrollController = ScrollController();
  Timer? _refreshTimer;
  String? _pinnedText;
  late AnimationController _sendAnimationController;
  // Caches to improve performance
  List<String> _cachedMembers = [];
  DateTime? _membersFetchedAt;
  final Map<String, String> _pubKeyPemCache = {};
  
  // Listener references for proper cleanup
  VoidCallback? _membersListener;
  VoidCallback? _messagesListener;

  // Отслеживание показанных уведомлений для избежания дублирования
  final Set<int> _notifiedMessageIds = {};

  // Reply state
  Map<String, dynamic>? _replyingTo;

  // shared_key mode state
  // Map<keyVersion, aesKeyBytes> — populated from secure storage / server
  final Map<int, Uint8List> _groupKeys = {};
  int _currentKeyVersion = 1;
  
  String _formatTime(String? timestamp) {
    if (timestamp == null || timestamp.isEmpty) return '';
    try {
      final dt = DateTime.parse(timestamp).toLocal();
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      return '$hh:$mm';
    } catch (_) {
      return '';
    }
  }

  @override
  void initState() {
    super.initState();
    _sendAnimationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _init();
    // Warm-up: pre-load private key once to avoid repeated secure storage reads during decryption
    // (private key is fetched in _decrypt on first need)
  }

  Future<void> _init() async {
    _token = await _storage.getToken();
    _username = await _storage.getUsername();
    final ws = ApiService().websocket;
    if (!ws.connected) {
      await ws.connect();
    }
    if (!ws.isAuthenticatedNow) {
      if (_token != null) {
        await ws.authenticate(_token!, _username ?? '');
      } else {
        await ws.waitForAuthenticated();
      }
    }
    // Join and get members/messages via WS
    ws.joinGroup(widget.groupId);
    ws.getGroupMembers(widget.groupId);
    ws.getGroupMessages(widget.groupId);
    // Resolve membership immediately (HTTP) so send button is enabled
    await _checkMembership();

    // Leave chat if kicked or banned
    ws.onKickedFromGroup = (gid) {
      if (!mounted || gid != widget.groupId) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Вас удалили из группы')));
      Navigator.of(context).popUntil((r) => r.isFirst);
    };
    ws.onBannedFromGroup = (gid, reason) {
      if (!mounted || gid != widget.groupId) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Вас забанили${reason.isNotEmpty ? ": $reason" : ""}')));
      Navigator.of(context).popUntil((r) => r.isFirst);
    };

    // shared_key: load cached keys from secure storage, then fetch from server
    if (widget.encryptionMode == 'shared_key') {
      await _loadGroupKeysFromStorage();
      ws.getGroupKeys(widget.groupId);

      ws.onGroupKeysReceived = (groupId, keys) async {
        if (groupId != widget.groupId) return;
        await _storeAndDecryptGroupKeys(keys);
      };

      ws.onGroupKeysAvailable = (groupId, keyVersion) async {
        if (groupId != widget.groupId) return;
        ws.getGroupKeys(widget.groupId);
      };

      // When a new member requests keys, and we have them — distribute
      ws.onGroupKeyRequested = (groupId, requester, requesterPublicKey, maxVersion) async {
        if (groupId != widget.groupId) return;
        if (_groupKeys.isEmpty) return;
        final pub = _crypto.importPublicKeyFromPem(requesterPublicKey);
        if (pub == null) return;
        final keyEntries = <Map<String, String>>[];
        for (final entry in _groupKeys.entries) {
          final enc = _crypto.encryptAESKeyWithRSA(entry.value, pub);
          keyEntries.add({'username': requester, 'encrypted_key': enc, 'key_version_hint': entry.key.toString()});
        }
        for (int ver in _groupKeys.keys) {
          final enc = _crypto.encryptAESKeyWithRSA(_groupKeys[ver]!, pub);
          ws.distributeGroupKeys(
            groupId: groupId,
            keyVersion: ver,
            keys: [{'username': requester, 'encrypted_key': enc}],
          );
        }
      };
    }
    // Listen for live updates — store refs so we can remove them in dispose
    _membersListener = () {
      if (!mounted) return;
      final members = ws.groupMembers.value[widget.groupId] ?? const [];
      setState(() {
        if (_username != null && members.isNotEmpty) {
          _isMember = members.contains(_username);
        }
      });
    };
    _messagesListener = () {
      if (!mounted) return;
      final list = ws.groupMessages.value[widget.groupId] ?? const [];
      _preDecryptMessages(list.map((e) => Map<String, dynamic>.from(e)).toList());
      setState(() {
        _messages = list.map((e) => Map<String, dynamic>.from(e)).toList();
      });
      _scrollToBottom();
    };
    ws.groupMembers.addListener(_membersListener!);
    ws.groupMessages.addListener(_messagesListener!);
    await _loadPinned();
  }

  Future<void> _load() async {
    // Kept for pull-to-refresh: just re-fetch via WS
    ApiService().websocket.getGroupMessages(widget.groupId);
  }

  Future<void> _preDecryptMessages(List<Map<String, dynamic>> msgs) async {
    int processedSinceLastSetState = 0;
    for (final m in msgs) {
      final key = _messageKey(m);
      if (_decryptedCache.containsKey(key)) continue;
      final text = await _decrypt(m);
      _decryptedCache[key] = text;
      processedSinceLastSetState++;
      if (processedSinceLastSetState >= 16) {
        processedSinceLastSetState = 0;
        if (!mounted) return;
        setState(() {}); // Incremental UI updates in batches
      }
    }
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _loadGroupKeysFromStorage() async {
    final versions = await _storage.getStoredGroupKeyVersions(widget.groupId);
    for (final v in versions) {
      final key = await _storage.getGroupAesKey(widget.groupId, v);
      if (key != null) {
        _groupKeys[v] = key;
        if (v > _currentKeyVersion) _currentKeyVersion = v;
      }
    }
  }

  Future<void> _storeAndDecryptGroupKeys(List<Map<String, dynamic>> keys) async {
    final privKeyPem = await _storage.getPrivateKey();
    if (privKeyPem == null) return;
    final privKey = _crypto.importPrivateKeyFromPem(privKeyPem);
    if (privKey == null) return;

    for (final entry in keys) {
      final version = (entry['key_version'] as num?)?.toInt() ?? 1;
      final encKeyB64 = entry['encrypted_key'] as String?;
      if (encKeyB64 == null) continue;
      if (_groupKeys.containsKey(version)) continue; // already have it

      try {
        final aesKey = _crypto.decryptAESKeyWithRSA(encKeyB64, privKey);
        _groupKeys[version] = aesKey;
        await _storage.storeGroupAesKey(widget.groupId, version, aesKey);
        if (version > _currentKeyVersion) _currentKeyVersion = version;
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  String _messageKey(Map<String, dynamic> m) {
    final id = m['id'];
    if (id != null) return 'id_$id';
    final ts = m['timestamp']?.toString() ?? '';
    final author = (m['author'] ?? '').toString();
    final encHash = (m['encrypted_message']?.hashCode ?? 0).toString();
    return 'ts_${ts}_a_${author}_h_$encHash';
  }

  Future<void> _checkMembership() async {
    try {
      if (_token == null) return;
      final members = await _api.getGroupMembers(_token!, widget.groupId);
      if (!mounted) return;
      setState(() => _isMember = _username != null && members.contains(_username));
    } catch (_) {
      if (!mounted) return;
      setState(() => _isMember = false);
    }
  }

  Future<List<String>> _ensureMembers() async {
    // Refresh cache every 60 seconds
    final now = DateTime.now();
    if (_cachedMembers.isNotEmpty && _membersFetchedAt != null && now.difference(_membersFetchedAt!).inSeconds < 60) {
      return _cachedMembers;
    }
    if (_token == null) return _cachedMembers;
    try {
      final members = await _api.getGroupMembers(_token!, widget.groupId);
      _cachedMembers = members;
      _membersFetchedAt = now;
      return _cachedMembers;
    } catch (_) {
      return _cachedMembers;
    }
  }

  Future<void> _loadPinned() async {
    final pinned = await _storage.getPinnedGroupMessage(widget.groupId);
    if (!mounted) return;
    setState(() => _pinnedText = pinned?['text'] as String?);
  }

  // Pinning UI removed in redesign; keeping banner support via stored value

  Future<void> _send() async {
    if (_token == null || !_isMember || _isSending) return;
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final replyToId = (_replyingTo?['id'] as num?)?.toInt();
    _controller.clear();
    if (mounted) setState(() { _isSending = true; _replyingTo = null; });
    try {
      final ws = ApiService().websocket;

      if (widget.encryptionMode == 'shared_key') {
        final groupAes = _groupKeys[_currentKeyVersion];
        if (groupAes == null) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Group key not available yet. Please wait.')),
          );
          return;
        }
        final enc = _crypto.encryptMessageWithAES(text, groupAes);
        ws.createGroupMessageSharedKey(
          groupId: widget.groupId,
          encryptedMessage: enc['encryptedMessage']!,
          iv: enc['iv']!,
          keyVersion: _currentKeyVersion,
          replyToMessageId: replyToId,
        );
      } else {
        final members = await _ensureMembers();
        final Set<String> recipients = {
          ...members,
          if (_username != null && _username!.isNotEmpty) _username!,
        };
        if (recipients.isEmpty) return;
        final aes = _crypto.generateAESKey();
        final enc = _crypto.encryptMessageWithAES(text, aes);
        final futures = recipients.map((m) async {
          String? pem = _pubKeyPemCache[m];
          pem ??= await _api.getUserPublicKey(_token!, m);
          if (pem == null) return MapEntry<String, String?>(m, null);
          _pubKeyPemCache[m] = pem;
          final pub = _crypto.importPublicKeyFromPem(pem);
          if (pub == null) return MapEntry<String, String?>(m, null);
          return MapEntry<String, String?>(m, _crypto.encryptAESKeyWithRSA(aes, pub));
        }).toList();
        final results = await Future.wait(futures);
        final Map<String, String> wrapped = {
          for (final e in results) if (e.value != null) e.key: e.value!
        };
        if (wrapped.isEmpty) return;
        ws.createGroupMessage(
          groupId: widget.groupId,
          encryptedMessage: enc['encryptedMessage']!,
          iv: enc['iv']!,
          encryptedAesKeys: wrapped,
          replyToMessageId: replyToId,
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  void _deleteGroupMessage(int? id) {
    if (id == null) return;
    ApiService().websocket.deleteGroupMessage(id);
  }

  void _forwardGroupMessage(String text) {
    final ws = ApiService().websocket;
    final friends = ws.friends.value;
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Переслать в...', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          ),
          ...friends.map((f) {
            final username = f['username'] as String;
            return ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person)),
              title: Text(username),
              onTap: () {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Переслано в $username (скопируйте вручную)')));
              },
            );
          }),
        ],
      ),
    );
  }

  Future<void> _joinGroup() async {
    if (_token == null) return;
    final ok = await _api.joinGroup(_token!, widget.groupId);
    if (ok) {
      await _checkMembership();
      await _load();
    }
  }

  Future<String> _decrypt(Map<String, dynamic> m) async {
    try {
      final enc = m['encrypted_message'] as String?;
      final iv = m['iv'] as String?;
      if (enc == null || iv == null) return '[missing]';

      final mode = m['encryption_mode'] as String? ?? widget.encryptionMode;

      if (mode == 'shared_key') {
        final version = (m['key_version'] as num?)?.toInt() ?? _currentKeyVersion;
        final aesKey = _groupKeys[version];
        if (aesKey == null) return '[key v$version not available]';
        return _crypto.decryptMessageWithAES(enc, iv, aesKey);
      } else {
        final keys = (m['encrypted_aes_keys'] as Map?)?.cast<String, dynamic>();
        if (keys == null || _username == null) return '[missing]';
        final wrapped = keys[_username];
        if (wrapped == null) return '[no key]';
        final privPem = await _storage.getPrivateKey();
        if (privPem == null) return '[no private key]';
        final priv = _crypto.importPrivateKeyFromPem(privPem);
        if (priv == null) return '[invalid key]';
        final aes = _crypto.decryptAESKeyWithRSA(wrapped as String, priv);
        return _crypto.decryptMessageWithAES(enc, iv, aes);
      }
    } catch (_) {
      return '[decrypt error]';
    }
  }

  // Безопасное извлечение реакций из данных сообщения
  Map<String, dynamic>? _safeGetReactions(Map<String, dynamic> message) {
    try {
      final reactions = message['reactions'];
      if (reactions == null) return null;
      if (reactions is Map<String, dynamic>) return reactions;
      if (reactions is Map) return Map<String, dynamic>.from(reactions);
      return null;
    } catch (e) {
      print('GroupsChatScreen: Error parsing reactions: $e');
      return null;
    }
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
              _buildHeader(),
              Expanded(
                child: Container(
                  margin: const EdgeInsets.only(top: 20),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(30),
                      topRight: Radius.circular(30),
                    ),
                  ),
                  child: Column(
                    children: [
                      if (_pinnedText != null)
                        Container(
                          width: double.infinity,
                          color: Theme.of(context).colorScheme.primary.withOpacity(0.06),
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Icon(Icons.push_pin, size: 16, color: ThemeService.primaryColor),
                              const SizedBox(width: 6),
                              Expanded(child: Text(_pinnedText ?? '')),
                            ],
                          ),
                        ),
                      if (!_isMember)
                        Container(
                          width: double.infinity,
                          color: ThemeService.warningColor.withOpacity(0.15),
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              const Expanded(child: Text('You are not a member of this group. Join to send messages.')),
                              TextButton(
                                onPressed: _joinGroup,
                                child: const Text('Join'),
                              )
                            ],
                          ),
                        ),
                      Expanded(
                        child: RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.builder(
                            controller: _scrollController,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(20),
                            itemCount: _messages.length,
                            itemBuilder: (context, index) {
                              final m = _messages[index];
                              return _buildMessageBubble(m);
                            },
                          ),
                        ),
                      ),
                      _buildMessageInput(),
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

  Widget _buildHeader() {
    final ws = ApiService().websocket;
    final members = ws.groupMembers.value[widget.groupId] ?? const [];
    final typingSet = ws.groupTyping.value[widget.groupId] ?? const {};
    final typingText = typingSet.isNotEmpty
        ? ((typingSet.length == 1)
            ? '${typingSet.first} is typing…'
            : 'Several people are typing…')
        : 'Online: ${members.length > 0 ? members.length : 0} · Members: ${members.length}';
    final appBarBg = Theme.of(context).appBarTheme.backgroundColor ?? Theme.of(context).colorScheme.surface.withOpacity(0.6);
    final appBarIconColor = Theme.of(context).appBarTheme.iconTheme?.color ?? Theme.of(context).colorScheme.onSurface;
    final appBarTitleColor = Theme.of(context).appBarTheme.titleTextStyle?.color ?? appBarIconColor;
    final subtitleColor = appBarTitleColor.withOpacity(0.7);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              color: appBarBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: IconButton(
              icon: Icon(Icons.arrow_back, color: appBarIconColor),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.groupName,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: appBarTitleColor,
                    fontSize: 20,
                  ),
                ),
                Text(
                  typingText,
                  style: TextStyle(
                    color: subtitleColor,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: appBarBg,
              borderRadius: BorderRadius.circular(12),
            ),
            margin: const EdgeInsets.only(right: 12),
            child: IconButton(
              icon: Icon(Icons.manage_accounts, color: appBarIconColor),
              tooltip: 'Управление',
              onPressed: () {
                Navigator.push(context, MaterialPageRoute(
                  builder: (_) => GroupManagementScreen(
                    groupId: widget.groupId, groupName: widget.groupName)));
              },
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: appBarBg,
              borderRadius: BorderRadius.circular(12),
            ),
            margin: const EdgeInsets.only(right: 12),
            child: IconButton(
              icon: Icon(Icons.info_outline, color: appBarIconColor),
              onPressed: _openGroupInfoSheet,
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: appBarBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: IconButton(
              icon: Icon(Icons.refresh, color: appBarIconColor),
              onPressed: _load,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(Map<String, dynamic> m) {
    final isMe = m['author'] == _username;
    final txt = _decryptedCache[_messageKey(m)] ?? '[...]';
    final msgId = (m['id'] as num?)?.toInt();

    // Build reply preview if this message is a reply
    Map<String, dynamic>? replyTo;
    final replyId = (m['reply_to_message_id'] as num?)?.toInt();
    if (replyId != null) {
      final found = _messages.where((x) => (x['id'] as num?)?.toInt() == replyId).firstOrNull;
      if (found != null) {
        replyTo = {
          'sender': found['author']?.toString() ?? '',
          'text': _decryptedCache[_messageKey(found)] ?? '…',
        };
      }
    }

    // canDelete: own message OR user has delete_others_messages permission
    // We rely on the server to enforce; client shows button for own messages always
    final canDelete = isMe;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      child: Row(
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (!isMe) ...[
            Container(
              width: 35,
              height: 35,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [Theme.of(context).colorScheme.primary.withOpacity(0.8), Theme.of(context).colorScheme.secondary.withOpacity(0.8)]),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Text(
                  (m['author'] ?? '?').toString().substring(0, 1).toUpperCase(),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Flexible(
            child: Builder(
              builder: (mbCtx) => MessageBubble(
                isMe: isMe,
                authorName: isMe ? null : (m['author'] ?? '').toString(),
                text: txt,
                timestampText: _formatTime(m['timestamp']?.toString()),
                messageStatus: isMe ? (m['status'] as String? ?? 'sent') : null,
                messageId: msgId,
                reactions: _safeGetReactions(m),
                replyTo: replyTo,
                canDelete: canDelete,
                onReactionTap: (emoji) {
                  if (_token == null || msgId == null) return;
                  _api.toggleReaction(_token!, targetType: 'group_message',
                      targetId: msgId, emoji: emoji);
                },
                onAddReaction: () async {
                  await ReactionPicker.show(
                    anchorContext: mbCtx,
                    onSelected: (emoji) {
                      if (_token == null || msgId == null) return;
                      _api.toggleReaction(_token!, targetType: 'group_message',
                          targetId: msgId, emoji: emoji);
                    },
                  );
                },
                onReply: () => setState(() => _replyingTo = m),
                onForward: () => _forwardGroupMessage(txt),
                onDelete: canDelete ? () => _deleteGroupMessage(msgId) : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupReplyPreviewBar() {
    final reply = _replyingTo!;
    final sender = (reply['author'] ?? '').toString();
    final key = _messageKey(reply);
    final txt = _decryptedCache[key] ?? '…';
    final preview = txt.length > 60 ? '${txt.substring(0, 60)}…' : txt;
    return Container(
      color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.5),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Container(width: 3, height: 36, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(sender, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600, fontSize: 12)),
                Text(preview, style: const TextStyle(fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => setState(() => _replyingTo = null),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageInput() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_replyingTo != null) _buildGroupReplyPreviewBar(),
    Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 15,
            offset: const Offset(0, -8),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(Theme.of(context).brightness == Brightness.dark ? 0.25 : 1.0),
                borderRadius: BorderRadius.circular(25),
                border: Border.all(color: Theme.of(context).dividerColor),
                boxShadow: [
                  BoxShadow(
                    color: Theme.of(context).shadowColor.withOpacity(0.1),
                    blurRadius: 10,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: IgnorePointer(
                ignoring: !_isMember || _isSending,
                child: Opacity(
                  opacity: _isMember && !_isSending ? 1.0 : 0.5,
                  child: RawKeyboardListener(
                    focusNode: FocusNode(),
                    onKey: (event) {
                      try {
                        final isEnter = event.logicalKey.keyLabel == 'Enter';
                        final isCtrl = event.isControlPressed == true;
                        if (isEnter && isCtrl && event.runtimeType.toString() == 'RawKeyDownEvent') {
                          _send();
                        }
                      } catch (_) {}
                    },
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: 150),
                      child: TextField(
                        controller: _controller,
                        decoration: InputDecoration(
                          hintText: 'Type a message...',
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          hintStyle: TextStyle(color: Theme.of(context).hintColor),
                        ),
                        maxLines: null,
                        scrollController: _inputScrollController,
                        onChanged: (v) {
                          final ws = ApiService().websocket;
                          if (v.isNotEmpty) {
                            ws.startTypingInGroup(widget.groupId);
                          } else {
                            ws.stopTypingInGroup(widget.groupId);
                          }
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          AnimatedBuilder(
            animation: _sendAnimationController,
            builder: (context, child) {
              return Transform.scale(
                scale: 1.0 + (_sendAnimationController.value * 0.1),
                child: Container(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary.withOpacity(0.9),
                    borderRadius: BorderRadius.circular(25),
                    boxShadow: [
                      BoxShadow(
                        color: Theme.of(context).colorScheme.primary.withOpacity(0.25),
                        blurRadius: 15,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: IconButton(
                    icon: Icon(Icons.send_rounded, color: Theme.of(context).colorScheme.onPrimary),
                    onPressed: _isMember && !_isSending
                        ? () {
                            _sendAnimationController.forward().then((_) => _sendAnimationController.reverse());
                            ApiService().websocket.stopTypingInGroup(widget.groupId);
                            _send();
                          }
                        : null,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    ),
      ],
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _openGroupInfoSheet() async {
    final token = _token;
    if (token == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          builder: (context, controller) {
            return FutureBuilder<List<String>>(
              future: _api.getGroupMembers(token, widget.groupId),
              builder: (context, snap) {
                final members = snap.data ?? [];
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Row(
                        children: [
                          Text(widget.groupName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                          const Spacer(),
                          IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                        ],
                      ),
                    ),
                    FutureBuilder<Set<int>>(
                      future: _storage.getMutedGroups(),
                      builder: (context, mutedSnap) {
                        final muted = mutedSnap.data ?? <int>{};
                        final isMuted = muted.contains(widget.groupId);
                        return SwitchListTile.adaptive(
                          title: const Text('Mute notifications'),
                          value: isMuted,
                          onChanged: (v) async {
                            final next = Set<int>.from(muted);
                            if (v) next.add(widget.groupId); else next.remove(widget.groupId);
                            await _storage.setMutedGroups(next);
                            (context as Element).markNeedsBuild();
                          },
                        );
                      },
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          const Icon(Icons.people_alt_outlined),
                          const SizedBox(width: 8),
                          Text('Members (${members.length})', style: const TextStyle(fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        controller: controller,
                        itemCount: members.length,
                        itemBuilder: (context, index) {
                          final m = members[index];
                          final isMe = m == _username;
                          final canModerate = _isMember && !isMe; // Assume server enforces admin rights
                          return ListTile(
                            leading: const CircleAvatar(child: Icon(Icons.person)),
                            title: Text(m + (isMe ? ' (You)' : '')),
                            onTap: () {
                              Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileScreen(username: m)));
                            },
                            trailing: canModerate
                                ? PopupMenuButton<String>(
                                    onSelected: (value) async {
                                      if (_token == null) return;
                                      if (value == 'kick') {
                                        final ok = await _api.kickGroupMember(_token!, widget.groupId, m);
                                        if (ok) (context as Element).markNeedsBuild();
                                      } else if (value == 'ban') {
                                        final ok = await _api.banGroupMember(_token!, widget.groupId, m);
                                        if (ok) (context as Element).markNeedsBuild();
                                      }
                                    },
                                    itemBuilder: (ctx) => const [
                                      PopupMenuItem(value: 'kick', child: Text('Kick')),
                                      PopupMenuItem(value: 'ban', child: Text('Ban')),
                                    ],
                                  )
                                : null,
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    final ws = ApiService().websocket;
    if (_membersListener != null) {
      ws.groupMembers.removeListener(_membersListener!);
    }
    if (_messagesListener != null) {
      ws.groupMessages.removeListener(_messagesListener!);
    }
    ws.onGroupKeysReceived = null;
    ws.onGroupKeysAvailable = null;
    ws.onGroupKeyRequested = null;
    ws.onKickedFromGroup = null;
    ws.onBannedFromGroup = null;
    _controller.dispose();
    _scrollController.dispose();
    _refreshTimer?.cancel();
    _sendAnimationController.dispose();
    _inputScrollController.dispose();
    super.dispose();
  }
}


