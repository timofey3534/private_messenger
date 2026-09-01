import 'package:flutter/material.dart';
import '../services/theme_service.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';
import '../services/crypto_service.dart';
import 'profile_screen.dart';
import '../services/notification_service.dart';
import '../widgets/reaction_picker.dart';
import '../widgets/message_bubble.dart';
import 'package:flutter/services.dart';

class ChannelsEncryptedScreen extends StatefulWidget {
  final int? initialChannelId;
  const ChannelsEncryptedScreen({super.key, this.initialChannelId});

  @override
  State<ChannelsEncryptedScreen> createState() => _ChannelsEncryptedScreenState();
}

class _ChannelsEncryptedScreenState extends State<ChannelsEncryptedScreen> {
  final ApiService _api = ApiService();
  final StorageService _storage = StorageService();
  final CryptoService _crypto = CryptoService();
  bool _loading = true;
  List<Map<String, dynamic>> _channels = [];
  List<Map<String, dynamic>> _posts = [];
  String? _token;
  String? _username;
  final TextEditingController _postController = TextEditingController();
  final ScrollController _inputScrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  int? _selectedChannelId;
  bool _selectedChannelIsMember = false;
  bool _encryptPost = true;
  final ScrollController _postsScroll = ScrollController();
  // Selected channel details (used to render header and control posting rules)
  Map<String, dynamic>? _selectedChannel;
  bool _selectedChannelAdminsOnly = false;
  bool _selectedChannelIsAdmin = false;
  // Removed unused _buildReactionsBar per cleanup
  
  // Отслеживание показанных уведомлений для избежания дублирования
  final Set<int> _notifiedMessageIds = {};

  @override
  void initState() {
    super.initState();
    _init();
    _searchController.addListener(() => _loadChannels(query: _searchController.text.trim()));
  }

  Future<void> _init() async {
    _token = await _storage.getToken();
    _username = await _storage.getUsername();
    await _loadChannels();
    if (widget.initialChannelId != null) {
      _selectedChannelId = widget.initialChannelId;
      // Derive details from loaded channels list
      final ch = _channels.firstWhere(
        (c) => (c['id'] as int) == _selectedChannelId,
        orElse: () => {},
      );
      if (ch.isNotEmpty) {
        _applySelectedChannel(ch);
      }
      await _loadPosts();
    }
    if (!mounted) return;
    setState(() => _loading = false);
  }

  Future<void> _loadChannels({String? query}) async {
    if (_token == null) return;
    final channels = await _api.getChannels(_token!, query: query);
    if (!mounted) return;
    setState(() {
      _channels = channels;
      if (_selectedChannelId != null) {
        final match = _channels.firstWhere(
          (c) => (c['id'] as int) == _selectedChannelId,
          orElse: () => {},
        );
        if (match.isNotEmpty) {
          _applySelectedChannel(match);
        }
      }
    });
  }

  Future<void> _loadPosts() async {
    if (_token == null || _selectedChannelId == null) return;
    final posts = await _api.getChannelPosts(_token!, _selectedChannelId!);
    if (!mounted) return;
    setState(() => _posts = posts);
    _scrollPostsToBottom();
    // Mark as read server-side so summary clears
    try {
      if (_token != null && _selectedChannelId != null) {
        await _api.setChannelLastRead(_token!, _selectedChannelId!);
      }
    } catch (_) {}

    // Правильная логика уведомлений: только для новых постов от других пользователей
    try {
      for (final post in _posts) {
        final postId = post['id'] as int?;
        final author = post['author'] as String?;
        
        // Показываем уведомление только если:
        // 1. Автор поста НЕ текущий пользователь
        // 2. Уведомление для этого поста еще не показывалось
        if (postId != null && 
            author != _username && 
            !_notifiedMessageIds.contains(postId)) {
          
          await NotificationService().showLocalNotification(
            id: postId,
            title: author ?? 'New channel post',
            body: 'New post in ${_selectedChannel?['name'] ?? 'Channel'}',
            payload: 'channel:$_selectedChannelId:${_selectedChannel?['name'] ?? 'Channel'}',
          );
          
          // Помечаем пост как уведомленный
          _notifiedMessageIds.add(postId);
        }
      }
    } catch (_) {}
  }

  Future<void> _join(int channelId) async {
    if (_token == null) return;
    final ok = await _api.joinChannel(_token!, channelId);
    if (ok) {
      if (channelId == _selectedChannelId) {
        setState(() => _selectedChannelIsMember = true);
      }
      await _loadChannels(query: _searchController.text.trim());
      await _loadPosts();
    }
  }

  Future<void> _post() async {
    if (_token == null || _selectedChannelId == null) return;
    final text = _postController.text.trim();
    if (text.isEmpty) return;
    if (_selectedChannelAdminsOnly && !_selectedChannelIsAdmin) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Only admins can post in this channel')));
      return;
    }

    if (!_encryptPost) {
      final resp = await _api.createChannelPost(_token!, _selectedChannelId!, content: text);
      if (resp == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to post')));
        return;
      }
      _postController.clear();
      await _loadPosts();
      return;
    }

    final members = await _api.getChannelMembers(_token!, _selectedChannelId!);
    if (members.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No members to encrypt for')));
      return;
    }
    final aesKey = _crypto.generateAESKey();
    final enc = _crypto.encryptMessageWithAES(text, aesKey);
    final Map<String, String> wrapped = {};
    for (final member in members) {
      final pubPem = await _api.getUserPublicKey(_token!, member);
      if (pubPem == null) continue;
      final pub = _crypto.importPublicKeyFromPem(pubPem);
      if (pub == null) continue;
      wrapped[member] = _crypto.encryptAESKeyWithRSA(aesKey, pub);
    }
    final resp = await _api.createChannelPost(
      _token!,
      _selectedChannelId!,
      encryptedMessage: enc['encryptedMessage']!,
      iv: enc['iv']!,
      encryptedAesKeys: wrapped,
    );
    if (resp == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to post')));
      return;
    }
    _postController.clear();
    await _loadPosts();
  }

  void _applySelectedChannel(Map<String, dynamic> ch) {
    _selectedChannel = ch;
    _selectedChannelIsMember = ch['is_member'] == true;
    // Read admins-only flag; backend defaults to true when missing
    final settings = (ch['settings'] is Map)
        ? (ch['settings'] as Map).cast<String, dynamic>()
        : <String, dynamic>{};
    final flag = settings['admins_only_post'];
    _selectedChannelAdminsOnly = (flag is bool) ? flag : true;
    // Determine if current user is admin/owner
    final possibleAdminFlags = [
      ch['is_admin'] == true,
      (ch['owner'] != null && ch['owner'] == _username),
      (ch['creator'] != null && ch['creator'] == _username),
      (() {
        final admins = ch['admins'];
        if (admins is List) {
          return _username != null && admins.contains(_username);
        }
        return false;
      })(),
    ];
    _selectedChannelIsAdmin = possibleAdminFlags.any((v) => v == true);
  }

  void _scrollPostsToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_postsScroll.hasClients) {
        _postsScroll.animateTo(
          _postsScroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _openChannelInfoSheet() async {
    if (_selectedChannelId == null) return;
    final int channelId = _selectedChannelId!;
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
              future: _api.getChannelMembers(token, channelId),
              builder: (context, snap) {
                final members = snap.data ?? [];
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                            _selectedChannel?['name'] ?? 'Channel',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                        ],
                      ),
                    ),
                    if (_selectedChannelIsAdmin)
                      SwitchListTile(
                        title: const Text('Admins only can post'),
                        value: _selectedChannelAdminsOnly,
                        onChanged: (v) async {
                          if (_token == null || _selectedChannelId == null) return;
                          final ok = await _api.updateChannelSettings(_token!, _selectedChannelId!, {'admins_only_post': v});
                          if (ok) {
                            setState(() => _selectedChannelAdminsOnly = v);
                          }
                        },
                      )
                    else
                      ListTile(
                        leading: const Icon(Icons.lock_outline),
                        title: const Text('Admins only can post'),
                        subtitle: Text(_selectedChannelAdminsOnly ? 'Enabled' : 'Disabled'),
                      ),
                    FutureBuilder<Set<int>>(
                      future: _storage.getMutedChannels(),
                      builder: (context, mutedSnap) {
                        final muted = mutedSnap.data ?? <int>{};
                        final isMuted = muted.contains(channelId);
                        return SwitchListTile.adaptive(
                          title: const Text('Mute notifications'),
                          value: isMuted,
                          onChanged: (v) async {
                            final next = Set<int>.from(muted);
                            if (v) {
                              next.add(channelId);
                            } else {
                              next.remove(channelId);
                            }
                            await _storage.setMutedChannels(next);
                            // Trigger rebuild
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
                          final canModerate = _selectedChannelIsAdmin && !isMe;
                          return ListTile(
                            leading: const CircleAvatar(child: Icon(Icons.person)),
                            title: Text(m + (isMe ? ' (You)' : '')),
                            onTap: () {
                              // Open read-only profile view
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => ProfileScreen(username: m)),
                              );
                            },
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_selectedChannelIsAdmin && isMe) const Icon(Icons.shield, color: Colors.purple),
                                if (canModerate)
                                  PopupMenuButton<String>(
                                    onSelected: (value) async {
                                      if (_token == null || _selectedChannelId == null) return;
                                      if (value == 'kick') {
                                        final ok = await _api.kickChannelMember(_token!, _selectedChannelId!, m);
                                        if (ok) (context as Element).markNeedsBuild();
                                      } else if (value == 'ban') {
                                        final ok = await _api.banChannelMember(_token!, _selectedChannelId!, m);
                                        if (ok) (context as Element).markNeedsBuild();
                                      }
                                    },
                                    itemBuilder: (ctx) => const [
                                      PopupMenuItem(value: 'kick', child: Text('Kick')),
                                      PopupMenuItem(value: 'ban', child: Text('Ban')),
                                    ],
                                  ),
                              ],
                            ),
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

  Future<String> _decryptPost(Map<String, dynamic> p) async {
    try {
      final encrypted = p['encrypted_message'] as String?;
      final iv = p['iv'] as String?;
      final keys = (p['encrypted_aes_keys'] as Map?)?.cast<String, dynamic>();
      if (encrypted == null || iv == null || keys == null || _username == null) {
        return p['content'] ?? '';
      }
      final wrapped = keys[_username];
      if (wrapped == null) return '[no key]';
      final privPem = await _storage.getPrivateKey();
      if (privPem == null) return '[no private key]';
      final priv = _crypto.importPrivateKeyFromPem(privPem);
      if (priv == null) return '[invalid key]';
      final aesKey = _crypto.decryptAESKeyWithRSA(wrapped as String, priv);
      return _crypto.decryptMessageWithAES(encrypted, iv, aesKey);
    } catch (_) {
      return '[decrypt error]';
    }
  }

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

  // Безопасное извлечение реакций из данных сообщения
  Map<String, dynamic>? _safeGetReactions(Map<String, dynamic> message) {
    try {
      final reactions = message['reactions'];
      if (reactions == null) return null;
      if (reactions is Map<String, dynamic>) return reactions;
      if (reactions is Map) return Map<String, dynamic>.from(reactions);
      return null;
    } catch (e) {
      print('ChannelsEncryptedScreen: Error parsing reactions: $e');
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return Column(
      children: [
        if (_selectedChannelId == null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchController,
              decoration: const InputDecoration(
                hintText: 'Search public channels',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: ThemeService.primaryColor.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.campaign, size: 16, color: ThemeService.primaryColor),
                      const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                        _selectedChannel?['name'] ?? 'Channel',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                      ),
                    ],
                          ),
                  ),
                ),
                const SizedBox(width: 8),
                if (_selectedChannelAdminsOnly)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: ThemeService.warningColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.lock, size: 14, color: Colors.orange),
                        SizedBox(width: 4),
                        Text('Admins only', style: TextStyle(color: Colors.orange)),
                      ],
                    ),
                  ),
                    ],
                  ),
                ),
                IconButton(onPressed: _openChannelInfoSheet, icon: const Icon(Icons.people_alt_outlined)),
                IconButton(onPressed: _loadPosts, icon: const Icon(Icons.refresh)),
                if (_selectedChannelIsAdmin)
                  IconButton(
                    tooltip: 'Create invite',
                    onPressed: () async {
                      if (_token == null || _selectedChannelId == null) return;
                      final hoursCtrl = TextEditingController(text: '24');
                      final usesCtrl = TextEditingController(text: '0');
                      await showDialog(
                        context: context,
                        builder: (dCtx) => AlertDialog(
                          title: const Text('Create invite code'),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextField(
                                controller: hoursCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Expires in hours (0 = never)'),
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: usesCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(labelText: 'Max uses (0 = unlimited)'),
                              ),
                            ],
                          ),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text('Cancel')),
                            TextButton(
                              onPressed: () async {
                                final hours = int.tryParse(hoursCtrl.text.trim()) ?? 0;
                                final maxUses = int.tryParse(usesCtrl.text.trim()) ?? 0;
                                final resp = await _api.createChannelInvite(
                                  _token!,
                                  _selectedChannelId!,
                                  expiresInHours: hours > 0 ? hours : null,
                                  maxUses: maxUses > 0 ? maxUses : null,
                                );
                                Navigator.pop(dCtx);
                                if (resp != null && resp['code'] != null) {
                                  // Show the code
                                  // ignore: use_build_context_synchronously
                                  showDialog(
                                    context: context,
                                    builder: (ctx2) => AlertDialog(
                                      title: const Text('Invite code'),
                                      content: SelectableText(resp['code'] as String),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.pop(ctx2), child: const Text('Close')),
                                      ],
                                    ),
                                  );
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to create invite')));
                                }
                              },
                              child: const Text('Create'),
                            ),
                          ],
                        ),
                      );
                    },
                    icon: const Icon(Icons.qr_code_2),
                  ),
              ],
            ),
          ),
        if (_selectedChannelId == null)
          SizedBox(
            height: 140,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _channels.length,
              itemBuilder: (context, index) {
                final ch = _channels[index];
                final isMember = ch['is_member'] == true;
                return Container(
                  width: 240,
                  margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 12, offset: const Offset(0, 6)),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () async {
                        setState(() {
                          _selectedChannelId = ch['id'] as int;
                          _selectedChannelIsMember = isMember;
                          _applySelectedChannel(ch);
                        });
                        await _loadPosts();
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ch['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 6),
                      Text(
                        (ch['is_public'] == true ? 'Public' : 'Private') + (isMember ? ' • Joined' : ''),
                        style: TextStyle(color: Colors.grey[600]),
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          const SizedBox.shrink(),
                          const SizedBox(width: 8),
                          if (!isMember)
                            OutlinedButton(onPressed: () => _join(ch['id'] as int), child: const Text('Join'))
                          else
                            const Icon(Icons.check, color: Colors.green),
                        ],
                      )
                    ],
                  ),
                ),
                ),
                ),
                );
              },
            ),
          ),
        if (_selectedChannelId != null && _selectedChannel != null)
          Container(
            width: double.infinity,
            color: ThemeService.primaryColor.withOpacity(0.06),
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Icon(Icons.push_pin, size: 16, color: ThemeService.primaryColor),
                const SizedBox(width: 6),
                Expanded(
                  child: FutureBuilder<Map<String, dynamic>?>(
                    future: _storage.getPinnedChannelPost(_selectedChannelId!),
                    builder: (context, snap) {
                      final pinned = snap.data;
                      if (pinned == null) return const SizedBox.shrink();
                      return Text(pinned['text'] ?? '');
                    },
                  ),
                ),
              ],
            ),
          ),
        const Divider(height: 1),
        if (_selectedChannelId != null)
          Expanded(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      if (_selectedChannelIsMember) ...[
                        Switch(value: _encryptPost, onChanged: (v) => setState(() => _encryptPost = v)),
                        const Text('Encrypt posts'),
                        const Spacer(),
                        IconButton(onPressed: _loadPosts, icon: const Icon(Icons.refresh)),
                      ] else ...[
                        const Expanded(child: Text('Join this channel to post', style: TextStyle(fontWeight: FontWeight.w600))),
                        ElevatedButton(onPressed: () => _join(_selectedChannelId!), child: const Text('Join')),
                      ]
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    controller: _postsScroll,
                    itemCount: _posts.length,
                    itemBuilder: (context, index) {
                      final p = _posts[index];
                      final isMe = (p['author']?.toString() ?? '') == _username;
                      return Container(
                        margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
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
                                        (p['author'] ?? '?').toString().substring(0, 1).toUpperCase(),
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
                                  child: FutureBuilder<String>(
                                    future: _decryptPost(p),
                                    builder: (context, snap) {
                                      final text = snap.data ?? (p['content'] ?? '[loading]');
                                      return MessageBubble(
                                        isMe: isMe,
                                        authorName: isMe ? null : (p['author']?.toString() ?? ''),
                                        text: text,
                                        timestampText: _formatTime(p['timestamp']?.toString()),
                                        messageStatus: isMe ? (p['status'] as String? ?? 'sent') : null,
                                        messageId: (p['id'] as num?)?.toInt(),
                                        reactions: _safeGetReactions(p),
                                        onTap: () async {
                                          await ReactionPicker.show(
                                            anchorContext: context,
                                            onSelected: (emoji) async {
                                              if (_token == null || p['id'] == null) return;
                                              final ok = await _api.toggleReaction(_token!, targetType: 'channel_post', targetId: (p['id'] as num).toInt(), emoji: emoji);
                                              if (ok) await _loadPosts();
                                            },
                                          );
                                        },
                                        onReactionTap: (emoji) async {
                                          if (_token == null || p['id'] == null) return;
                                          final ok = await _api.toggleReaction(_token!, targetType: 'channel_post', targetId: (p['id'] as num).toInt(), emoji: emoji);
                                          if (ok) await _loadPosts();
                                        },
                                        onLongPress: null,
                                        showAddReactionButton: true,
                                        onAddReaction: () async {
                                          await ReactionPicker.show(
                                            anchorContext: context,
                                            onSelected: (emoji) async {
                                              if (_token == null || p['id'] == null) return;
                                              final ok = await _api.toggleReaction(_token!, targetType: 'channel_post', targetId: (p['id'] as num).toInt(), emoji: emoji);
                                              if (ok) await _loadPosts();
                                            },
                                          );
                                        },
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Theme.of(context).cardColor),
                  child: IgnorePointer(
                    ignoring: !_selectedChannelIsMember || (_selectedChannelAdminsOnly && !_selectedChannelIsAdmin),
                    child: Opacity(
                      opacity: _selectedChannelIsMember && (!(_selectedChannelAdminsOnly && !_selectedChannelIsAdmin)) ? 1.0 : 0.5,
                      child: Row(
                        children: [
                          Expanded(
                            child: RawKeyboardListener(
                              focusNode: FocusNode(),
                              onKey: (event) {
                                try {
                                  final isEnter = event.logicalKey.keyLabel == 'Enter';
                                  final isCtrl = event.isControlPressed == true;
                                  if (isEnter && isCtrl && event.runtimeType.toString() == 'RawKeyDownEvent') {
                                    _post();
                                  }
                                } catch (_) {}
                              },
                              child: ConstrainedBox(
                                constraints: BoxConstraints(maxHeight: 120),
                                child: TextField(
                                  controller: _postController,
                                  decoration: const InputDecoration(hintText: 'Write a post...', border: OutlineInputBorder()),
                                  minLines: 1,
                                  maxLines: null,
                                  scrollController: _inputScrollController,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            onPressed: _selectedChannelIsMember && (!(_selectedChannelAdminsOnly && !_selectedChannelIsAdmin)) ? _post : null,
                            child: const Text('Post'),
                          )
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          const Expanded(child: Center(child: Text('Select a channel'))),
      ],
    );
  }

  @override
  void dispose() {
    _postController.dispose();
    _searchController.dispose();
    _postsScroll.dispose();
    _inputScrollController.dispose();
    super.dispose();
  }
}


