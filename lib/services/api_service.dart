import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import 'websocket_service.dart';

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  // HTTP API для аутентификации и статических данных
  // Single source of truth — see [AppConfig.baseUrl]
  static const String baseUrl = AppConfig.baseUrl;
  
  // WebSocket сервис для real-time коммуникации
  final WebSocketService _websocketService = WebSocketService();
  
  // Геттер для доступа к WebSocket сервису
  WebSocketService get websocket => _websocketService;

  // Register user with public key
  Future<Map<String, dynamic>> register(String username, String password, String publicKeyPem) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/register'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'username': username,
          'password': password,
          'public_key': publicKeyPem,
        }),
      );

      if (response.statusCode == 201) {
        return {'success': true, 'message': 'Registration successful'};
      } else {
        final errorData = json.decode(response.body);
        return {'success': false, 'message': errorData['message'] ?? 'Registration failed'};
      }
    } catch (e) {
      return {'success': false, 'message': 'Network error: $e'};
    }
  }

  // Login user
  Future<Map<String, dynamic>> login(String username, String password) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/login'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'username': username,
          'password': password,
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return {
          'success': true,
          'token': data['access_token'],
          'message': 'Login successful'
        };
      } else {
        final errorData = json.decode(response.body);
        return {'success': false, 'message': errorData['message'] ?? 'Login failed'};
      }
    } catch (e) {
      return {'success': false, 'message': 'Network error: $e'};
    }
  }

  // Deprecated: Use WebSocket getFriends or getAllUsers instead
  @deprecated
  Future<List<Map<String, dynamic>>> getUsers(String token) async {
    print('ApiService: getUsers is deprecated, use WebSocket instead');
    return [];
  }

  // Profile
  Future<Map<String, dynamic>?> getProfile(String token) async {
    try {
      final r = await http.get(Uri.parse('$baseUrl/profile'), headers: {'Authorization': 'Bearer $token'});
      if (r.statusCode == 200) return json.decode(r.body) as Map<String, dynamic>;
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> updateProfile(String token, {String? bio, Map<String, dynamic>? privacy}) async {
    try {
      final r = await http.patch(
        Uri.parse('$baseUrl/profile'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
        body: json.encode({
          if (bio != null) 'bio': bio,
          if (privacy != null) 'privacy': privacy,
        }),
      );
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // Deprecated: Use WebSocket getFriends instead
  @deprecated
  Future<List<String>> getFriends(String token) async {
    print('ApiService: getFriends is deprecated, use WebSocket instead');
    return [];
  }

  Future<bool> addFriend(String token, String username) async {
    try {
      final r = await http.post(
        Uri.parse('$baseUrl/friends/add'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
        body: json.encode({'username': username}),
      );
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> removeFriend(String token, String username) async {
    try {
      final r = await http.post(
        Uri.parse('$baseUrl/friends/remove'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
        body: json.encode({'username': username}),
      );
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // Deprecated: Use WebSocket getFriendRequests instead
  @deprecated
  Future<Map<String, dynamic>?> getFriendRequests(String token) async {
    print('ApiService: getFriendRequests is deprecated, use WebSocket instead');
    return null;
  }

  Future<bool> sendFriendRequest(String token, String username) async {
    _websocketService.sendFriendRequest(username);
    return true;
  }

  // Deprecated: Use WebSocket respondToFriendRequest instead
  @deprecated
  Future<bool> respondFriendRequest(String token, int requestId, String action) async {
    print('ApiService: respondFriendRequest is deprecated, use WebSocket instead');
    return false;
  }

  // Channels
  Future<List<Map<String, dynamic>>> getChannels(String token, {String? query}) async {
    try {
      final uri = Uri.parse('$baseUrl/channels').replace(queryParameters: {
        if (query != null && query.isNotEmpty) 'q': query,
      });
      final response = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        final List<dynamic> data = decoded is Map ? (decoded['channels'] as List? ?? []) : decoded as List;
        // Normalize settings to a Map for consistent downstream usage
        final List<Map<String, dynamic>> normalized = data.map<Map<String, dynamic>>((item) {
          final map = Map<String, dynamic>.from(item as Map);
          final settings = map['settings'];
          if (settings is String) {
            try {
              final decoded = json.decode(settings);
              if (decoded is Map) {
                map['settings'] = Map<String, dynamic>.from(decoded);
              } else {
                map['settings'] = <String, dynamic>{};
              }
            } catch (_) {
              map['settings'] = <String, dynamic>{};
            }
          } else if (settings is Map) {
            map['settings'] = Map<String, dynamic>.from(settings);
          }
          return map;
        }).toList();
        return normalized;
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<bool> joinChannel(String token, int channelId) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/channels/join'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({'channel_id': channelId}),
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // Channel invites
  Future<Map<String, dynamic>?> createChannelInvite(
    String token,
    int channelId, {
    int? expiresInHours,
    int? maxUses,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/channels/invite/create'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'channel_id': channelId,
          if (expiresInHours != null) 'expires_in_hours': expiresInHours,
          if (maxUses != null) 'max_uses': maxUses,
        }),
      );
      if (response.statusCode == 200) {
        return json.decode(response.body);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> joinChannelWithInvite(String token, String code) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/channels/invite/join'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({'code': code}),
      );
      if (response.statusCode == 200) {
        return json.decode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> createChannel(String token, String name, {Map<String, dynamic>? settings, bool isPublic = true}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/channels/create'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({'name': name, 'settings': settings ?? {}, 'is_public': isPublic}),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return json.decode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> updateChannelSettings(String token, int channelId, Map<String, dynamic> settings) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/channels/settings'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({'channel_id': channelId, 'settings': settings}),
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<List<String>> getChannelMembers(String token, int channelId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/channels/members/$channelId'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final List<dynamic> members = data['members'] ?? [];
        return members.cast<String>();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, dynamic>?> createChannelPost(
    String token,
    int channelId, {
    String? content,
    String? encryptedMessage,
    String? iv,
    Map<String, String>? encryptedAesKeys,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/channels/post'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'channel_id': channelId,
          if (content != null) 'content': content,
          if (encryptedMessage != null) 'encrypted_message': encryptedMessage,
          if (iv != null) 'iv': iv,
          if (encryptedAesKeys != null) 'encrypted_aes_keys': encryptedAesKeys,
        }),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return json.decode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> getChannelPosts(String token, int channelId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/channels/posts?channel_id=$channelId'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data.cast<Map<String, dynamic>>();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, dynamic>?> addChannelComment(
    String token,
    int postId, {
    String? content,
    String? encryptedMessage,
    String? iv,
    Map<String, String>? encryptedAesKeys,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/channels/comments'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'post_id': postId,
          if (content != null) 'content': content,
          if (encryptedMessage != null) 'encrypted_message': encryptedMessage,
          if (iv != null) 'iv': iv,
          if (encryptedAesKeys != null) 'encrypted_aes_keys': encryptedAesKeys,
        }),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return json.decode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> deleteChannelPost(String token, int postId) async {
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/channels/post/$postId'),
        headers: {
          'Authorization': 'Bearer $token',
        },
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> editChannelPost(String token, int postId, {String? content}) async {
    try {
      final response = await http.patch(
        Uri.parse('$baseUrl/channels/post/$postId'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({if (content != null) 'content': content}),
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> deleteGroupMessage(String token, int messageId) async {
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/groups/message/$messageId'),
        headers: {'Authorization': 'Bearer $token'},
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> editGroupMessage(String token, int messageId, {String? content}) async {
    try {
      final response = await http.patch(
        Uri.parse('$baseUrl/groups/message/$messageId'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({if (content != null) 'content': content}),
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // Moderation - Channels
  Future<bool> kickChannelMember(String token, int channelId, String username) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/channels/kick'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({'channel_id': channelId, 'username': username}),
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> banChannelMember(String token, int channelId, String username) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/channels/ban'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({'channel_id': channelId, 'username': username}),
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // Moderation - Groups
  Future<bool> kickGroupMember(String token, int groupId, String username) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/groups/kick'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({'group_id': groupId, 'username': username}),
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> banGroupMember(String token, int groupId, String username) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/groups/ban'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({'group_id': groupId, 'username': username}),
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // Groups
  Future<List<Map<String, dynamic>>> getGroups(String token, {String? query}) async {
    try {
      final uri = Uri.parse('$baseUrl/groups').replace(queryParameters: {
        if (query != null && query.isNotEmpty) 'q': query,
      });
      final response = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        final List<dynamic> data = body is Map ? (body['groups'] ?? []) : body;
        return data.cast<Map<String, dynamic>>();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, dynamic>?> createGroup(
    String token,
    String name, {
    bool isPublic = true,
    String encryptionMode = 'per_participant',
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/groups'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'name': name,
          'is_public': isPublic,
          'encryption_mode': encryptionMode,
        }),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return json.decode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> joinGroup(String token, int groupId) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/groups/join'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({'group_id': groupId}),
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> leaveGroup(String token, int groupId) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/groups/leave'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({'group_id': groupId}),
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<List<String>> getGroupMembers(String token, int groupId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/groups/members/$groupId'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final List<dynamic> members = data['members'] ?? [];
        return members.cast<String>();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, dynamic>?> createGroupMessage(String token, int groupId, String encryptedMessage, String iv, Map<String, String> encryptedAesKeys) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/groups/message'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'group_id': groupId,
          'encrypted_message': encryptedMessage,
          'iv': iv,
          'encrypted_aes_keys': encryptedAesKeys,
        }),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return json.decode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> getGroupMessages(String token, int groupId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/groups/messages?group_id=$groupId'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data.cast<Map<String, dynamic>>();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  // Unread summaries and last-read updates
  Future<List<Map<String, dynamic>>> getChannelsSummary(String token, {String? query}) async {
    try {
      final uri = Uri.parse('$baseUrl/channels/summary').replace(queryParameters: {
        if (query != null && query.isNotEmpty) 'q': query,
      });
      final r = await http.get(uri, headers: {'Authorization': 'Bearer $token'});
      if (r.statusCode == 200) {
        final List<dynamic> data = json.decode(r.body);
        return data.cast<Map<String, dynamic>>();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<bool> setChannelLastRead(String token, int channelId) async {
    try {
      final r = await http.post(
        Uri.parse('$baseUrl/channels/last_read'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
        body: json.encode({'channel_id': channelId}),
      );
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> getGroupsSummary(String token) async {
    try {
      final r = await http.get(Uri.parse('$baseUrl/groups/summary'), headers: {'Authorization': 'Bearer $token'});
      if (r.statusCode == 200) {
        final List<dynamic> data = json.decode(r.body);
        return data.cast<Map<String, dynamic>>();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<bool> setGroupLastRead(String token, int groupId) async {
    try {
      final r = await http.post(
        Uri.parse('$baseUrl/groups/last_read'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
        body: json.encode({'group_id': groupId}),
      );
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<String?> getUserPublicKey(String token, String username) async {
    try {
      final profile = await getUserProfile(token, username);
      return profile?['public_key'] as String?;
    } catch (_) {
      return null;
    }
  }

  // Get full user profile (respects privacy). Returns map with keys like
  // username, public_key, created_at?, last_seen?, bio?
  Future<Map<String, dynamic>?> getUserProfile(String token, String username) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/user/$username'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode == 200) {
        return json.decode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  // Send encrypted message (supports optional multi-recipient AES key map)
  Future<bool> sendMessage(
    String token,
    String recipient,
    String encryptedMessage,
    String encryptedAESKey,
    String iv, {
    DateTime? clientTimestamp,
    Map<String, String>? encryptedAESKeys,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/send'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'recipient': recipient,
          'encrypted_message': encryptedMessage,
          'encrypted_aes_key': encryptedAESKey,
          'iv': iv,
          if (clientTimestamp != null) 'timestamp': clientTimestamp.toUtc().toIso8601String(),
          if (encryptedAESKeys != null && encryptedAESKeys.isNotEmpty) 'encrypted_aes_keys': encryptedAESKeys,
        }),
      );

      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  // Deprecated: Use WebSocket messages instead
  @deprecated
  Future<List<Map<String, dynamic>>> getMessages(String token) async {
    print('ApiService: getMessages is deprecated, use WebSocket instead');
    return [];
  }

  // Reactions — delegate to WebSocket (server handles via toggle_reaction event)
  Future<bool> toggleReaction(String token, {
    required String targetType,
    required int targetId,
    required String emoji,
  }) async {
    _websocketService.toggleReaction(
      targetType: targetType,
      targetId: targetId,
      emoji: emoji,
    );
    return true; // reaction_updated WS event will update the UI
  }

  // Get reactions for a specific message
  Future<Map<String, dynamic>?> getReactions(String token, {
    required String targetType,
    required int targetId,
  }) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/reactions?target_type=$targetType&target_id=$targetId'),
        headers: {'Authorization': 'Bearer $token'},
      );

      if (response.statusCode == 200) {
        return json.decode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      print('Error getting reactions: $e');
      return null;
    }
  }

  // Get reactions for multiple messages
  Future<Map<int, Map<String, dynamic>>> getBulkReactions(String token, {
    required String targetType,
    required List<int> targetIds,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/reactions/bulk'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
        body: json.encode({
          'target_type': targetType,
          'target_ids': targetIds,
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final result = <int, Map<String, dynamic>>{};
        
        data.forEach((key, value) {
          final id = int.tryParse(key);
          if (id != null) {
            result[id] = value as Map<String, dynamic>;
          }
        });
        
        return result;
      }
      return {};
    } catch (e) {
      print('Error getting bulk reactions: $e');
      return {};
    }
  }

  // Update user status (online/offline, typing)
  Future<bool> updateStatus(String token, {bool? isTyping, String? typingTo}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/status'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          if (isTyping != null) 'is_typing': isTyping,
          if (typingTo != null) 'typing_to': typingTo,
        }),
      );

      return response.statusCode == 200;
    } catch (e) {
      print('Error updating status: $e');
      return false;
    }
  }

  // Update message status: sending|sent|received|readen
  Future<bool> updateMessageStatus(String token, int messageId, String status) async {
    try {
      final response = await http.patch(
        Uri.parse('$baseUrl/messages/status/$messageId'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({'status': status}),
      );
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  // Register FCM token for push notifications
  Future<bool> registerPushToken(String token, String fcmToken, {String? platform}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/push/register'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'fcm_token': fcmToken,
          if (platform != null) 'platform': platform,
        }),
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}
