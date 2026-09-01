import '../config/app_config.dart';
import 'websocket_service.dart';
import 'api/auth_api.dart';
import 'api/profile_api.dart';
import 'api/channel_api.dart';
import 'api/group_api.dart';
import 'api/misc_api.dart';

/// Facade for REST API — delegates to focused sub-APIs.
///
/// This replaces the 906-line god-object. Public API is preserved for
/// backward compatibility: existing screens call `ApiService().getChannels(...)`
/// without changes. Internally each domain is handled by a dedicated class
/// under `lib/services/api/`.
class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  // Single source of truth — see [AppConfig.baseUrl]
  static const String baseUrl = AppConfig.baseUrl;

  // WebSocket service for real-time communication (owned here for convenience)
  final WebSocketService _websocketService = WebSocketService();
  WebSocketService get websocket => _websocketService;

  // Focused sub-APIs (composition over inheritance)
  final AuthApi _auth = AuthApi();
  final ProfileApi _profile = ProfileApi();
  final ChannelApi _channels = ChannelApi();
  final GroupApi _groups = GroupApi();
  final MiscApi _misc = MiscApi();

  // ── Auth ──────────────────────────────────────────────────────────
  Future<Map<String, dynamic>> register(String username, String password, String publicKeyPem) =>
      _auth.register(username, password, publicKeyPem);

  Future<Map<String, dynamic>> login(String username, String password) =>
      _auth.login(username, password);

  @deprecated
  Future<List<Map<String, dynamic>>> getUsers(String token) async {
    // ignore: avoid_print
    print('ApiService: getUsers is deprecated, use WebSocket instead');
    return [];
  }

  // ── Profile ───────────────────────────────────────────────────────
  Future<Map<String, dynamic>?> getProfile(String token) => _profile.getProfile(token);
  Future<bool> updateProfile(String token, {String? bio, Map<String, dynamic>? privacy}) =>
      _profile.updateProfile(token, bio: bio, privacy: privacy);
  Future<Map<String, dynamic>?> getUserProfile(String token, String username) =>
      _profile.getUserProfile(token, username);
  Future<String?> getUserPublicKey(String token, String username) =>
      _profile.getUserPublicKey(token, username);

  // ── Friends (legacy REST stubs, WS is preferred) ─────────────────
  @deprecated
  Future<List<String>> getFriends(String token) async {
    // ignore: avoid_print
    print('ApiService: getFriends is deprecated, use WebSocket instead');
    return [];
  }

  Future<bool> addFriend(String token, String username) => _misc.addFriend(token, username);
  Future<bool> removeFriend(String token, String username) => _misc.removeFriend(token, username);

  @deprecated
  Future<Map<String, dynamic>?> getFriendRequests(String token) async {
    // ignore: avoid_print
    print('ApiService: getFriendRequests is deprecated, use WebSocket instead');
    return null;
  }

  Future<bool> sendFriendRequest(String token, String username) async {
    _websocketService.sendFriendRequest(username);
    return true;
  }

  @deprecated
  Future<bool> respondFriendRequest(String token, int requestId, String action) async {
    // ignore: avoid_print
    print('ApiService: respondFriendRequest is deprecated, use WebSocket instead');
    return false;
  }

  // ── Channels ──────────────────────────────────────────────────────
  Future<List<Map<String, dynamic>>> getChannels(String token, {String? query}) =>
      _channels.getChannels(token, query: query);
  Future<bool> joinChannel(String token, int channelId) => _channels.joinChannel(token, channelId);
  Future<Map<String, dynamic>?> createChannelInvite(String token, int channelId, {int? expiresInHours, int? maxUses}) =>
      _channels.createChannelInvite(token, channelId, expiresInHours: expiresInHours, maxUses: maxUses);
  Future<Map<String, dynamic>?> joinChannelWithInvite(String token, String code) =>
      _channels.joinChannelWithInvite(token, code);
  Future<Map<String, dynamic>?> createChannel(String token, String name, {Map<String, dynamic>? settings, bool isPublic = true}) =>
      _channels.createChannel(token, name, settings: settings, isPublic: isPublic);
  Future<bool> updateChannelSettings(String token, int channelId, Map<String, dynamic> settings) =>
      _channels.updateChannelSettings(token, channelId, settings);
  Future<List<String>> getChannelMembers(String token, int channelId) =>
      _channels.getChannelMembers(token, channelId);
  Future<Map<String, dynamic>?> createChannelPost(String token, int channelId, {String? content, String? encryptedMessage, String? iv, Map<String, String>? encryptedAesKeys}) =>
      _channels.createChannelPost(token, channelId, content: content, encryptedMessage: encryptedMessage, iv: iv, encryptedAesKeys: encryptedAesKeys);
  Future<List<Map<String, dynamic>>> getChannelPosts(String token, int channelId) =>
      _channels.getChannelPosts(token, channelId);
  Future<Map<String, dynamic>?> addChannelComment(String token, int postId, {String? content, String? encryptedMessage, String? iv, Map<String, String>? encryptedAesKeys}) =>
      _channels.addChannelComment(token, postId, content: content, encryptedMessage: encryptedMessage, iv: iv, encryptedAesKeys: encryptedAesKeys);
  Future<bool> deleteChannelPost(String token, int postId) => _channels.deleteChannelPost(token, postId);
  Future<bool> editChannelPost(String token, int postId, {String? content}) =>
      _channels.editChannelPost(token, postId, content: content);
  Future<bool> kickChannelMember(String token, int channelId, String username) =>
      _channels.kickChannelMember(token, channelId, username);
  Future<bool> banChannelMember(String token, int channelId, String username) =>
      _channels.banChannelMember(token, channelId, username);
  Future<List<Map<String, dynamic>>> getChannelsSummary(String token, {String? query}) =>
      _channels.getChannelsSummary(token, query: query);
  Future<bool> setChannelLastRead(String token, int channelId) =>
      _channels.setChannelLastRead(token, channelId);

  // ── Groups ────────────────────────────────────────────────────────
  Future<List<Map<String, dynamic>>> getGroups(String token, {String? query}) =>
      _groups.getGroups(token, query: query);
  Future<Map<String, dynamic>?> createGroup(String token, String name, {bool isPublic = true, String encryptionMode = 'per_participant'}) =>
      _groups.createGroup(token, name, isPublic: isPublic, encryptionMode: encryptionMode);
  Future<bool> joinGroup(String token, int groupId) => _groups.joinGroup(token, groupId);
  Future<bool> leaveGroup(String token, int groupId) => _groups.leaveGroup(token, groupId);
  Future<List<String>> getGroupMembers(String token, int groupId) =>
      _groups.getGroupMembers(token, groupId);
  Future<Map<String, dynamic>?> createGroupMessage(String token, int groupId, String encryptedMessage, String iv, Map<String, String> encryptedAesKeys) =>
      _groups.createGroupMessage(token, groupId, encryptedMessage, iv, encryptedAesKeys);
  Future<List<Map<String, dynamic>>> getGroupMessages(String token, int groupId) =>
      _groups.getGroupMessages(token, groupId);
  Future<bool> deleteGroupMessage(String token, int messageId) => _groups.deleteGroupMessage(token, messageId);
  Future<bool> editGroupMessage(String token, int messageId, {String? content}) =>
      _groups.editGroupMessage(token, messageId, content: content);
  Future<bool> kickGroupMember(String token, int groupId, String username) =>
      _groups.kickGroupMember(token, groupId, username);
  Future<bool> banGroupMember(String token, int groupId, String username) =>
      _groups.banGroupMember(token, groupId, username);
  Future<List<Map<String, dynamic>>> getGroupsSummary(String token) => _groups.getGroupsSummary(token);
  Future<bool> setGroupLastRead(String token, int groupId) => _groups.setGroupLastRead(token, groupId);

  // ── Messages / Reactions / Misc ───────────────────────────────────
  Future<bool> sendMessage(String token, String recipient, String encryptedMessage, String encryptedAESKey, String iv, {DateTime? clientTimestamp, Map<String, String>? encryptedAESKeys}) =>
      _misc.sendMessage(token, recipient, encryptedMessage, encryptedAESKey, iv, clientTimestamp: clientTimestamp, encryptedAESKeys: encryptedAESKeys);

  @deprecated
  Future<List<Map<String, dynamic>>> getMessages(String token) async {
    // ignore: avoid_print
    print('ApiService: getMessages is deprecated, use WebSocket instead');
    return [];
  }

  Future<bool> toggleReaction(String token, {required String targetType, required int targetId, required String emoji}) async {
    _websocketService.toggleReaction(targetType: targetType, targetId: targetId, emoji: emoji);
    return true;
  }

  Future<Map<String, dynamic>?> getReactions(String token, {required String targetType, required int targetId}) =>
      _misc.getReactions(token, targetType: targetType, targetId: targetId);
  Future<Map<int, Map<String, dynamic>>> getBulkReactions(String token, {required String targetType, required List<int> targetIds}) =>
      _misc.getBulkReactions(token, targetType: targetType, targetIds: targetIds);
  Future<bool> updateStatus(String token, {bool? isTyping, String? typingTo}) =>
      _misc.updateStatus(token, isTyping: isTyping, typingTo: typingTo);
  Future<bool> updateMessageStatus(String token, int messageId, String status) =>
      _misc.updateMessageStatus(token, messageId, status);
  Future<bool> registerPushToken(String token, String fcmToken, {String? platform}) =>
      _misc.registerPushToken(token, fcmToken, platform: platform);
}
