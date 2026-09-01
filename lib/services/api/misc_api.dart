import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../config/app_config.dart';

class MiscApi {
  static const String baseUrl = AppConfig.baseUrl;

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
      return null;
    }
  }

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
      return {};
    }
  }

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
      return false;
    }
  }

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
}
