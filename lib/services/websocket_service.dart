import 'dart:async';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:flutter/foundation.dart';
import '../config/app_config.dart';
import 'websocket/notifiers.dart';
import 'websocket/messaging_handler.dart';
import 'websocket/group_handler.dart';

/// Facade for WebSocket — delegates domain logic to focused handlers.
///
/// Original 1070-line god-object split into:
/// - `WsNotifiers` (`websocket/notifiers.dart`) — reactive state
/// - `MessagingHandler` (`websocket/messaging_handler.dart`) — DM
/// - `GroupHandler` (`websocket/group_handler.dart`) — groups/keys/roles
/// Remaining domains (presence, friends, reactions) stay here for now
/// and will be extracted similarly (presence_handler, friends_handler...).
/// Public API is preserved — screens continue to use `WebSocketService()`.
class WebSocketService {
  static final WebSocketService _instance = WebSocketService._internal();
  factory WebSocketService() => _instance;
  WebSocketService._internal() {
    // Wire handlers to shared state/socket
    _messaging = MessagingHandler(
      getSocket: () => _socket!,
      n: _notifiers,
      isConnectedCheck: () => _isConnected && _socket != null,
    );
    _groups = GroupHandler(
      getSocket: () => _socket!,
      n: _notifiers,
      isConnectedCheck: () => _isConnected && _socket != null,
    );
    // Forward handler callbacks to facade callbacks for backward compat
    _messaging.onNewMessage = (m) => onNewMessage?.call(m);
    _messaging.onMessageSent = (m) => onMessageSent?.call(m);
    _messaging.onMessageStatusUpdated = (m) => onMessageStatusUpdated?.call(m);
  }

  static const String baseUrl = AppConfig.baseUrl;

  IO.Socket? _socket;
  bool _isConnected = false;
  bool _isAuthenticated = false;
  String? _currentUsername;
  String? _currentToken;

  // ── Reactive state (delegated to WsNotifiers, getters preserve API) ──
  final WsNotifiers _notifiers = WsNotifiers();
  ValueNotifier<bool> get isConnected => _notifiers.isConnected;
  ValueNotifier<List<Map<String, dynamic>>> get messages => _notifiers.messages;
  ValueNotifier<List<Map<String, dynamic>>> get onlineUsers => _notifiers.onlineUsers;
  ValueNotifier<Map<String, dynamic>?> get typingIndicator => _notifiers.typingIndicator;
  ValueNotifier<Map<String, dynamic>?> get lastReactionUpdate => _notifiers.lastReactionUpdate;
  ValueNotifier<List<Map<String, dynamic>>> get friendRequests => _notifiers.friendRequests;
  ValueNotifier<List<Map<String, dynamic>>> get friends => _notifiers.friends;
  ValueNotifier<List<Map<String, dynamic>>> get allUsers => _notifiers.allUsers;
  ValueNotifier<List<Map<String, dynamic>>> get channels => _notifiers.channels;
  ValueNotifier<List<Map<String, dynamic>>> get groups => _notifiers.groups;
  ValueNotifier<Map<int, List<String>>> get groupMembers => _notifiers.groupMembers;
  ValueNotifier<Map<int, List<Map<String, dynamic>>>> get groupMessages => _notifiers.groupMessages;
  ValueNotifier<Map<int, Set<String>>> get groupTyping => _notifiers.groupTyping;

  // Domain handlers
  late final MessagingHandler _messaging;
  late final GroupHandler _groups;

  final Map<String, List<void Function(Map<String, dynamic>)>> _publicKeyCallbacks = {};

  // Callbacks (facade forwards to handlers where needed)
  void Function(Map<String, dynamic>)? onNewMessage;
  void Function(Map<String, dynamic>)? onMessageSent;
  void Function(Map<String, dynamic>)? onReactionUpdated;
  void Function(String, bool)? onUserOnlineStatusChanged;
  void Function(String, String?, bool)? onUserTyping;
  void Function(Map<String, dynamic>)? onFriendRequestReceived;
  void Function(Map<String, dynamic>)? onFriendRequestResponse;
  void Function(Map<String, dynamic>)? onMessageStatusUpdated;
  void Function(String)? onError;

  // Group callbacks — delegated to GroupHandler
  void Function(int groupId, List<Map<String, dynamic>> keys)? get onGroupKeysReceived => _groups.onGroupKeysReceived;
  set onGroupKeysReceived(void Function(int groupId, List<Map<String, dynamic>> keys)? v) => _groups.onGroupKeysReceived = v;
  void Function(int groupId, int keyVersion)? get onGroupKeysAvailable => _groups.onGroupKeysAvailable;
  set onGroupKeysAvailable(void Function(int groupId, int keyVersion)? v) => _groups.onGroupKeysAvailable = v;
  void Function(int groupId, String requester, String requesterPublicKey, int maxVersion)? get onGroupKeyRequested => _groups.onGroupKeyRequested;
  set onGroupKeyRequested(void Function(int groupId, String requester, String requesterPublicKey, int maxVersion)? v) => _groups.onGroupKeyRequested = v;
  void Function(int groupId, List<Map<String, dynamic>> roles)? get onGroupRolesData => _groups.onGroupRolesData;
  set onGroupRolesData(void Function(int groupId, List<Map<String, dynamic>> roles)? v) => _groups.onGroupRolesData = v;
  void Function(int groupId, List<Map<String, dynamic>> members, List<Map<String, dynamic>> bans)? get onGroupMembersWithRoles => _groups.onGroupMembersWithRoles;
  set onGroupMembersWithRoles(void Function(int groupId, List<Map<String, dynamic>> members, List<Map<String, dynamic>> bans)? v) => _groups.onGroupMembersWithRoles = v;
  void Function(int groupId)? get onGroupRolesChanged => _groups.onGroupRolesChanged;
  set onGroupRolesChanged(void Function(int groupId)? v) => _groups.onGroupRolesChanged = v;
  void Function(int groupId)? get onKickedFromGroup => _groups.onKickedFromGroup;
  set onKickedFromGroup(void Function(int groupId)? v) => _groups.onKickedFromGroup = v;
  void Function(int groupId, String reason)? get onBannedFromGroup => _groups.onBannedFromGroup;
  set onBannedFromGroup(void Function(int groupId, String reason)? v) => _groups.onBannedFromGroup = v;

  bool get isAuthenticatedNow => _isAuthenticated;
  bool get connected => _isConnected;
  String? get currentUsername => _currentUsername;

  Future<void> waitForAuthenticated({Duration timeout = const Duration(seconds: 8)}) async {
    if (_isAuthenticated) return;
    final completer = Completer<void>();
    late void Function(dynamic) handler;
    handler = (_) { if (!completer.isCompleted) completer.complete(); };
    _socket?.once('authenticated', handler);
    try { await completer.future.timeout(timeout, onTimeout: () {}); } finally { _socket?.off('authenticated', handler); }
  }

  Future<void> waitForConnection({Duration timeout = const Duration(seconds: 8)}) async {
    if (_isConnected) return;
    final completer = Completer<void>();
    late VoidCallback listener;
    listener = () { if (isConnected.value && !completer.isCompleted) completer.complete(); };
    isConnected.addListener(listener);
    try { await completer.future.timeout(timeout, onTimeout: () {}); } finally { isConnected.removeListener(listener); }
  }

  Future<void> connect() async {
    if (_socket != null && _socket!.connected) { _isConnected = true; isConnected.value = true; return; }
    if (_socket != null && _socket!.disconnected) { _socket!.connect(); await waitForConnection(); return; }
    if (_socket != null) { await waitForConnection(); return; }
    try {
      // ignore: avoid_print
      print('WebSocketService: Connecting to $baseUrl');
      _socket = IO.io(baseUrl, IO.OptionBuilder().setTransports(['websocket']).disableAutoConnect().build());

      _socket!.onConnect((_) {
        // ignore: avoid_print
        print('WebSocketService: Connected to server');
        _isConnected = true; isConnected.value = true;
        if (_currentToken != null && _currentUsername != null) {
          // ignore: avoid_print
          print('WebSocketService: Re-authenticating after (re)connect...');
          _socket!.emit('authenticate', {'token': _currentToken!});
        }
      });
      _socket!.onDisconnect((_) {
        // ignore: avoid_print
        print('WebSocketService: Disconnected from server');
        _isConnected = false; _isAuthenticated = false; isConnected.value = false;
      });
      _socket!.on('connection_established', (data) { // ignore: avoid_print
        print('WebSocketService: Connection established: $data'); });
      _socket!.on('authenticated', (data) {
        // ignore: avoid_print
        print('WebSocketService: Authenticated: $data');
        _currentUsername = data['username']; _isAuthenticated = true;
      });
      _socket!.on('auth_error', (data) {
        // ignore: avoid_print
        print('WebSocketService: Auth error: $data');
        if (onError != null) onError!(data['message'] ?? 'Authentication failed');
      });
      _socket!.on('error', (data) {
        // ignore: avoid_print
        print('WebSocketService: Error: $data');
        if (onError != null) onError!(data['message'] ?? 'Unknown error');
      });

      // Delegate domain handlers
      _messaging.register(_socket!);
      _groups.register(_socket!);

      // Reaction
      _socket!.on('reaction_updated', (data) { // ignore: avoid_print
        print('WebSocketService: Reaction updated: $data');
        _handleReactionUpdate(data); });
      // Presence
      _socket!.on('user_online', (data) { // ignore: avoid_print
        print('WebSocketService: User online: ${data['username']}');
        _handleUserOnline(data, true); });
      _socket!.on('user_offline', (data) { // ignore: avoid_print
        print('WebSocketService: User offline: ${data['username']}');
        _handleUserOnline(data, false); });
      _socket!.on('user_typing', (data) { // ignore: avoid_print
        print('WebSocketService: User typing: $data');
        _handleTypingIndicator(data); });
      _socket!.on('online_users', (data) {
        // ignore: avoid_print
        print('WebSocketService: Online users: ${data['users']?.length ?? 0} users');
        if (data['users'] != null) onlineUsers.value = List<Map<String, dynamic>>.from(data['users']);
      });
      // Friends
      _socket!.on('friend_request_received', (data) { // ignore: avoid_print
        print('WebSocketService: Friend request received: $data');
        _handleFriendRequestReceived(data); });
      _socket!.on('friend_request_sent', (data) { // ignore: avoid_print
        print('WebSocketService: Friend request sent: $data'); });
      _socket!.on('friend_request_response', (data) { // ignore: avoid_print
        print('WebSocketService: Friend request response: $data');
        if (onFriendRequestResponse != null) onFriendRequestResponse!(Map<String, dynamic>.from(data)); });
      _socket!.on('friend_request_responded', (data) { // ignore: avoid_print
        print('WebSocketService: Friend request responded: $data');
        _updateFriendRequestsList(); });
      _socket!.on('friend_requests_data', (data) { // ignore: avoid_print
        print('WebSocketService: Friend requests data: $data');
        _handleFriendRequestsData(data); });
      _socket!.on('friends_data', (data) { // ignore: avoid_print
        print('WebSocketService: Friends data: ${data['friends']?.length ?? 0} friends');
        if (data['friends'] != null) friends.value = List<Map<String, dynamic>>.from(data['friends']); });
      // User data
      _socket!.on('user_public_key', (data) {
        final map = Map<String, dynamic>.from(data as Map);
        final username = map['username'] as String?;
        if (username != null) {
          final cbs = _publicKeyCallbacks.remove(username);
          if (cbs != null) for (final cb in cbs) cb(map);
        }
      });
      _socket!.on('all_users_data', (data) { // ignore: avoid_print
        print('WebSocketService: All users data: ${data['users']?.length ?? 0} users');
        if (data['users'] != null) allUsers.value = List<Map<String, dynamic>>.from(data['users']); });
      _socket!.on('channels_data', (data) { // ignore: avoid_print
        print('WebSocketService: Channels data: ${data['channels']?.length ?? 0} channels');
        if (data['channels'] != null) channels.value = List<Map<String, dynamic>>.from(data['channels']); });
      _socket!.on('groups_data', (data) { // ignore: avoid_print
        print('WebSocketService: Groups data: ${data['groups']?.length ?? 0} groups');
        if (data['groups'] != null) groups.value = List<Map<String, dynamic>>.from(data['groups']); });

      if (_socket!.disconnected) _socket!.connect();
      await waitForConnection();
    } catch (e) {
      // ignore: avoid_print
      print('WebSocketService: Connection error: $e');
      if (onError != null) onError!('Connection failed: $e');
    }
  }

  // ── Auth ──────────────────────────────────────────────────────────
  Future<Map<String, dynamic>> login(String username, String password) async {
    if (!_isConnected || _socket == null) throw Exception('Not connected to server');
    final completer = Completer<Map<String, dynamic>>();
    _socket!.once('login_response', (data) => completer.complete(Map<String, dynamic>.from(data)));
    _socket!.emit('login', {'username': username, 'password': password});
    return completer.future;
  }

  Future<Map<String, dynamic>> register(String username, String password, String publicKey) async {
    if (!_isConnected || _socket == null) throw Exception('Not connected to server');
    final completer = Completer<Map<String, dynamic>>();
    _socket!.once('register_response', (data) => completer.complete(Map<String, dynamic>.from(data)));
    _socket!.emit('register', {'username': username, 'password': password, 'public_key': publicKey});
    return completer.future;
  }

  Future<Map<String, dynamic>> getUserProfile(String username) async {
    if (!_isConnected || _socket == null) throw Exception('Not connected to server');
    final completer = Completer<Map<String, dynamic>>();
    void handler(dynamic data) { if (!completer.isCompleted) completer.complete(Map<String, dynamic>.from(data as Map)); }
    _socket!.on('user_profile_data', handler);
    _socket!.emit('get_user_profile', {'username': username});
    return completer.future.timeout(const Duration(seconds: 8), onTimeout: () { _socket!.off('user_profile_data', handler); throw Exception('Profile request timed out'); }).whenComplete(() => _socket!.off('user_profile_data', handler));
  }

  Future<void> authenticate(String token, String username) async {
    if (!_isConnected || _socket == null) throw Exception('Not connected to server');
    if (_isAuthenticated && _currentUsername == username) return;
    _currentToken = token; _currentUsername = username;
    final completer = Completer<void>();
    void onAuth(dynamic _) { if (!completer.isCompleted) completer.complete(); }
    void onErr(dynamic _) { if (!completer.isCompleted) completer.complete(); }
    _socket!.once('authenticated', onAuth); _socket!.once('auth_error', onErr);
    // ignore: avoid_print
    print('WebSocketService: Sending authenticate event...');
    _socket!.emit('authenticate', {'token': token});
    await completer.future.timeout(const Duration(seconds: 5), onTimeout: () {});
  }

  // ── Delegated to handlers ─────────────────────────────────────────
  void sendMessage({required String recipient, required String encryptedMessage, required String encryptedAesKey, required String iv, Map<String, String>? encryptedAesKeys, int? replyToMessageId}) =>
      _messaging.sendMessage(recipient: recipient, encryptedMessage: encryptedMessage, encryptedAesKey: encryptedAesKey, iv: iv, encryptedAesKeys: encryptedAesKeys, replyToMessageId: replyToMessageId);
  void getMessages({String? otherUser}) => _messaging.getMessages(otherUser: otherUser);
  void deleteMessage(int messageId) => _messaging.deleteMessage(messageId);
  @Deprecated('Use MessagingHandler')
  void updateMessageStatus(int messageId, String status) => _messaging.updateMessageStatus(messageId, status);

  void getGroupMembers(int groupId) => _groups.getGroupMembers(groupId);
  void joinGroup(int groupId) => _groups.joinGroup(groupId);
  void getGroupMessages(int groupId) => _groups.getGroupMessages(groupId);
  void createGroupMessage({required int groupId, required String encryptedMessage, required String iv, required Map<String, String> encryptedAesKeys, int? replyToMessageId}) =>
      _groups.createGroupMessage(groupId: groupId, encryptedMessage: encryptedMessage, iv: iv, encryptedAesKeys: encryptedAesKeys, replyToMessageId: replyToMessageId);
  void createGroupMessageSharedKey({required int groupId, required String encryptedMessage, required String iv, required int keyVersion, int? replyToMessageId}) =>
      _groups.createGroupMessageSharedKey(groupId: groupId, encryptedMessage: encryptedMessage, iv: iv, keyVersion: keyVersion, replyToMessageId: replyToMessageId);
  void distributeGroupKeys({required int groupId, required int keyVersion, required List<Map<String, String>> keys}) =>
      _groups.distributeGroupKeys(groupId: groupId, keyVersion: keyVersion, keys: keys);
  void getGroupKeys(int groupId) => _groups.getGroupKeys(groupId);
  void requestGroupKeyForMember(int groupId, String myPublicKey) => _groups.requestGroupKeyForMember(groupId, myPublicKey);
  void deleteGroupMessage(int messageId) => _groups.deleteGroupMessage(messageId);
  void setGroupLastRead(int groupId) => _groups.setGroupLastRead(groupId);
  void startTypingInGroup(int groupId) => _groups.startTypingInGroup(groupId);
  void stopTypingInGroup(int groupId) => _groups.stopTypingInGroup(groupId);
  void getGroupRoles(int groupId) => _groups.getGroupRoles(groupId);
  void getGroupMembersWithRoles(int groupId) => _groups.getGroupMembersWithRoles(groupId);
  void createGroupRole({required int groupId, required String name, required String color, required Map<String, bool> permissions, int position = 1}) =>
      _groups.createGroupRole(groupId: groupId, name: name, color: color, permissions: permissions, position: position);
  void updateGroupRole({required int roleId, String? name, String? color, Map<String, bool>? permissions, int? position}) =>
      _groups.updateGroupRole(roleId: roleId, name: name, color: color, permissions: permissions, position: position);
  void deleteGroupRole(int roleId) => _groups.deleteGroupRole(roleId);
  void assignGroupRole({required int groupId, required String targetUsername, int? roleId}) =>
      _groups.assignGroupRole(groupId: groupId, targetUsername: targetUsername, roleId: roleId);
  void kickGroupMember(int groupId, String targetUsername) => _groups.kickGroupMember(groupId, targetUsername);
  void banGroupMember(int groupId, String targetUsername, {String reason = ''}) => _groups.banGroupMember(groupId, targetUsername, reason: reason);
  void unbanGroupMember(int groupId, String targetUsername) => _groups.unbanGroupMember(groupId, targetUsername);

  // ── Remaining inline (to be extracted next) ───────────────────────
  void toggleReaction({required String targetType, required int targetId, required String emoji}) {
    if (!_isConnected || _socket == null) throw Exception('Not connected to server');
    _socket!.emit('toggle_reaction', {'target_type': targetType, 'target_id': targetId, 'emoji': emoji});
  }

  void startTyping(String typingTo) { if (!_isConnected || _socket == null) return; _socket!.emit('typing_start', {'typing_to': typingTo}); }
  void stopTyping(String typingTo) { if (!_isConnected || _socket == null) return; _socket!.emit('typing_stop', {'typing_to': typingTo}); }
  void getOnlineUsers() { if (!_isConnected || _socket == null) return; _socket!.emit('get_online_users', {}); }
  void sendFriendRequest(String toUser) {
    if (!_isConnected || _socket == null) throw Exception('Not connected to server');
    if (_currentUsername == null || _currentToken == null) throw Exception('Not authenticated. Please authenticate first.');
    // ignore: avoid_print
    print('WebSocketService: Sending friend request to $toUser as $_currentUsername');
    _socket!.emit('send_friend_request', {'to_user': toUser});
  }
  void respondToFriendRequest(int requestId, String action) { if (!_isConnected || _socket == null) throw Exception('Not connected to server'); _socket!.emit('respond_friend_request', {'request_id': requestId, 'action': action}); }
  void getFriendRequests() { if (!_isConnected || _socket == null) return; _socket!.emit('get_friend_requests', {}); }
  void getFriends() { if (!_isConnected || _socket == null) return; _socket!.emit('get_friends', {}); }
  void getUserPublicKey(String username, {Function(Map<String, dynamic>)? onResponse}) {
    if (!_isConnected || _socket == null) throw Exception('Not connected to server');
    if (onResponse != null) _publicKeyCallbacks.putIfAbsent(username, () => []).add(onResponse);
    _socket!.emit('get_user_public_key', {'username': username});
  }
  void getAllUsers() { if (!_isConnected || _socket == null) return; _socket!.emit('get_all_users', {}); }
  void getChannels() { if (!_isConnected || _socket == null) return; _socket!.emit('get_channels', {}); }
  void getGroups() { if (!_isConnected || _socket == null) return; _socket!.emit('get_groups', {}); }

  // Helpers
  void _handleReactionUpdate(dynamic data) {
    final reactionData = Map<String, dynamic>.from(data);
    lastReactionUpdate.value = reactionData;
    final targetType = reactionData['target_type'] as String?;
    final targetId = reactionData['target_id'];
    final reactions = reactionData['reactions'];
    if (targetType == 'dm') {
      final updated = List<Map<String, dynamic>>.from(messages.value);
      for (int i = 0; i < updated.length; i++) if (updated[i]['id'] == targetId) { updated[i] = {...updated[i], 'reactions': reactions}; break; }
      messages.value = updated;
    } else if (targetType == 'group_message') {
      final allGroups = Map<int, List<Map<String, dynamic>>>.from(groupMessages.value);
      for (final groupId in allGroups.keys) {
        final list = allGroups[groupId]!; bool found = false;
        final updated = list.map((m) { if (m['id'] == targetId) { found = true; return {...m, 'reactions': reactions}; } return m; }).toList();
        if (found) { allGroups[groupId] = updated; break; }
      }
      groupMessages.value = allGroups;
    }
    if (onReactionUpdated != null) onReactionUpdated!(reactionData);
  }

  void _handleUserOnline(dynamic data, bool isOnline) {
    final username = data['username'] as String?;
    if (username == null) return;
    final updatedFriends = List<Map<String, dynamic>>.from(friends.value);
    for (var i = 0; i < updatedFriends.length; i++) if (updatedFriends[i]['username'] == username) updatedFriends[i] = {...updatedFriends[i], 'is_online': isOnline, 'last_seen': DateTime.now().toUtc().toIso8601String()};
    friends.value = updatedFriends;
    final updatedAll = List<Map<String, dynamic>>.from(allUsers.value);
    for (var i = 0; i < updatedAll.length; i++) if (updatedAll[i]['username'] == username) updatedAll[i] = {...updatedAll[i], 'is_online': isOnline, 'last_seen': DateTime.now().toUtc().toIso8601String()};
    allUsers.value = updatedAll;
    if (onUserOnlineStatusChanged != null) onUserOnlineStatusChanged!(username, isOnline);
  }

  void _handleTypingIndicator(dynamic data) {
    final typingData = Map<String, dynamic>.from(data);
    if (typingData['is_typing'] == true) typingIndicator.value = typingData;
    else if (typingIndicator.value?['username'] == typingData['username']) typingIndicator.value = null;
    if (onUserTyping != null) onUserTyping!(typingData['username'], typingData['typing_to'], typingData['is_typing'] ?? false);
  }

  void _handleFriendRequestReceived(dynamic data) {
    final requestData = Map<String, dynamic>.from(data);
    final currentRequests = List<Map<String, dynamic>>.from(friendRequests.value);
    currentRequests.add(requestData); friendRequests.value = currentRequests;
    if (onFriendRequestReceived != null) onFriendRequestReceived!(requestData);
  }
  void _handleFriendRequestsData(dynamic data) {
    final incoming = data['incoming'] as List<dynamic>? ?? [];
    final outgoing = data['outgoing'] as List<dynamic>? ?? [];
    final allRequests = <Map<String, dynamic>>[]; allRequests.addAll(incoming.cast<Map<String, dynamic>>()); allRequests.addAll(outgoing.cast<Map<String, dynamic>>());
    friendRequests.value = allRequests;
  }
  void _updateFriendRequestsList() => getFriendRequests();

  void disconnect() {
    if (_socket != null) { _socket!.disconnect(); _socket = null; }
    _isConnected = false; _currentUsername = null; _currentToken = null; isConnected.value = false;
  }

  void dispose() {
    disconnect(); _notifiers.disposeAll();
  }
}
