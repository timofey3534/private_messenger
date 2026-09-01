import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../config/app_config.dart';

class ChannelApi {
  static const String baseUrl = AppConfig.baseUrl;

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
}
