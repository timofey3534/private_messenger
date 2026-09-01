import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/api_service.dart';
import '../services/storage_service.dart';
import '../services/crypto_service.dart';
import '../services/theme_service.dart';
import '../services/websocket_service.dart';
import '../widgets/themed_components.dart';
import '../widgets/message_bubble.dart';
import 'dart:async';
import 'package:pointycastle/export.dart' as pc;
import '../widgets/encryption_info_dialog.dart';
import '../widgets/reaction_picker.dart';
import 'auth_screen.dart';
import 'profile_screen.dart';
import '../services/notification_service.dart';

class ChatScreen extends StatefulWidget {
  final String currentUser;
  final String otherUser;

  const ChatScreen({
    super.key,
    required this.currentUser,
    required this.otherUser,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with TickerProviderStateMixin {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final ScrollController _inputScrollController = ScrollController();
  final _cryptoService = CryptoService();
  final _storageService = StorageService();
  final _apiService = ApiService();
  
  List<Map<String, dynamic>> _messages = [];
  final Set<dynamic> _seenMessageIds = {};
  bool _isLoading = true;
  pc.RSAPrivateKey? _privateKey;
  pc.RSAPublicKey? _recipientPublicKey;
  String? _token;
  late AnimationController _messageAnimationController;
  Timer? _typingTimer;
  Timer? _statusUpdateTimer;
  bool _isTyping = false;
  late WebSocketService _websocketService;
  bool _isConnectedToWebSocket = false;
  VoidCallback? _wsMessagesListener;
  String _dmSubtitle = '';

  // Reply state
  Map<String, dynamic>? _replyingTo; // the message being replied to
  
  void _onScroll() {
    try {
      if (_isAtBottom()) {
        _markMessagesAsRead(_messages);
      }
    } catch (_) {}
  }
  
  bool _isAtBottom() {
    if (!_scrollController.hasClients) return false;
    final position = _scrollController.position;
    final threshold = 48.0;
    return position.maxScrollExtent - position.pixels <= threshold;
  }
  // Note: Removed unused _markedReadMessageIds and _buildStatusIcon per cleanup

  // Отслеживание показанных уведомлений для избежания дублирования
  final Set<int> _notifiedMessageIds = {};

  @override
  void initState() {
    super.initState();
    _messageAnimationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _websocketService = _apiService.websocket;
    // Online/offline/typing callbacks to update subtitle
    _websocketService.onUserOnlineStatusChanged = (username, isOnline) {
      if (username == widget.otherUser) {
        if (!mounted) return;
        setState(() {
          _dmSubtitle = isOnline ? 'online' : _computeDmOfflineSubtitle();
        });
      }
    };
    _websocketService.onUserTyping = (username, typingTo, isTyping) {
      if (username == widget.otherUser && typingTo == widget.currentUser) {
        if (!mounted) return;
        setState(() {
          _dmSubtitle = isTyping ? 'печатает…' : _computeDmStatusSubtitle();
        });
      }
    };
    // Refresh messages when WebSocket 'messages_data' arrives
    _wsMessagesListener = () {
      if (!mounted) return;
      _loadMessages();
    };
    _websocketService.messages.addListener(_wsMessagesListener!);
    _scrollController.addListener(_onScroll);
    _initializeChat();
    
    // Start status update timer
    _statusUpdateTimer = Timer.periodic(const Duration(seconds: 30), (timer) => _updateOwnStatus());
    
    // Listen to text changes for typing status
    _messageController.addListener(_onTextChanged);
  }

  Future<void> _initializeChat() async {
    try {
      print('ChatScreen: Initializing chat...');
    
    final privateKeyPem = await _storageService.getPrivateKey();
    if (privateKeyPem != null) {
      print('ChatScreen: Private key retrieved from storage');
      _privateKey = _cryptoService.importPrivateKeyFromPem(privateKeyPem);
      print('ChatScreen: Private key imported: ${_privateKey != null}');
      
      if (_privateKey != null) {
        print('ChatScreen: Private key modulus length: ${_privateKey!.modulus!.bitLength}');
      }
    } else {
      print('ChatScreen: No private key found in storage');
    }

    if (_privateKey == null) {
      if (mounted) {
        _showError('Your private key is missing or invalid. Please re-login or import your key.');
        setState(() => _isLoading = false);
        return;
      }
    }

    _token = await _storageService.getToken();
    if (_token == null) {
      if (mounted) {
        _showError('Authentication token missing. Please log in again.');
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const AuthScreen()),
        );
      }
      return;
    }

    print('ChatScreen: Getting recipient public key via WebSocket...');
    await _getRecipientPublicKey();

    await _initializeWebSocket();
    
    // Initial status update
    _updateOwnStatus();
  } catch (e) {
    print('ChatScreen: Initialization error: $e');
    if (mounted) {
      _showError('Failed to initialize chat: ${e.toString()}');
      setState(() => _isLoading = false);
    }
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
              ThemedScreenHeader(
                title: widget.otherUser,
                subtitle: _buildDmSubtitle(),
                actions: [
                  ThemedIconButton(
                    icon: Icons.security,
                    onPressed: _showEncryptionInfo,
                    tooltip: 'Encryption Info',
                  ),
                  ThemedIconButton(
                    icon: Icons.person,
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => ProfileScreen(username: widget.otherUser),
                      ),
                    ),
                    tooltip: 'Profile',
                  ),
                ],
              ),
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
                      Expanded(
                        child: _isLoading
                            ? Center(child: CircularProgressIndicator(color: ThemeService.primaryColor))
                            : ListView.builder(
                                controller: _scrollController,
                                padding: const EdgeInsets.all(20),
                                itemCount: _messages.length,
                                itemBuilder: (context, index) {
                                  final message = _messages[index];
                                  final msgId = message['id'] ?? message['timestamp'];
                                  final isNew = !_seenMessageIds.contains(msgId);
                                  if (isNew && msgId != null) _seenMessageIds.add(msgId);

                                  final bubble = _buildMessageBubble(message, index);

                                  if (isNew) {
                                    return TweenAnimationBuilder<double>(
                                      key: ValueKey('anim_$msgId'),
                                      duration: const Duration(milliseconds: 300),
                                      tween: Tween(begin: 0.0, end: 1.0),
                                      builder: (context, value, child) {
                                        return Transform.translate(
                                          offset: Offset(50 * (1 - value), 0),
                                          child: Opacity(opacity: value, child: child),
                                        );
                                      },
                                      child: bubble,
                                    );
                                  }

                                  return KeyedSubtree(
                                    key: ValueKey('msg_$msgId'),
                                    child: bubble,
                                  );
                                },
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
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              color: ThemeService.translucentWhite(0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: IconButton(
              icon: Icon(Icons.arrow_back, color: ThemeService.white),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          const SizedBox(width: 16),
          Hero(
            tag: 'avatar_${widget.otherUser}',
            child: Container(
              width: 45,
              height: 45,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    ThemeService.white.withOpacity(0.3),
                    ThemeService.white.withOpacity(0.1),
                  ],
                ),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Center(
                child: Text(
                  widget.otherUser[0].toUpperCase(),
                  style: TextStyle(
                    color: ThemeService.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.otherUser,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: ThemeService.white,
                    fontSize: 20,
                  ),
                ),
                Text(
                  'RSA + AES Encrypted',
                  style: TextStyle(
                    color: ThemeService.white70,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: ThemeService.translucentWhite(0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            margin: const EdgeInsets.only(right: 12),
            child: IconButton(
              icon: Icon(Icons.person_outline, color: ThemeService.white),
              tooltip: 'Profile',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ProfileScreen(username: widget.otherUser),
                  ),
                );
              },
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: ThemeService.translucentWhite(0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: IconButton(
              icon: Icon(Icons.security, color: ThemeService.white),
              onPressed: _showEncryptionInfo,
            ),
          ),
          const SizedBox(width: 8),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: ThemeService.white),
            onSelected: (value) async {
              if (value == 'profile') {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ProfileScreen(username: widget.otherUser)),
                );
              } else if (value == 'friend') {
                if (_token == null) _token = await _storageService.getToken();
                if (_token == null) return;
                // Prevent sending friend request if already friends or request exists
                final friends = _websocketService.friends.value;
                if (friends.any((friend) => friend['username'] == widget.otherUser)) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Already friends')));
                  return;
                }
                
                final requests = _websocketService.friendRequests.value;
                final outgoing = requests.where((req) => req['from_user'] == widget.currentUser).toList();
                if (outgoing.any((req) => req['to_user'] == widget.otherUser)) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Friend request already sent')));
                  return;
                }
                
                try {
                  _websocketService.sendFriendRequest(widget.otherUser);
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Friend request sent!'), backgroundColor: Colors.green),
                  );
                } catch (e) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Failed to send friend request: $e'), backgroundColor: Colors.red),
                  );
                }
              }
            },
            itemBuilder: (ctx) => const [
              PopupMenuItem(value: 'profile', child: Text('View profile')),
              PopupMenuItem(value: 'friend', child: Text('Send friend request')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(Map<String, dynamic> message, int index) {
    final isMe = message['sender'] == widget.currentUser;
    final msgId = (message['id'] as num?)?.toInt();
    final text = message['content'] ?? (isMe
        ? (message['original_text'] ?? _decryptMessage(message))
        : _decryptMessage(message));

    // Build reply preview if this message quotes another
    Map<String, dynamic>? replyTo;
    final replyId = (message['reply_to_message_id'] as num?)?.toInt();
    if (replyId != null) {
      final orig = _messages.firstWhere((m) => m['id'] == replyId, orElse: () => {});
      if (orig.isNotEmpty) {
        final origText = orig['content'] ?? _decryptMessage(orig);
        replyTo = {'sender': orig['sender'] ?? '', 'text': origText};
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMe) ...[
            Container(
              width: 32, height: 32,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  ThemeService.primaryLightColor.withOpacity(0.8),
                  ThemeService.primaryDarkColor.withOpacity(0.8),
                ]),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: Text(
                  (message['sender'] as String? ?? '?')[0].toUpperCase(),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: ThemeService.white),
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Flexible(
            child: Builder(
              builder: (mbCtx) => MessageBubble(
                isMe: isMe,
                text: text,
                timestampText: _formatTime(message['timestamp']?.toString() ?? ''),
                messageStatus: isMe ? (message['status'] as String? ?? 'sent') : null,
                messageId: msgId,
                reactions: _safeGetReactions(message),
                replyTo: replyTo,
                canDelete: true, // DMs: everyone can delete
                onReactionTap: (emoji) {
                  if (msgId == null) return;
                  _websocketService.toggleReaction(targetType: 'dm', targetId: msgId, emoji: emoji);
                },
                onAddReaction: () async {
                  await ReactionPicker.show(
                    anchorContext: mbCtx,
                    onSelected: (emoji) {
                      if (msgId == null) return;
                      _websocketService.toggleReaction(targetType: 'dm', targetId: msgId, emoji: emoji);
                    },
                  );
                },
                onReply: () => setState(() => _replyingTo = message),
                onForward: () => _forwardMessage(text),
                onDelete: () => _deleteMessage(msgId),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _deleteMessage(int? id) {
    if (id == null) return;
    _websocketService.deleteMessage(id);
  }

  void _forwardMessage(String text) {
    final ws = _websocketService;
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
                // Forward as a plain-text DM in the same thread format
                // (re-encrypt for the recipient)
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Пересылка к $username — скопируйте текст вручную пока')));
              },
            );
          }),
        ],
      ),
    );
  }

  Widget _buildReplyPreviewBar() {
    final reply = _replyingTo!;
    final sender = reply['sender']?.toString() ?? '';
    final text = _decryptMessage(reply);
    final preview = text.length > 60 ? '${text.substring(0, 60)}…' : text;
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
        if (_replyingTo != null) _buildReplyPreviewBar(),
    Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).shadowColor.withOpacity(0.1),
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
            child: RawKeyboardListener(
              focusNode: FocusNode(),
              onKey: (event) {
                try {
                  final isEnter = event.logicalKey.keyLabel == 'Enter';
                  final isCtrl = event.isControlPressed == true;
                  if (isEnter && isCtrl && event.runtimeType.toString() == 'RawKeyDownEvent') {
                    _sendMessage();
                  }
                } catch (_) {}
              },
              child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: 150),
            child: TextField(
              controller: _messageController,
              decoration: InputDecoration(
                hintText: 'Type a secure message...',
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                hintStyle: TextStyle(color: Theme.of(context).hintColor),
              ),
              maxLines: null,
                  scrollController: _inputScrollController,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        AnimatedBuilder(
          animation: _messageAnimationController,
          builder: (context, child) {
            return Transform.scale(
              scale: 1.0 + (_messageAnimationController.value * 0.1),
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
                  onPressed: () {
                    _messageAnimationController.forward().then((_) {
                      _messageAnimationController.reverse();
                    });
                    _sendMessage();
                  },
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

  Future<void> _loadMessages() async {
    try {
      if (_token == null) {
        _token = await _storageService.getToken();
        if (_token == null) {
          if (mounted) {
            _showError('Authentication token missing for messages. Please log in again.');
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const AuthScreen()),
            );
          }
          return;
        }
      }

      // Use WebSocket messages instead
      final serverMessages = _websocketService.messages.value;

      // Filter only this conversation
      final conversationServer = serverMessages.where((msg) {
        return (msg['sender'] == widget.currentUser && msg['recipient'] == widget.otherUser) ||
               (msg['sender'] == widget.otherUser && msg['recipient'] == widget.currentUser);
      }).toList();

      // Normalize server messages: ensure status field present and mark own messages
      for (final m in conversationServer) {
        m['status'] = m['status'] ?? 'sent';
        m['is_sent_message'] = (m['sender'] == widget.currentUser);
      }

      // Load locally stored sent messages to recover original_text for own messages
      final localSent = await _storageService.getSentMessages(widget.currentUser, widget.otherUser);
      // Build a lookup keyed by ciphertext + iv to avoid fragile timestamp matching
      final Map<String, Map<String, dynamic>> localByCipher = {};
      for (final l in localSent) {
        final enc = l['encrypted_message'];
        if (enc is Map) {
          final em = enc['encrypted_message'];
          final iv = enc['iv'];
          if (em is String && iv is String) {
            localByCipher['$em|$iv'] = l;
          }
        }
      }

      // Enrich server messages sent by me with original_text (for nicer display)
      for (final m in conversationServer) {
        if (m['sender'] == widget.currentUser) {
          final em = m['encrypted_message'];
          final iv = m['iv'];
          if (em is String && iv is String) {
            final local = localByCipher['$em|$iv'];
            if (local != null && local['original_text'] is String) {
              m['original_text'] = local['original_text'];
            }
          }
        }
      }

      // Sort by timestamp and set
      conversationServer.sort((a, b) => DateTime.parse(a['timestamp']).compareTo(DateTime.parse(b['timestamp'])));

      // Pre-mark all loaded messages as seen so they don't animate on rebuild
      for (final m in conversationServer) {
        final id = m['id'] ?? m['timestamp'];
        if (id != null) _seenMessageIds.add(id);
      }

      if (mounted) {
        setState(() {
          _messages = conversationServer;
          _isLoading = false;
        });
        _scrollToBottom();
      }

      // Отметить как прочитанные сообщения от другого пользователя
      await _markMessagesAsRead(conversationServer);

    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        _showError('Failed to load messages: ${e.toString()}');
      }
    }
  }

  // Отметить сообщения как прочитанные
  Future<void> _markMessagesAsRead(List<Map<String, dynamic>> messages) async {
    if (_token == null) return;
    
    // Найти непрочитанные сообщения от другого пользователя
    final unreadMessages = messages.where((msg) {
      return msg['sender'] == widget.otherUser && 
             msg['recipient'] == widget.currentUser &&
             (msg['status'] as String? ?? 'sent') != 'read';
    }).toList();

    // Обновить статус на "прочитано"
    for (final msg in unreadMessages) {
      final messageId = msg['id'] as int?;
      if (messageId != null) {
        _websocketService.updateMessageStatus(messageId, 'read');
      }
    }
  }

  // Безопасное извлечение реакций из данных сообщения
  Map<String, dynamic>? _safeGetReactions(Map<String, dynamic> message) {
    try {
      final reactions = message['reactions'];
      
      if (reactions == null) {
        return null;
      }
      if (reactions is Map<String, dynamic>) {
        return reactions;
      }
      if (reactions is Map) {
        return Map<String, dynamic>.from(reactions);
      }
      // Если reactions это List или другой тип, возвращаем null
      return null;
    } catch (e) {
      print('ChatScreen: Error parsing reactions: $e');
      return null;
    }
  }

  // _loadLocalMessages removed as unused

  Future<void> _sendMessage() async {
  if (_messageController.text.trim().isEmpty) {
    _showError('Message cannot be empty.');
    return;
  }
  if (_recipientPublicKey == null) {
    _showError('Recipient\'s public key is not available. Cannot send encrypted message.');
    return;
  }
  if (_token == null) {
    _showError('Authentication token missing. Cannot send message.');
    return;
  }

  final messageText = _messageController.text.trim();
  final replyToId = (_replyingTo?['id'] as num?)?.toInt();
  _messageController.clear();
  if (mounted) setState(() => _replyingTo = null);

  try {
    final aesKey = _cryptoService.generateAESKey();
    final encryptionResult = _cryptoService.encryptMessageWithAES(messageText, aesKey);
    // Wrap AES key for recipient
    final encryptedAESKeyForRecipient = _cryptoService.encryptAESKeyWithRSA(aesKey, _recipientPublicKey!);
    // Wrap AES key for self (get own public key via WebSocket)
    String? encryptedAESKeyForSelf;
    try {
      final completer = Completer<void>();
      
      _websocketService.getUserPublicKey(widget.currentUser, onResponse: (userData) {
        final myPubPem = userData['public_key'];
        if (myPubPem != null) {
          final myPublicKey = _cryptoService.importPublicKeyFromPem(myPubPem);
          if (myPublicKey != null) {
            try {
              encryptedAESKeyForSelf = _cryptoService.encryptAESKeyWithRSA(aesKey, myPublicKey);
            } catch (_) {}
          }
        }
        completer.complete();
      });
      
      await completer.future;
    } catch (_) {}
    
    // Store locally first so UI can always show original text
    final sentMessageData = {
      'encrypted_message': encryptionResult['encryptedMessage']!,
      'encrypted_aes_key': encryptedAESKeyForRecipient,
      'iv': encryptionResult['iv']!,
    };
    await _storageService.storeSentMessage(widget.currentUser, widget.otherUser, messageText, sentMessageData);

    // Optimistically update UI
    if (mounted) {
      setState(() {
        _messages.add({
          'sender': widget.currentUser,
          'recipient': widget.otherUser,
          'original_text': messageText,
          'encrypted_message': sentMessageData['encrypted_message'],
          'encrypted_aes_key': sentMessageData['encrypted_aes_key'],
          'iv': sentMessageData['iv'],
          'timestamp': DateTime.now().toUtc().toIso8601String(),
          'is_local': true,
          'is_sent_message': true,
          'status': 'sending',
        });
        _messages.sort((a, b) => DateTime.parse(a['timestamp']).compareTo(DateTime.parse(b['timestamp'])));
      });
      _scrollToBottom();
    }

    // Send via WebSocket
    _websocketService.sendMessage(
      recipient: widget.otherUser,
      encryptedMessage: encryptionResult['encryptedMessage']!,
      encryptedAesKey: encryptedAESKeyForRecipient,
      iv: encryptionResult['iv']!,
      encryptedAesKeys: {
        widget.otherUser: encryptedAESKeyForRecipient,
        if (encryptedAESKeyForSelf != null) widget.currentUser: encryptedAESKeyForSelf!,
      },
      replyToMessageId: replyToId,
    );

    // Stop typing indicator
    _websocketService.stopTyping(widget.otherUser);
  } catch (e) {
    _showError('Error sending message: ${e.toString()}');
  }
}

  String _decryptMessage(Map<String, dynamic> message) {
    try {
      // If this is a sent message with original text, return the original text
      if (message['is_sent_message'] == true && message['original_text'] != null) {
        return message['original_text'];
      }
      
      if (_privateKey == null) {
        print('ChatScreen: Decryption failed - no private key available.');
        return 'Unable to decrypt (no private key)';
      }
      
      // --- START DEBUGGING LOGS ---
      print('ChatScreen: === DECRYPTION DEBUG ===');
      print('ChatScreen: Message keys: ${message.keys.toList()}');
      print('ChatScreen: Decrypting message from ${message['sender']} to ${message['recipient']}');
      print('ChatScreen: Current user: ${widget.currentUser}');
      print('ChatScreen: Is local message: ${message['is_local'] ?? false}');
      print('ChatScreen: Is sent message: ${message['is_sent_message'] ?? false}');
      // --- END DEBUGGING LOGS ---
      
      // If multi-recipient map is present, prefer that path even for own-sent messages
      final Map<String, dynamic>? keyMap = (message['encrypted_aes_keys'] as Map?)?.cast<String, dynamic>();
      if (keyMap == null) {
        // Only decrypt messages that were sent TO the current user (legacy path)
        if (message[ 'recipient'] != widget.currentUser) {
        print('ChatScreen: Skipping decryption - message was not sent to current user');
        return 'Message sent by you';
        }
      }
      
      final encryptedMessage = message['encrypted_message'];
      // Prefer multi-recipient wrapped AES key when available
      final encryptedAESKey = keyMap != null ? keyMap[widget.currentUser] ?? message['encrypted_aes_key'] : message['encrypted_aes_key'];
      final iv = message['iv'];
      
      // --- START DEBUGGING LOGS ---
      print('ChatScreen: encrypted_message: ${encryptedMessage != null ? 'present (${encryptedMessage.length} chars)' : 'NULL'}');
      print('ChatScreen: encrypted_aes_key: ${encryptedAESKey != null ? 'present (${encryptedAESKey.length} chars)' : 'NULL'}');
      print('ChatScreen: iv: ${iv != null ? 'present (${iv.length} chars)' : 'NULL'}');
      // --- END DEBUGGING LOGS ---

      // Check for required fields
      List<String> missingParts = [];
      if (encryptedMessage == null) missingParts.add('encrypted_message');
      if (encryptedAESKey == null) missingParts.add('encrypted_aes_key');
      
      if (missingParts.isNotEmpty) {
        print('ChatScreen: Invalid message format - missing: ${missingParts.join(', ')}');
        print('ChatScreen: Full message structure: $message');
        return 'Invalid message format';
      }
      
      // Handle missing IV - this is a server issue
      if (iv == null) {
        print('ChatScreen: WARNING - Server message missing IV field');
        print('ChatScreen: This is a server-side issue - IV not stored/sent');
        return 'Server message format error (missing IV)';
      }
      
      final aesKey = _cryptoService.decryptAESKeyWithRSA(encryptedAESKey, _privateKey!);
      return _cryptoService.decryptMessageWithAES(encryptedMessage, iv, aesKey);
    } catch (e) {
      print('ChatScreen: Error during decryption: $e');
      print('ChatScreen: Message that caused error: $message');
      return 'Unable to decrypt message';
    }
  }

  String _formatTime(String timestamp) {
    try {
      final dt = DateTime.parse(timestamp).toLocal();
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      return '$hh:$mm';
    } catch (e) {
      return '';
    }
  }

  String _buildDmSubtitle() {
    if (_dmSubtitle.isNotEmpty) return _dmSubtitle;
    // Fallback to online/offline from allUsers/friends if available
    try {
      final friends = _websocketService.friends.value;
      final f = friends.firstWhere((u) => u['username'] == widget.otherUser, orElse: () => {});
      if (f.isNotEmpty == true) {
        if (f['is_online'] == true) return 'online';
        final last = f['last_seen']?.toString();
        if (last != null) {
          final dt = DateTime.tryParse(last)?.toLocal();
          if (dt != null) {
            final hh = dt.hour.toString().padLeft(2, '0');
            final mm = dt.minute.toString().padLeft(2, '0');
            return 'offline · был(а) в $hh:$mm';
          }
        }
        return 'offline';
      }
    } catch (_) {}
    return '';
  }

  String _computeDmStatusSubtitle() {
    // Prefer live online state, else offline with last seen
    try {
      final friends = _websocketService.friends.value;
      final f = friends.firstWhere((u) => u['username'] == widget.otherUser, orElse: () => {});
      if (f.isNotEmpty == true) {
        if (f['is_online'] == true) return 'online';
        final last = f['last_seen']?.toString();
        if (last != null) {
          final dt = DateTime.tryParse(last)?.toLocal();
          if (dt != null) {
            final hh = dt.hour.toString().padLeft(2, '0');
            final mm = dt.minute.toString().padLeft(2, '0');
            return 'offline · был(а) в $hh:$mm';
          }
        }
        return 'offline';
      }
    } catch (_) {}
    return _dmSubtitle.isNotEmpty ? _dmSubtitle : '';
  }

  String _computeDmOfflineSubtitle() {
    // Force offline with last seen if available
    try {
      final friends = _websocketService.friends.value;
      final f = friends.firstWhere((u) => u['username'] == widget.otherUser, orElse: () => {});
      if (f.isNotEmpty == true) {
        final last = f['last_seen']?.toString();
        if (last != null) {
          final dt = DateTime.tryParse(last)?.toLocal();
          if (dt != null) {
            final hh = dt.hour.toString().padLeft(2, '0');
            final mm = dt.minute.toString().padLeft(2, '0');
            return 'offline · был(а) в $hh:$mm';
          }
        }
      }
    } catch (_) {}
    return 'offline';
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

  void _showEncryptionInfo() {
    showDialog(
      context: context,
      builder: (context) => const EncryptionInfoDialog(),
    );
  }

  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(Icons.error_outline, color: ThemeService.white),
              const SizedBox(width: 12),
              Expanded(child: Text(message)),
            ],
          ),
          backgroundColor: ThemeService.errorColor,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          margin: const EdgeInsets.all(16),
        ),
      );
    }
  }

  // Handle text changes for typing status
  void _onTextChanged() {
    if (!_isTyping) {
      _isTyping = true;
      _websocketService.startTyping(widget.otherUser);
    }
    
    // Reset typing timer
    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(milliseconds: 1000), () {
      _isTyping = false;
      _websocketService.stopTyping(widget.otherUser);
    });
  }

  // Update typing status on server (deprecated - now using WebSocket)
  Future<void> _updateTypingStatus(bool isTyping) async {
    try {
      if (_token == null) return;
      
      // Status update handled by WebSocket typing indicator
    } catch (e) {
      print('Error updating typing status: $e');
    }
  }

  // Update own online status
  Future<void> _updateOwnStatus() async {
    try {
      if (_token == null) {
        _token = await _storageService.getToken();
        if (_token == null) return;
      }
      
      // Update last seen in local storage
      await _storageService.updateLastSeen();
      
      // Status update handled by WebSocket connection
    } catch (e) {
      print('Error updating own status: $e');
    }
  }

  // _clearLocalMessages removed as unused

  Future<void> _getRecipientPublicKey() async {
    try {
      // Ensure connected and authenticated before requesting public key
      if (!_websocketService.connected) {
        await _websocketService.connect();
      }
      if (!_websocketService.isAuthenticatedNow) {
        if (_token != null) {
          await _websocketService.authenticate(_token!, widget.currentUser);
        } else {
          await _websocketService.waitForAuthenticated();
        }
      }

      final completer = Completer<void>();
      
      _websocketService.getUserPublicKey(widget.otherUser, onResponse: (userData) {
        print('ChatScreen: Received user data: $userData');
        final publicKeyPem = userData['public_key'];
        if (publicKeyPem != null) {
          _recipientPublicKey = _cryptoService.importPublicKeyFromPem(publicKeyPem);
          print('ChatScreen: Recipient public key imported: ${_recipientPublicKey != null}');
        }
        
        if (_recipientPublicKey == null) {
          if (mounted) {
            _showError('Failed to retrieve recipient\'s public key. Cannot send encrypted messages.');
            setState(() => _isLoading = false);
          }
        }
        
        completer.complete();
      });

      await completer.future;
    } catch (e) {
      print('ChatScreen: Error getting recipient public key: $e');
      if (mounted) {
        _showError('Failed to get recipient public key: ${e.toString()}');
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _initializeWebSocket() async {
    try {
      print('ChatScreen: Initializing WebSocket...');
      
      // Setup WebSocket callbacks
      _websocketService.onNewMessage = _handleNewMessage;
      _websocketService.onMessageSent = _handleMessageSent;
      _websocketService.onReactionUpdated = _handleReactionUpdated;
      _websocketService.onUserTyping = _handleUserTyping;
      _websocketService.onMessageStatusUpdated = _handleMessageStatusUpdated;
      _websocketService.onError = _handleWebSocketError;
      
      // Connect to WebSocket if not already connected
      if (!_websocketService.connected) {
        await _websocketService.connect();
      }
      
      // Authenticate
      if (_token != null) {
        await _websocketService.authenticate(_token!, widget.currentUser);
        _isConnectedToWebSocket = true;
      }
      
      // Load initial messages for this specific chat
      _websocketService.getMessages(otherUser: widget.otherUser);
      
      setState(() => _isLoading = false);
      
    } catch (e) {
      print('ChatScreen: WebSocket initialization error: $e');
      if (mounted) {
        _showError('Failed to connect to real-time messaging: ${e.toString()}');
        setState(() => _isLoading = false);
      }
    }
  }

  void _handleNewMessage(Map<String, dynamic> messageData) {
    print('ChatScreen: Handling new message: $messageData');
    
    // Check if this message is for this chat
    final sender = messageData['sender'];
    final recipient = messageData['recipient'];
    
    if ((sender == widget.otherUser && recipient == widget.currentUser) ||
        (sender == widget.currentUser && recipient == widget.otherUser)) {
      
      // Decrypt and add to messages
      _decryptAndAddMessage(messageData);
      
      // Show notification for messages from other user
      final incomingId = messageData['id'];
      if (sender == widget.otherUser && incomingId != null && !_notifiedMessageIds.contains(incomingId)) {
        _notifiedMessageIds.add(incomingId);
        NotificationService().showLocalNotification(
          id: incomingId as int,
          title: 'New message from ${widget.otherUser}',
          body: 'Tap to view',
        );
        
        // Automatically mark as delivered
        if (messageData['id'] != null) {
          _websocketService.updateMessageStatus(messageData['id'], 'delivered');
          
          // Mark as read after a short delay (simulating user seeing the message)
          Future.delayed(const Duration(seconds: 3), () {
            if (mounted) {
              _websocketService.updateMessageStatus(messageData['id'], 'read');
            }
          });
        }
      }
    }
  }

  void _handleMessageSent(Map<String, dynamic> messageData) {
    print('ChatScreen: Message sent confirmation: $messageData');
    // Update UI to show message as sent
    setState(() {
      bool updated = false;
      // Try to find by id first
      for (var i = 0; i < _messages.length; i++) {
        if (_messages[i]['id'] == messageData['id']) {
          _messages[i]['status'] = 'sent';
          updated = true;
          break;
        }
      }
      // If not found, try to match by IV for the last local sending message from me
      if (!updated && messageData['iv'] != null) {
        for (var i = _messages.length - 1; i >= 0; i--) {
          final m = _messages[i];
          if (m['sender'] == widget.currentUser &&
              m['recipient'] == widget.otherUser &&
              m['status'] == 'sending' &&
              m['iv'] == messageData['iv']) {
            _messages[i]['id'] = messageData['id'];
            _messages[i]['status'] = 'sent';
            updated = true;
            break;
          }
        }
      }
      // As a fallback, insert the confirmed message so it persists in the list
      if (!updated) {
        _messages.add(messageData);
        _messages.sort((a, b) => DateTime.parse(a['timestamp']).compareTo(DateTime.parse(b['timestamp'])));
      }
    });
  }

  void _handleReactionUpdated(Map<String, dynamic> reactionData) {
    print('ChatScreen: Reaction updated: $reactionData');
    setState(() {
      // Update reactions in messages list
      for (var i = 0; i < _messages.length; i++) {
        if (_messages[i]['id'] == reactionData['target_id'] && 
            reactionData['target_type'] == 'dm') {
          _messages[i]['reactions'] = reactionData['reactions'] ?? {};
          break;
        }
      }
    });
  }

  void _handleUserTyping(String username, String? typingTo, bool isTyping) {
    print('ChatScreen: User typing event - username: $username, typingTo: $typingTo, isTyping: $isTyping');
    if (username == widget.otherUser && typingTo == widget.currentUser) {
      print('ChatScreen: Updating typing indicator for ${widget.otherUser}');
      if (!mounted) return;
      setState(() {
        _dmSubtitle = isTyping ? 'печатает…' : _computeDmStatusSubtitle();
      });
    }
  }

  void _handleWebSocketError(String error) {
    print('ChatScreen: WebSocket error: $error');
    if (mounted) {
      _showError('Connection error: $error');
    }
  }

  void _handleMessageStatusUpdated(Map<String, dynamic> statusData) {
    print('ChatScreen: Message status updated: $statusData');
    setState(() {
      // Update message status in local list
      for (var i = 0; i < _messages.length; i++) {
        if (_messages[i]['id'] == statusData['message_id']) {
          _messages[i]['status'] = statusData['status'];
          break;
        }
      }
    });
  }

  void _decryptAndAddMessage(Map<String, dynamic> messageData) {
    try {
      // Decrypt the message
      final String? encryptedMessage = messageData['encrypted_message'] as String?;
      // Prefer multi-recipient map key for current user when available
      String? encryptedAesKey;
      try {
        final Map<String, dynamic>? keyMap = (messageData['encrypted_aes_keys'] as Map?)?.cast<String, dynamic>();
        if (keyMap != null) {
          encryptedAesKey = keyMap[widget.currentUser] as String?;
        }
      } catch (_) {}
      encryptedAesKey ??= messageData['encrypted_aes_key'] as String?;
      final String? iv = messageData['iv'] as String?;
      
      String decryptedContent = '';
      if (_privateKey != null && encryptedAesKey != null && encryptedMessage != null && iv != null) {
        final aesKey = _cryptoService.decryptAESKeyWithRSA(encryptedAesKey, _privateKey!);
        decryptedContent = _cryptoService.decryptMessageWithAES(encryptedMessage, iv, aesKey);
      } else {
        // Fallbacks for incomplete payloads
        if (messageData['is_sent_message'] == true && messageData['original_text'] != null) {
          decryptedContent = messageData['original_text'];
        } else {
          decryptedContent = 'Unable to decrypt message';
        }
      }
      
      // Add reactions if present
      final reactions = messageData['reactions'] ?? {};
      
      final processedMessage = {
        'id': messageData['id'],
        'sender': messageData['sender'],
        'recipient': messageData['recipient'],
        'content': decryptedContent,
        'timestamp': messageData['timestamp'],
        'status': messageData['status'] ?? 'sent',
        'reactions': reactions,
      };
      
      setState(() {
        // Add to beginning of list (newest first)
        _messages.insert(0, processedMessage);
        // Sort by timestamp to maintain order
        _messages.sort((a, b) => DateTime.parse(b['timestamp']).compareTo(DateTime.parse(a['timestamp'])));
      });
      
    } catch (e) {
      print('ChatScreen: Error decrypting message: $e');
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _messageAnimationController.dispose();
    _inputScrollController.dispose();
    _typingTimer?.cancel(); // Cancel typing timer
    _statusUpdateTimer?.cancel(); // Cancel status update timer
    
    if (_wsMessagesListener != null) {
      _websocketService.messages.removeListener(_wsMessagesListener!);
      _wsMessagesListener = null;
    }
    if (_scrollController.hasListeners) {
      _scrollController.removeListener(_onScroll);
    }
    // Clear WebSocket callbacks
    if (_isConnectedToWebSocket) {
      _websocketService.onNewMessage = null;
      _websocketService.onMessageSent = null;
      _websocketService.onReactionUpdated = null;
      _websocketService.onUserTyping = null;
      _websocketService.onMessageStatusUpdated = null;
      _websocketService.onError = null;
    }
    
    super.dispose();
  }
}