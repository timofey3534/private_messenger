import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../config/app_config.dart';

class GroupApi {
  static const String baseUrl = AppConfig.baseUrl;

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
}
