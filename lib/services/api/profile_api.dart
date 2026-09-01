import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../config/app_config.dart';

class ProfileApi {
  static const String baseUrl = AppConfig.baseUrl;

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

  Future<String?> getUserPublicKey(String token, String username) async {
    try {
      final profile = await getUserProfile(token, username);
      return profile?['public_key'] as String?;
    } catch (_) {
      return null;
    }
  }
}
