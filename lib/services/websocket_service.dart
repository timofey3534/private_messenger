import 'dart:async';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:flutter/foundation.dart';
import '../config/app_config.dart';

class WebSocketService {
  static final WebSocketService _instance = WebSocketService._internal();
  factory WebSocketService() => _instance;
  WebSocketService._internal();

  // Single source of truth — see [AppConfig.baseUrl]
  static const String baseUrl = AppConfig.baseUrl;

  IO.Socket? _socket;
  bool _isConnected = false;
  bool _isAuthenticated = false;
  String? _currentUsername;
  String? _currentToken;

  // Event notifiers
  final ValueNotifier<bool> isConnected = ValueNotifier<bool>(false);
  final ValueNotifier<List<Map<String, dynamic>>> messages = ValueNotifier<List<Map<String, dynamic>>>([]);
  final ValueNotifier<List<Map<String, dynamic>>> onlineUsers = ValueNotifier<List<Map<String, dynamic>>>([]);
  final ValueNotifier<Map<String, dynamic>?> typingIndicator = ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<Map<String, dynamic>?> lastReactionUpdate = ValueNotifier<Map<String, dynamic>?>(null);
  final ValueNotifier<List<Map<String, dynamic>>> friendRequests = ValueNotifier<List<Map<String, dynamic>>>([]);
  final ValueNotifier<List<Map<String, dynamic>>> friends = ValueNotifier<List<Map<String, dynamic>>>([]);
  final ValueNotifier<List<Map<String, dynamic>>> allUsers = ValueNotifier<List<Map<String, dynamic>>>([]);
  final ValueNotifier<List<Map<String, dynamic>>> channels = ValueNotifier<List<Map<String, dynamic>>>([]);
  final ValueNotifier<List<Map<String, dynamic>>> groups = ValueNotifier<List<Map<String, dynamic>>>([]);
  // Groups: membership and messages
  final ValueNotifier<Map<int, List<String>>> groupMembers = ValueNotifier<Map<int, List<String>>>({});
  final ValueNotifier<Map<int, List<Map<String, dynamic>>>> groupMessages = ValueNotifier<Map<int, List<Map<String, dynamic>>>>({});
  final ValueNotifier<Map<int, Set<String>>> groupTyping = ValueNotifier<Map<int, Set<String>>>({});

  // Pending getUserPublicKey callbacks, keyed by username
  final Map<String, List<void Function(Map<String, dynamic>)>> _publicKeyCallbacks = {};

  // Callbacks
  void Function(Map<String, dynamic>)? onNewMessage;
  void Function(Map<String, dynamic>)? onMessageSent;
  void Function(Map<String, dynamic>)? onReactionUpdated;
  void Function(String, bool)? onUserOnlineStatusChanged;
  void Function(String, String?, bool)? onUserTyping;
  void Function(Map<String, dynamic>)? onFriendRequestReceived;
  void Function(Map<String, dynamic>)? onFriendRequestResponse;
  void Function(Map<String, dynamic>)? onMessageStatusUpdated;
  void Function(String)? onError;

  // Group key distribution callbacks
  void Function(int groupId, List<Map<String, dynamic>> keys)? onGroupKeysReceived;
  void Function(int groupId, int keyVersion)? onGroupKeysAvailable;
  void Function(int groupId, String requester, String requesterPublicKey, int maxVersion)? onGroupKeyRequested;

  // Roles & moderation callbacks
  void Function(int groupId, List<Map<String, dynamic>> roles)? onGroupRolesData;
  void Function(int groupId, List<Map<String, dynamic>> members, List<Map<String, dynamic>> bans)? onGroupMembersWithRoles;
  void Function(int groupId)? onGroupRolesChanged; // roles created/updated/deleted/assigned
  void Function(int groupId)? onKickedFromGroup;
  void Function(int groupId, String reason)? onBannedFromGroup;

  bool get isAuthenticatedNow => _isAuthenticated;

  /// Wait until authenticated (or timeout).
  Future<void> waitForAuthenticated({Duration timeout = const Duration(seconds: 8)}) async {
    if (_isAuthenticated) return;
    final completer = Completer<void>();
    late void Function(dynamic) handler;
    handler = (_) {
      if (!completer.isCompleted) completer.complete();
    };
    _socket?.once('authenticated', handler);
    try {
      await completer.future.timeout(timeout, onTimeout: () {});
    } finally {
      _socket?.off('authenticated', handler);
    }
  }

  /// Wait until the socket is connected (or timeout).
  Future<void> waitForConnection({Duration timeout = const Duration(seconds: 8)}) async {
    if (_isConnected) return;
    final completer = Completer<void>();
    late VoidCallback listener;
    listener = () {
      if (isConnected.value && !completer.isCompleted) completer.complete();
    };
    isConnected.addListener(listener);
    try {
      await completer.future.timeout(timeout, onTimeout: () {});
    } finally {
      isConnected.removeListener(listener);
    }
  }

  Future<void> connect() async {
    // Already connected — nothing to do.
    if (_socket != null && _socket!.connected) {
      _isConnected = true;
      isConnected.value = true;
      return;
    }
    // Socket exists but disconnected — reconnect and wait.
    if (_socket != null && _socket!.disconnected) {
      _socket!.connect();
      await waitForConnection();
      return;
    }
    // Connecting state — just wait.
    if (_socket != null) {
      await waitForConnection();
      return;
    }
    try {
      print('WebSocketService: Connecting to $baseUrl');
      
      _socket = IO.io(baseUrl, IO.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .build());

      _socket!.onConnect((_) {
        print('WebSocketService: Connected to server');
        _isConnected = true;
        isConnected.value = true;
        // Re-authenticate automatically if we have credentials (handles reconnects).
        if (_currentToken != null && _currentUsername != null) {
          print('WebSocketService: Re-authenticating after (re)connect...');
          _socket!.emit('authenticate', {'token': _currentToken!});
        }
      });

      _socket!.onDisconnect((_) {
        print('WebSocketService: Disconnected from server');
        _isConnected = false;
        _isAuthenticated = false;
        isConnected.value = false;
      });

      _socket!.on('connection_established', (data) {
        print('WebSocketService: Connection established: $data');
      });

      _socket!.on('authenticated', (data) {
        print('WebSocketService: Authenticated: $data');
        _currentUsername = data['username'];
        _isAuthenticated = true;
      });

      _socket!.on('auth_error', (data) {
        print('WebSocketService: Auth error: $data');
        if (onError != null) {
          onError!(data['message'] ?? 'Authentication failed');
        }
      });

      _socket!.on('error', (data) {
        print('WebSocketService: Error: $data');
        if (onError != null) {
          onError!(data['message'] ?? 'Unknown error');
        }
      });

      // Message events
      _socket!.on('new_message', (data) {
        print('WebSocketService: New message received: $data');
        _handleNewMessage(data);
      });

      _socket!.on('message_sent', (data) {
        print('WebSocketService: Message sent confirmation: $data');
        final msg = Map<String, dynamic>.from(data);
        // Update messages list so sender sees it persistently
        final current = List<Map<String, dynamic>>.from(messages.value);
        current.removeWhere((m) => m['id'] == msg['id']);
        current.insert(0, msg);
        messages.value = current;
        if (onMessageSent != null) onMessageSent!(msg);
      });

      _socket!.on('messages_data', (data) {
        print('WebSocketService: Messages data received: ${data['messages']?.length ?? 0} messages');
        _handleMessagesData(data);
      });

      // Reaction events
      _socket!.on('reaction_updated', (data) {
        print('WebSocketService: Reaction updated: $data');
        _handleReactionUpdate(data);
      });

      // User status events
      _socket!.on('user_online', (data) {
        print('WebSocketService: User online: ${data['username']}');
        final username = data['username'] as String?;
        if (username != null) {
          // Update friends list
          final updatedFriends = List<Map<String, dynamic>>.from(friends.value);
          for (var i = 0; i < updatedFriends.length; i++) {
            if (updatedFriends[i]['username'] == username) {
              updatedFriends[i] = {
                ...updatedFriends[i],
                'is_online': true,
                'last_seen': DateTime.now().toUtc().toIso8601String(),
              };
            }
          }
          friends.value = updatedFriends;

          // Update all users list
          final updatedAll = List<Map<String, dynamic>>.from(allUsers.value);
          for (var i = 0; i < updatedAll.length; i++) {
            if (updatedAll[i]['username'] == username) {
              updatedAll[i] = {
                ...updatedAll[i],
                'is_online': true,
                'last_seen': DateTime.now().toUtc().toIso8601String(),
              };
            }
          }
          allUsers.value = updatedAll;

          if (onUserOnlineStatusChanged != null) {
            onUserOnlineStatusChanged!(username, true);
          }
        }
      });

      _socket!.on('user_offline', (data) {
        print('WebSocketService: User offline: ${data['username']}');
        final username = data['username'] as String?;
        if (username != null) {
          // Update friends list
          final updatedFriends = List<Map<String, dynamic>>.from(friends.value);
          for (var i = 0; i < updatedFriends.length; i++) {
            if (updatedFriends[i]['username'] == username) {
              updatedFriends[i] = {
                ...updatedFriends[i],
                'is_online': false,
                'last_seen': DateTime.now().toUtc().toIso8601String(),
              };
            }
          }
          friends.value = updatedFriends;

          // Update all users list
          final updatedAll = List<Map<String, dynamic>>.from(allUsers.value);
          for (var i = 0; i < updatedAll.length; i++) {
            if (updatedAll[i]['username'] == username) {
              updatedAll[i] = {
                ...updatedAll[i],
                'is_online': false,
                'last_seen': DateTime.now().toUtc().toIso8601String(),
              };
            }
          }
          allUsers.value = updatedAll;

          if (onUserOnlineStatusChanged != null) {
            onUserOnlineStatusChanged!(username, false);
          }
        }
      });

      // Typing events
      _socket!.on('user_typing', (data) {
        print('WebSocketService: User typing: $data');
        _handleTypingIndicator(data);
      });

      // Online users
      _socket!.on('online_users', (data) {
        print('WebSocketService: Online users: ${data['users']?.length ?? 0} users');
        if (data['users'] != null) {
          onlineUsers.value = List<Map<String, dynamic>>.from(data['users']);
        }
      });

      // Friend request events
      _socket!.on('friend_request_received', (data) {
        print('WebSocketService: Friend request received: $data');
        _handleFriendRequestReceived(data);
      });

      _socket!.on('friend_request_sent', (data) {
        print('WebSocketService: Friend request sent: $data');
        // Update UI to show request was sent
      });

      _socket!.on('friend_request_response', (data) {
        print('WebSocketService: Friend request response: $data');
        if (onFriendRequestResponse != null) {
          onFriendRequestResponse!(Map<String, dynamic>.from(data));
        }
      });

      _socket!.on('friend_request_responded', (data) {
        print('WebSocketService: Friend request responded: $data');
        // Update local friend requests list
        _updateFriendRequestsList();
      });

      _socket!.on('friend_requests_data', (data) {
        print('WebSocketService: Friend requests data: $data');
        _handleFriendRequestsData(data);
      });

      _socket!.on('friends_data', (data) {
        print('WebSocketService: Friends data: ${data['friends']?.length ?? 0} friends');
        if (data['friends'] != null) {
          friends.value = List<Map<String, dynamic>>.from(data['friends']);
        }
      });

      // Message status events
      _socket!.on('message_status_updated', (data) {
        print('WebSocketService: Message status updated: $data');
        _handleMessageStatusUpdate(data);
      });

      // User data events
      _socket!.on('user_public_key', (data) {
        final map = Map<String, dynamic>.from(data as Map);
        final username = map['username'] as String?;
        if (username != null) {
          final cbs = _publicKeyCallbacks.remove(username);
          if (cbs != null) {
            for (final cb in cbs) cb(map);
          }
        }
      });

      _socket!.on('all_users_data', (data) {
        print('WebSocketService: All users data: ${data['users']?.length ?? 0} users');
        if (data['users'] != null) {
          allUsers.value = List<Map<String, dynamic>>.from(data['users']);
        }
      });

      _socket!.on('channels_data', (data) {
        print('WebSocketService: Channels data: ${data['channels']?.length ?? 0} channels');
        if (data['channels'] != null) {
          channels.value = List<Map<String, dynamic>>.from(data['channels']);
        }
      });

      _socket!.on('groups_data', (data) {
        print('WebSocketService: Groups data: ${data['groups']?.length ?? 0} groups');
        if (data['groups'] != null) {
          groups.value = List<Map<String, dynamic>>.from(data['groups']);
        }
      });

      // Group events
      _socket!.on('group_members', (data) {
        final groupId = (data['group_id'] as num).toInt();
        final members = List<String>.from(data['members'] ?? []);
        final next = Map<int, List<String>>.from(groupMembers.value);
        next[groupId] = members;
        groupMembers.value = next;
      });

      _socket!.on('group_messages_data', (data) {
        final groupId = (data['group_id'] as num).toInt();
        final msgs = List<Map<String, dynamic>>.from(data['messages'] ?? []);
        final next = Map<int, List<Map<String, dynamic>>>.from(groupMessages.value);
        next[groupId] = msgs;
        groupMessages.value = next;
      });

      _socket!.on('group_new_message', (data) {
        final groupId = (data['group_id'] as num).toInt();
        final message = Map<String, dynamic>.from(data);
        final next = Map<int, List<Map<String, dynamic>>>.from(groupMessages.value);
        final list = List<Map<String, dynamic>>.from(next[groupId] ?? const []);
        list.add(message);
        next[groupId] = list;
        groupMessages.value = next;
      });

      _socket!.on('message_deleted', (data) {
        final messageId = (data['message_id'] as num).toInt();
        final updated = List<Map<String, dynamic>>.from(messages.value);
        updated.removeWhere((m) => m['id'] == messageId);
        messages.value = updated;
      });

      _socket!.on('group_message_deleted', (data) {
        final groupId   = (data['group_id']   as num).toInt();
        final messageId = (data['message_id'] as num).toInt();
        final allGroups = Map<int, List<Map<String, dynamic>>>.from(groupMessages.value);
        if (allGroups.containsKey(groupId)) {
          allGroups[groupId] = allGroups[groupId]!
              .where((m) => m['id'] != messageId)
              .toList();
          groupMessages.value = allGroups;
        }
      });

      _socket!.on('group_user_typing', (data) {
        final groupId = (data['group_id'] as num).toInt();
        final username = data['username'] as String?;
        final isTyping = data['is_typing'] == true;
        if (username == null) return;
        final typingMap = Map<int, Set<String>>.from(groupTyping.value);
        final current = Set<String>.from(typingMap[groupId] ?? const {});
        if (isTyping) {
          current.add(username);
        } else {
          current.remove(username);
        }
        typingMap[groupId] = current;
        groupTyping.value = typingMap;
      });

      // Group key events
      _socket!.on('group_keys_data', (data) {
        final groupId = (data['group_id'] as num).toInt();
        final keys = List<Map<String, dynamic>>.from(
          (data['keys'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
        );
        if (onGroupKeysReceived != null) onGroupKeysReceived!(groupId, keys);
      });

      _socket!.on('group_keys_available', (data) {
        final groupId = (data['group_id'] as num).toInt();
        final keyVersion = (data['key_version'] as num).toInt();
        if (onGroupKeysAvailable != null) onGroupKeysAvailable!(groupId, keyVersion);
      });

      _socket!.on('group_key_requested', (data) {
        final groupId = (data['group_id'] as num).toInt();
        final requester = data['requester'] as String? ?? '';
        final requesterPublicKey = data['requester_public_key'] as String? ?? '';
        final maxVersion = (data['max_version'] as num?)?.toInt() ?? 1;
        if (onGroupKeyRequested != null) {
          onGroupKeyRequested!(groupId, requester, requesterPublicKey, maxVersion);
        }
      });

      // ── Roles & moderation events ──
      _socket!.on('group_roles_data', (data) {
        final groupId = (data['group_id'] as num).toInt();
        final roles = List<Map<String, dynamic>>.from(
          (data['roles'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
        if (onGroupRolesData != null) onGroupRolesData!(groupId, roles);
      });

      _socket!.on('group_roles_updated', (data) {
        final groupId = (data['group_id'] as num).toInt();
        final roles = List<Map<String, dynamic>>.from(
          (data['roles'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
        if (onGroupRolesData != null) onGroupRolesData!(groupId, roles);
        if (onGroupRolesChanged != null) onGroupRolesChanged!(groupId);
      });

      _socket!.on('group_members_with_roles', (data) {
        final groupId = (data['group_id'] as num).toInt();
        final members = List<Map<String, dynamic>>.from(
          (data['members'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
        final bans = List<Map<String, dynamic>>.from(
          (data['bans'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
        if (onGroupMembersWithRoles != null) onGroupMembersWithRoles!(groupId, members, bans);
      });

      for (final ev in ['group_role_created', 'group_role_updated', 'group_role_deleted',
                        'group_role_assigned', 'group_member_kicked', 'group_member_banned',
                        'group_member_unbanned']) {
        _socket!.on(ev, (data) {
          final groupId = (data['group_id'] as num?)?.toInt();
          if (groupId != null && onGroupRolesChanged != null) onGroupRolesChanged!(groupId);
        });
      }

      _socket!.on('you_were_kicked', (data) {
        final groupId = (data['group_id'] as num).toInt();
        if (onKickedFromGroup != null) onKickedFromGroup!(groupId);
      });

      _socket!.on('you_were_banned', (data) {
        final groupId = (data['group_id'] as num).toInt();
        final reason = data['reason'] as String? ?? '';
        if (onBannedFromGroup != null) onBannedFromGroup!(groupId, reason);
      });

      if (_socket!.disconnected) {
        _socket!.connect();
      }
      // Wait until actually connected before returning.
      await waitForConnection();
    } catch (e) {
      print('WebSocketService: Connection error: $e');
      if (onError != null) {
        onError!('Connection failed: $e');
      }
    }
  }

  Future<Map<String, dynamic>> login(String username, String password) async {
    if (!_isConnected || _socket == null) {
      throw Exception('Not connected to server');
    }

    final completer = Completer<Map<String, dynamic>>();
    
    // Listen for login response
    _socket!.once('login_response', (data) {
      completer.complete(Map<String, dynamic>.from(data));
    });
    
    // Send login request
    _socket!.emit('login', {
      'username': username,
      'password': password,
    });
    
    return completer.future;
  }

  Future<Map<String, dynamic>> register(String username, String password, String publicKey) async {
    if (!_isConnected || _socket == null) {
      throw Exception('Not connected to server');
    }

    final completer = Completer<Map<String, dynamic>>();
    
    // Listen for register response
    _socket!.once('register_response', (data) {
      completer.complete(Map<String, dynamic>.from(data));
    });
    
    // Send register request
    _socket!.emit('register', {
      'username': username,
      'password': password,
      'public_key': publicKey,
    });
    
    return completer.future;
  }

  Future<Map<String, dynamic>> getUserProfile(String username) async {
    if (!_isConnected || _socket == null) {
      throw Exception('Not connected to server');
    }

    final completer = Completer<Map<String, dynamic>>();

    void handler(dynamic data) {
      if (!completer.isCompleted) {
        completer.complete(Map<String, dynamic>.from(data as Map));
      }
    }

    _socket!.on('user_profile_data', handler);
    _socket!.emit('get_user_profile', {'username': username});

    return completer.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () {
        _socket!.off('user_profile_data', handler);
        throw Exception('Profile request timed out');
      },
    ).whenComplete(() => _socket!.off('user_profile_data', handler));
  }

  Future<void> authenticate(String token, String username) async {
    if (!_isConnected || _socket == null) {
      throw Exception('Not connected to server');
    }
    // If already authenticated with the same user, no-op.
    if (_isAuthenticated && _currentUsername == username) return;

    _currentToken = token;
    _currentUsername = username;

    final completer = Completer<void>();

    void onAuth(dynamic _) {
      if (!completer.isCompleted) completer.complete();
    }
    void onErr(dynamic _) {
      if (!completer.isCompleted) completer.complete();
    }

    _socket!.once('authenticated', onAuth);
    _socket!.once('auth_error', onErr);

    print('WebSocketService: Sending authenticate event...');
    _socket!.emit('authenticate', {'token': token});

    await completer.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () {},
    );
  }

  void sendMessage({
    required String recipient,
    required String encryptedMessage,
    required String encryptedAesKey,
    required String iv,
    Map<String, String>? encryptedAesKeys,
    int? replyToMessageId,
  }) {
    if (!_isConnected || _socket == null) {
      throw Exception('Not connected to server');
    }

    _socket!.emit('send_message', {
      'recipient': recipient,
      'encrypted_message': encryptedMessage,
      'encrypted_aes_key': encryptedAesKey,
      'iv': iv,
      if (encryptedAesKeys != null) 'encrypted_aes_keys': encryptedAesKeys,
      if (replyToMessageId != null) 'reply_to_message_id': replyToMessageId,
    });
  }

  void getMessages({String? otherUser}) {
    if (!_isConnected || _socket == null) {
      throw Exception('Not connected to server');
    }

    final data = <String, dynamic>{};
    if (otherUser != null) {
      data['other_user'] = otherUser;
    }

    _socket!.emit('get_messages', data);
  }

  void toggleReaction({
    required String targetType,
    required int targetId,
    required String emoji,
  }) {
    if (!_isConnected || _socket == null) {
      throw Exception('Not connected to server');
    }

    _socket!.emit('toggle_reaction', {
      'target_type': targetType,
      'target_id': targetId,
      'emoji': emoji,
    });
  }

  void startTyping(String typingTo) {
    if (!_isConnected || _socket == null) return;

    _socket!.emit('typing_start', {'typing_to': typingTo});
  }

  void stopTyping(String typingTo) {
    if (!_isConnected || _socket == null) return;

    _socket!.emit('typing_stop', {'typing_to': typingTo});
  }

  void getOnlineUsers() {
    if (!_isConnected || _socket == null) return;

    _socket!.emit('get_online_users', {});
  }

  void sendFriendRequest(String toUser) {
    if (!_isConnected || _socket == null) {
      throw Exception('Not connected to server');
    }

    if (_currentUsername == null || _currentToken == null) {
      throw Exception('Not authenticated. Please authenticate first.');
    }

    print('WebSocketService: Sending friend request to $toUser as $_currentUsername');
    _socket!.emit('send_friend_request', {
      'to_user': toUser,
    });
  }

  void respondToFriendRequest(int requestId, String action) {
    if (!_isConnected || _socket == null) {
      throw Exception('Not connected to server');
    }

    _socket!.emit('respond_friend_request', {
      'request_id': requestId,
      'action': action, // 'accept' or 'reject'
    });
  }

  void getFriendRequests() {
    if (!_isConnected || _socket == null) return;

    _socket!.emit('get_friend_requests', {});
  }

  void getFriends() {
    if (!_isConnected || _socket == null) return;

    _socket!.emit('get_friends', {});
  }

  void updateMessageStatus(int messageId, String status) {
    if (!_isConnected || _socket == null) return;

    _socket!.emit('update_message_status', {
      'message_id': messageId,
      'status': status, // 'delivered' or 'read'
    });
  }

  void getUserPublicKey(String username, {Function(Map<String, dynamic>)? onResponse}) {
    if (!_isConnected || _socket == null) {
      throw Exception('Not connected to server');
    }

    if (onResponse != null) {
      _publicKeyCallbacks.putIfAbsent(username, () => []).add(onResponse);
    }

    _socket!.emit('get_user_public_key', {'username': username});
  }

  void getAllUsers() {
    if (!_isConnected || _socket == null) return;

    _socket!.emit('get_all_users', {});
  }

  void getChannels() {
    if (!_isConnected || _socket == null) return;

    _socket!.emit('get_channels', {});
  }

  void getGroups() {
    if (!_isConnected || _socket == null) return;

    _socket!.emit('get_groups', {});
  }

  // --- Groups API ---
  void getGroupMembers(int groupId) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('get_group_members', {'group_id': groupId});
  }

  void joinGroup(int groupId) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('join_group', {'group_id': groupId});
  }

  void getGroupMessages(int groupId) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('get_group_messages', {'group_id': groupId});
  }

  // per_participant mode
  void createGroupMessage({
    required int groupId,
    required String encryptedMessage,
    required String iv,
    required Map<String, String> encryptedAesKeys,
    int? replyToMessageId,
  }) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('create_group_message', {
      'group_id': groupId,
      'encrypted_message': encryptedMessage,
      'iv': iv,
      'encrypted_aes_keys': encryptedAesKeys,
      if (replyToMessageId != null) 'reply_to_message_id': replyToMessageId,
    });
  }

  // shared_key mode
  void createGroupMessageSharedKey({
    required int groupId,
    required String encryptedMessage,
    required String iv,
    required int keyVersion,
    int? replyToMessageId,
  }) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('create_group_message', {
      'group_id': groupId,
      'encrypted_message': encryptedMessage,
      'iv': iv,
      'key_version': keyVersion,
      if (replyToMessageId != null) 'reply_to_message_id': replyToMessageId,
    });
  }

  void distributeGroupKeys({
    required int groupId,
    required int keyVersion,
    required List<Map<String, String>> keys, // [{username, encrypted_key}]
  }) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('distribute_group_keys', {
      'group_id': groupId,
      'key_version': keyVersion,
      'keys': keys,
    });
  }

  void getGroupKeys(int groupId) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('get_group_keys', {'group_id': groupId});
  }

  void requestGroupKeyForMember(int groupId, String myPublicKey) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('request_group_key_for_member', {
      'group_id': groupId,
      'public_key': myPublicKey,
    });
  }

  void deleteMessage(int messageId) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('delete_message', {'message_id': messageId});
  }

  void deleteGroupMessage(int messageId) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('delete_group_message', {'message_id': messageId});
  }

  void setGroupLastRead(int groupId) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('set_group_last_read', {'group_id': groupId});
  }

  void startTypingInGroup(int groupId) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('group_typing_start', {'group_id': groupId});
  }

  void stopTypingInGroup(int groupId) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('group_typing_stop', {'group_id': groupId});
  }

  // ─── Roles & moderation ───────────────────────────────────────────────────
  void getGroupRoles(int groupId) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('get_group_roles', {'group_id': groupId});
  }

  void getGroupMembersWithRoles(int groupId) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('get_group_members_with_roles', {'group_id': groupId});
  }

  void createGroupRole({
    required int groupId,
    required String name,
    required String color,
    required Map<String, bool> permissions,
    int position = 1,
  }) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('create_group_role', {
      'group_id': groupId, 'name': name, 'color': color,
      'permissions': permissions, 'position': position,
    });
  }

  void updateGroupRole({
    required int roleId,
    String? name,
    String? color,
    Map<String, bool>? permissions,
    int? position,
  }) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('update_group_role', {
      'role_id': roleId,
      if (name != null) 'name': name,
      if (color != null) 'color': color,
      if (permissions != null) 'permissions': permissions,
      if (position != null) 'position': position,
    });
  }

  void deleteGroupRole(int roleId) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('delete_group_role', {'role_id': roleId});
  }

  void assignGroupRole({required int groupId, required String targetUsername, int? roleId}) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('assign_group_role', {
      'group_id': groupId, 'target_username': targetUsername, 'role_id': roleId,
    });
  }

  void kickGroupMember(int groupId, String targetUsername) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('kick_group_member', {'group_id': groupId, 'target_username': targetUsername});
  }

  void banGroupMember(int groupId, String targetUsername, {String reason = ''}) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('ban_group_member',
      {'group_id': groupId, 'target_username': targetUsername, 'reason': reason});
  }

  void unbanGroupMember(int groupId, String targetUsername) {
    if (!_isConnected || _socket == null) return;
    _socket!.emit('unban_group_member', {'group_id': groupId, 'target_username': targetUsername});
  }

  void _handleNewMessage(dynamic data) {
    final messageData = Map<String, dynamic>.from(data);
    
    // Add to messages list
    final currentMessages = List<Map<String, dynamic>>.from(messages.value);
    currentMessages.insert(0, messageData);
    messages.value = currentMessages;

    // Call callback
    if (onNewMessage != null) {
      onNewMessage!(messageData);
    }
  }

  void _handleMessagesData(dynamic data) {
    if (data['messages'] != null) {
      final messagesList = List<Map<String, dynamic>>.from(data['messages']);
      messages.value = messagesList;
    }
  }

  void _handleReactionUpdate(dynamic data) {
    final reactionData = Map<String, dynamic>.from(data);
    lastReactionUpdate.value = reactionData;

    final targetType = reactionData['target_type'] as String?;
    final targetId = reactionData['target_id'];
    final reactions = reactionData['reactions'];

    if (targetType == 'dm') {
      final updated = List<Map<String, dynamic>>.from(messages.value);
      for (int i = 0; i < updated.length; i++) {
        if (updated[i]['id'] == targetId) {
          updated[i] = {...updated[i], 'reactions': reactions};
          break;
        }
      }
      messages.value = updated;
    } else if (targetType == 'group_message') {
      final allGroups = Map<int, List<Map<String, dynamic>>>.from(groupMessages.value);
      for (final groupId in allGroups.keys) {
        final list = allGroups[groupId]!;
        bool found = false;
        final updated = list.map((m) {
          if (m['id'] == targetId) { found = true; return {...m, 'reactions': reactions}; }
          return m;
        }).toList();
        if (found) { allGroups[groupId] = updated; break; }
      }
      groupMessages.value = allGroups;
    }
    // channel_post reactions — channels screen reads its own list; notify via callback
    if (onReactionUpdated != null) onReactionUpdated!(reactionData);
  }

  void _handleTypingIndicator(dynamic data) {
    final typingData = Map<String, dynamic>.from(data);
    
    if (typingData['is_typing'] == true) {
      typingIndicator.value = typingData;
    } else {
      // Clear typing indicator if it's from the same user
      if (typingIndicator.value?['username'] == typingData['username']) {
        typingIndicator.value = null;
      }
    }

    // Call callback
    if (onUserTyping != null) {
      onUserTyping!(
        typingData['username'],
        typingData['typing_to'],
        typingData['is_typing'] ?? false,
      );
    }
  }

  void disconnect() {
    if (_socket != null) {
      _socket!.disconnect();
      _socket = null;
    }
    _isConnected = false;
    _currentUsername = null;
    _currentToken = null;
    isConnected.value = false;
  }

  // Getters
  bool get connected => _isConnected;
  String? get currentUsername => _currentUsername;
  
  void _handleFriendRequestReceived(dynamic data) {
    final requestData = Map<String, dynamic>.from(data);
    
    // Add to friend requests list
    final currentRequests = List<Map<String, dynamic>>.from(friendRequests.value);
    currentRequests.add(requestData);
    friendRequests.value = currentRequests;

    // Call callback
    if (onFriendRequestReceived != null) {
      onFriendRequestReceived!(requestData);
    }
  }

  void _handleFriendRequestsData(dynamic data) {
    final incoming = data['incoming'] as List<dynamic>? ?? [];
    final outgoing = data['outgoing'] as List<dynamic>? ?? [];
    
    // Combine incoming and outgoing requests
    final allRequests = <Map<String, dynamic>>[];
    allRequests.addAll(incoming.cast<Map<String, dynamic>>());
    allRequests.addAll(outgoing.cast<Map<String, dynamic>>());
    
    friendRequests.value = allRequests;
  }

  void _handleMessageStatusUpdate(dynamic data) {
    final statusData = Map<String, dynamic>.from(data);
    
    // Update message status in local messages
    final currentMessages = List<Map<String, dynamic>>.from(messages.value);
    for (int i = 0; i < currentMessages.length; i++) {
      if (currentMessages[i]['id'] == statusData['message_id']) {
        currentMessages[i]['status'] = statusData['status'];
        break;
      }
    }
    messages.value = currentMessages;

    // Call callback
    if (onMessageStatusUpdated != null) {
      onMessageStatusUpdated!(statusData);
    }
  }

  void _updateFriendRequestsList() {
    // Refresh friend requests list
    getFriendRequests();
  }

  void dispose() {
    disconnect();
    isConnected.dispose();
    messages.dispose();
    onlineUsers.dispose();
    typingIndicator.dispose();
    lastReactionUpdate.dispose();
    friendRequests.dispose();
    friends.dispose();
    allUsers.dispose();
    channels.dispose();
    groups.dispose();
  }
}
