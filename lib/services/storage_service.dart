import 'dart:convert';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class StorageService {
  static final StorageService _instance = StorageService._internal();
  factory StorageService() => _instance;
  StorageService._internal();

  static const _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  static const String _privateKeyKey = 'rsa_private_key';
  static const String _usernameKey = 'username';
  static const String _tokenKey = 'auth_token';
  static const String _savedAccountsKey = 'saved_accounts';
  static const String _localMessagesKey = 'local_messages';
  static const String _lastSeenKey = 'last_seen';
  static const String _currentAccountKey = 'current_account';
  static const String _accountPrefix = 'account_';
  static const String _unreadCountsKey = 'unread_counts'; // Map<String, int> per peer/channel/group
  static const String _mutedGroupsKey = 'muted_groups'; // List<int> group IDs
  static const String _mutedChannelsKey = 'muted_channels'; // List<int> channel IDs
  static const String _pinnedGroupKeyPrefix = 'pinned_group_'; // + groupId => {id:int, text:String}
  static const String _pinnedChannelKeyPrefix = 'pinned_channel_'; // + channelId => {id:int, text:String}
  static const String _lastReadGroupPrefix = 'last_read_group_'; // + groupId => ISO8601 String
  static const String _lastReadChannelPrefix = 'last_read_channel_'; // + channelId => ISO8601 String
  static const String _recentEmojisPrefix = 'recent_emojis_'; // + username => JSON List<String>

  // Initialize SharedPreferences instance
  Future<SharedPreferences> _getPrefs() async {
    return await SharedPreferences.getInstance();
  }

  // Store RSA private key in hardware-backed secure storage (Keystore/Keychain)
  // Now per-account: also stores under rsa_private_key_<username> to support multi-account on one device
  Future<void> storePrivateKey(String privateKeyPem) async {
    try {
      print('StorageService: Storing private key in secure storage (length: ${privateKeyPem.length})');
      await _secureStorage.write(key: _privateKeyKey, value: privateKeyPem);
      // Also store per-current-account for multi-account isolation
      try {
        final current = await getCurrentAccount() ?? await getUsername();
        if (current != null && current.isNotEmpty) {
          await _secureStorage.write(key: '${_privateKeyKey}_$current', value: privateKeyPem);
        }
      } catch (_) {}
      print('StorageService: Private key stored successfully in secure storage');
    } catch (e) {
      print('StorageService: Exception storing private key: $e');
      throw Exception('Failed to store private key: $e');
    }
  }

  // Store private key for explicit username (used by saveAccount)
  Future<void> storePrivateKeyForUser(String username, String privateKeyPem) async {
    await _secureStorage.write(key: '${_privateKeyKey}_$username', value: privateKeyPem);
    // Keep global for backward compat
    await _secureStorage.write(key: _privateKeyKey, value: privateKeyPem);
  }

  Future<String?> getPrivateKeyForUser(String username) async {
    return await _secureStorage.read(key: '${_privateKeyKey}_$username');
  }

  // Retrieve RSA private key — tries per-current-account first, fallback to global (migration)
  Future<String?> getPrivateKey() async {
    try {
      // Try per-account first
      try {
        final current = await getCurrentAccount() ?? await getUsername();
        if (current != null && current.isNotEmpty) {
          final perUser = await _secureStorage.read(key: '${_privateKeyKey}_$current');
          if (perUser != null && perUser.isNotEmpty) {
            print('StorageService: Private key retrieved per-user $current (length: ${perUser.length})');
            return perUser;
          }
        }
      } catch (_) {}
      final privateKey = await _secureStorage.read(key: _privateKeyKey);
      if (privateKey != null) {
        print('StorageService: Private key retrieved from secure storage (length: ${privateKey.length})');
      } else {
        print('StorageService: No private key found in secure storage');
      }
      return privateKey;
    } catch (e) {
      print('StorageService: Exception retrieving private key: $e');
      return null;
    }
  }

  // Store username
  Future<void> storeUsername(String username) async {
    try {
      print('StorageService: Storing username: $username');
      final prefs = await _getPrefs();
      await prefs.setString(_usernameKey, username);
      print('StorageService: Username stored successfully');
    } catch (e) {
      print('StorageService: Exception storing username: $e');
      throw Exception('Failed to store username: $e');
    }
  }

  // Retrieve username
  Future<String?> getUsername() async {
    try {
      final prefs = await _getPrefs();
      final username = prefs.getString(_usernameKey);
      print('StorageService: Retrieved username: $username');
      return username;
    } catch (e) {
      print('StorageService: Exception retrieving username: $e');
      return null;
    }
  }

  // Store authentication token — per-account in SharedPreferences
  Future<void> storeToken(String token) async {
    try {
      final prefs = await _getPrefs();
      await prefs.setString(_tokenKey, token);
      await _secureStorage.delete(key: _tokenKey);
      // Also per-user
      try {
        final current = await getCurrentAccount() ?? await getUsername();
        if (current != null && current.isNotEmpty) {
          await prefs.setString('${_tokenKey}_$current', token);
        }
      } catch (_) {}
    } catch (e) {
      throw Exception('Failed to store token: $e');
    }
  }

  Future<void> storeTokenForUser(String username, String token) async {
    final prefs = await _getPrefs();
    await prefs.setString('${_tokenKey}_$username', token);
    // Keep global for current
    await prefs.setString(_tokenKey, token);
  }

  Future<String?> getTokenForUser(String username) async {
    final prefs = await _getPrefs();
    return prefs.getString('${_tokenKey}_$username');
  }

  // Retrieve authentication token — tries per-current-account first, fallback to global
  Future<String?> getToken() async {
    try {
      final prefs = await _getPrefs();
      try {
        final current = await getCurrentAccount() ?? await getUsername();
        if (current != null && current.isNotEmpty) {
          final perUser = prefs.getString('${_tokenKey}_$current');
          if (perUser != null && perUser.isNotEmpty) return perUser;
        }
      } catch (_) {}
      final token = prefs.getString(_tokenKey);
      if (token != null && token.isNotEmpty) return token;
      final secureToken = await _secureStorage.read(key: _tokenKey);
      if (secureToken != null) {
        await prefs.setString(_tokenKey, secureToken);
        await _secureStorage.delete(key: _tokenKey);
        return secureToken;
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  // Clear all stored data for the current user
  Future<void> clearAll() async {
    try {
      final prefs = await _getPrefs();
      await prefs.remove(_usernameKey);
      await prefs.remove(_tokenKey);
      await prefs.remove(_currentAccountKey);
      await prefs.remove(_unreadCountsKey);
      await prefs.remove(_mutedGroupsKey);
      await prefs.remove(_mutedChannelsKey);
      await _secureStorage.delete(key: _privateKeyKey);
      await _secureStorage.delete(key: _tokenKey); // clean up legacy location
    } catch (e) {
      // ignore
    }
  }

  // Unread counters
  Future<Map<String, int>> getUnreadCounts() async {
    final prefs = await _getPrefs();
    final raw = prefs.getString(_unreadCountsKey);
    if (raw == null) return {};
    try {
      final map = json.decode(raw) as Map<String, dynamic>;
      return map.map((k, v) => MapEntry(k, (v as num).toInt()));
    } catch (_) {
      return {};
    }
  }

  Future<void> incrementUnread(String key) async {
    final prefs = await _getPrefs();
    final counts = await getUnreadCounts();
    counts[key] = (counts[key] ?? 0) + 1;
    await prefs.setString(_unreadCountsKey, json.encode(counts));
  }

  Future<void> clearUnread(String key) async {
    final prefs = await _getPrefs();
    final counts = await getUnreadCounts();
    if (counts.containsKey(key)) {
      counts.remove(key);
      await prefs.setString(_unreadCountsKey, json.encode(counts));
    }
  }

  // Store account data for a specific username
  Future<void> storeAccountData(String username, Map<String, dynamic> accountData) async {
    try {
      print('StorageService: Storing account data for $username');
      final prefs = await _getPrefs();
      final accountKey = '$_accountPrefix$username';
      
      // Store account data
      await prefs.setString(accountKey, json.encode(accountData));
      
      // Add to saved accounts list
      List<String> savedAccounts = prefs.getStringList(_savedAccountsKey) ?? [];
      if (!savedAccounts.contains(username)) {
        savedAccounts.add(username);
        await prefs.setStringList(_savedAccountsKey, savedAccounts);
      }
      
      print('StorageService: Account data stored successfully for $username');
    } catch (e) {
      print('StorageService: Exception storing account data: $e');
      throw Exception('Failed to store account data: $e');
    }
  }

  // Get account data for a specific username
  Future<Map<String, dynamic>?> getAccountData(String username) async {
    try {
      print('StorageService: Retrieving account data for $username');
      final prefs = await _getPrefs();
      final accountKey = '$_accountPrefix$username';
      
      final accountDataJson = prefs.getString(accountKey);
      if (accountDataJson != null) {
        final accountData = json.decode(accountDataJson) as Map<String, dynamic>;
        print('StorageService: Account data retrieved successfully for $username');
        return accountData;
      }
      
      print('StorageService: No account data found for $username');
      return null;
    } catch (e) {
      print('StorageService: Exception retrieving account data: $e');
      return null;
    }
  }

  // Get all saved accounts
  Future<List<String>> getSavedAccounts() async {
    try {
      print('StorageService: Retrieving saved accounts');
      final prefs = await _getPrefs();
      final savedAccounts = prefs.getStringList(_savedAccountsKey) ?? [];
      print('StorageService: Retrieved ${savedAccounts.length} saved accounts');
      return savedAccounts;
    } catch (e) {
      print('StorageService: Exception retrieving saved accounts: $e');
      return [];
    }
  }

  // Recent emojis per account
  Future<List<String>> getRecentEmojis(String username) async {
    try {
      final prefs = await _getPrefs();
      final key = '$_recentEmojisPrefix$username';
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return [];
      final list = (json.decode(raw) as List).cast<String>();
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<void> setRecentEmojis(String username, List<String> emojis) async {
    try {
      final prefs = await _getPrefs();
      final key = '$_recentEmojisPrefix$username';
      // Keep max 24 as in UI logic
      final limited = emojis.take(24).toList();
      await prefs.setString(key, json.encode(limited));
    } catch (_) {}
  }

  // Set current active account
  Future<void> setCurrentAccount(String username) async {
    try {
      print('StorageService: Setting current account to $username');
      final prefs = await _getPrefs();
      await prefs.setString(_currentAccountKey, username);
      print('StorageService: Current account set successfully');
    } catch (e) {
      print('StorageService: Exception setting current account: $e');
      throw Exception('Failed to set current account: $e');
    }
  }

  // Get current active account
  Future<String?> getCurrentAccount() async {
    try {
      print('StorageService: Retrieving current account');
      final prefs = await _getPrefs();
      final currentAccount = prefs.getString(_currentAccountKey);
      print('StorageService: Current account: $currentAccount');
      return currentAccount;
    } catch (e) {
      print('StorageService: Exception retrieving current account: $e');
      return null;
    }
  }

  Future<void> clearCurrentAccount() async {
    try {
      print('StorageService: Clearing current account');
      final prefs = await _getPrefs();
      await prefs.remove(_currentAccountKey);
    } catch (e) {
      print('StorageService: Exception clearing current account: $e');
    }
  }

  // Remove an account and all its data
  Future<void> removeAccount(String username) async {
    try {
      print('StorageService: Removing account: $username');
      final prefs = await _getPrefs();
      
      // Remove from saved accounts list
      List<String> savedAccounts = prefs.getStringList(_savedAccountsKey) ?? [];
      savedAccounts.remove(username);
      await prefs.setStringList(_savedAccountsKey, savedAccounts);
      
      // Remove account data
      final accountKey = '$_accountPrefix$username';
      await prefs.remove(accountKey);
      
      // If this was the current account, clear current account
      final currentAccount = await getCurrentAccount();
      if (currentAccount == username) {
        await prefs.remove(_currentAccountKey);
      }
      
      print('StorageService: Account removed successfully. Remaining accounts: ${savedAccounts.length}');
    } catch (e) {
      print('StorageService: Exception removing account: $e');
      throw Exception('Failed to remove account: $e');
    }
  }

  // Store account data with all components — per-user isolated
  Future<void> saveAccount(String username, String token, String privateKey, {String? password}) async {
    try {
      print('StorageService: Saving complete account data for $username');
      // Per-user isolated storage
      await storePrivateKeyForUser(username, privateKey);
      await storeTokenForUser(username, token);
      // Also keep global for current (backward compat)
      await _secureStorage.write(key: _privateKeyKey, value: privateKey);
      final prefs = await _getPrefs();
      await prefs.setString(_tokenKey, token);

      final accountData = {
        'username': username,
        'timestamp': DateTime.now().toIso8601String(),
      };

      await storeAccountData(username, accountData);
      await setCurrentAccount(username);
      await storeUsername(username);

      print('StorageService: Complete account data saved successfully');
    } catch (e) {
      print('StorageService: Exception saving complete account data: $e');
      throw Exception('Failed to save complete account data: $e');
    }
  }

  // Load account data for current account — restores private key/token for that account
  Future<Map<String, dynamic>?> loadCurrentAccount() async {
    try {
      print('StorageService: Loading current account data');
      final currentAccount = await getCurrentAccount();

      if (currentAccount != null) {
        final accountData = await getAccountData(currentAccount);
        if (accountData != null) {
          await storeUsername(accountData['username']);
          // Restore per-user token/privateKey into global keys so getToken/getPrivateKey work
          try {
            final perUserToken = await getTokenForUser(currentAccount);
            if (perUserToken != null) {
              final prefs = await _getPrefs();
              await prefs.setString(_tokenKey, perUserToken);
            }
            final perUserKey = await getPrivateKeyForUser(currentAccount);
            if (perUserKey != null) {
              await _secureStorage.write(key: _privateKeyKey, value: perUserKey);
            }
          } catch (_) {}
          print('StorageService: Current account data loaded successfully for $currentAccount');
          return accountData;
        }
      }

      print('StorageService: No current account data found');
      return null;
    } catch (e) {
      print('StorageService: Exception loading current account data: $e');
      return null;
    }
  }

  // Store local message (for sent messages)
  Future<void> storeLocalMessage(String sender, String recipient, Map<String, dynamic> message) async {
    try {
      print('StorageService: Storing local message from $sender to $recipient');
      final prefs = await _getPrefs();
      final messagesJson = prefs.getStringList(_localMessagesKey) ?? [];
      
      final messageEntry = {
        'sender': sender,
        'recipient': recipient,
        'message': message,
        'timestamp': DateTime.now().toIso8601String(),
        'local_id': DateTime.now().millisecondsSinceEpoch.toString(),
      };
      
      messagesJson.add(json.encode(messageEntry));
      await prefs.setStringList(_localMessagesKey, messagesJson);
      print('StorageService: Local message stored successfully');
    } catch (e) {
      print('StorageService: Exception storing local message: $e');
      throw Exception('Failed to store local message: $e');
    }
  }

  // Store sent message with original text (for display purposes)
  Future<void> storeSentMessage(String sender, String recipient, String originalText, Map<String, dynamic> encryptedMessage) async {
    try {
      print('StorageService: Storing sent message from $sender to $recipient');
      final prefs = await _getPrefs();
      final messagesJson = prefs.getStringList(_localMessagesKey) ?? [];
      
      final messageEntry = {
        'sender': sender,
        'recipient': recipient,
        'original_text': originalText, // Store the original message text
        'encrypted_message': encryptedMessage,
        'timestamp': DateTime.now().toIso8601String(),
        'local_id': DateTime.now().millisecondsSinceEpoch.toString(),
        'is_sent_message': true, // Mark as sent message
      };
      
      messagesJson.add(json.encode(messageEntry));
      await prefs.setStringList(_localMessagesKey, messagesJson);
      print('StorageService: Sent message stored successfully');
    } catch (e) {
      print('StorageService: Exception storing sent message: $e');
      throw Exception('Failed to store sent message: $e');
    }
  }

  // Get local messages for a specific conversation
  Future<List<Map<String, dynamic>>> getLocalMessages(String user1, String user2) async {
    try {
      print('StorageService: Retrieving local messages between $user1 and $user2');
      final prefs = await _getPrefs();
      final messagesJson = prefs.getStringList(_localMessagesKey) ?? [];
      
      final messages = <Map<String, dynamic>>[];
      
      for (final messageJson in messagesJson) {
        try {
          final messageEntry = json.decode(messageJson) as Map<String, dynamic>;
          final sender = messageEntry['sender'] as String;
          final recipient = messageEntry['recipient'] as String;
          
          // Include messages between the two users (in either direction)
          if ((sender == user1 && recipient == user2) || 
              (sender == user2 && recipient == user1)) {
            messages.add(messageEntry);
          }
        } catch (e) {
          print('StorageService: Error parsing local message: $e');
          continue; // Skip corrupted messages
        }
      }
      
      print('StorageService: Retrieved ${messages.length} local messages');
      return messages;
    } catch (e) {
      print('StorageService: Exception retrieving local messages: $e');
      return [];
    }
  }

  // Get sent messages for a specific conversation
  Future<List<Map<String, dynamic>>> getSentMessages(String user1, String user2) async {
    try {
      print('StorageService: Retrieving sent messages between $user1 and $user2');
      final prefs = await _getPrefs();
      final messagesJson = prefs.getStringList(_localMessagesKey) ?? [];
      
      final messages = <Map<String, dynamic>>[];
      
      for (final messageJson in messagesJson) {
        try {
          final messageEntry = json.decode(messageJson) as Map<String, dynamic>;
          final sender = messageEntry['sender'] as String;
          final recipient = messageEntry['recipient'] as String;
          final isSentMessage = messageEntry['is_sent_message'] == true;
          
          // Include sent messages between the two users
          if (isSentMessage && 
              ((sender == user1 && recipient == user2) || 
               (sender == user2 && recipient == user1))) {
            messages.add(messageEntry);
          }
        } catch (e) {
          print('StorageService: Error parsing sent message: $e');
          continue; // Skip corrupted messages
        }
      }
      
      print('StorageService: Retrieved ${messages.length} sent messages');
      return messages;
    } catch (e) {
      print('StorageService: Exception retrieving sent messages: $e');
      return [];
    }
  }

  // Update last seen timestamp
  Future<void> updateLastSeen() async {
    try {
      final prefs = await _getPrefs();
      final now = DateTime.now().toIso8601String();
      await prefs.setString(_lastSeenKey, now);
      print('StorageService: Last seen updated to $now');
    } catch (e) {
      print('StorageService: Exception updating last seen: $e');
    }
  }

  // Get last seen timestamp
  Future<DateTime?> getLastSeen() async {
    try {
      final prefs = await _getPrefs();
      final lastSeenStr = prefs.getString(_lastSeenKey);
      if (lastSeenStr != null) {
        return DateTime.parse(lastSeenStr);
      }
      return null;
    } catch (e) {
      print('StorageService: Exception getting last seen: $e');
      return null;
    }
  }

  // Clear local messages for a specific conversation
  Future<void> clearLocalMessages(String user1, String user2) async {
    try {
      print('StorageService: Clearing local messages between $user1 and $user2');
      final prefs = await _getPrefs();
      final messagesJson = prefs.getStringList(_localMessagesKey) ?? [];
      
      final filteredMessages = <String>[];
      
      for (final messageJson in messagesJson) {
        try {
          final messageEntry = json.decode(messageJson) as Map<String, dynamic>;
          final sender = messageEntry['sender'] as String;
          final recipient = messageEntry['recipient'] as String;
          
          // Keep messages that are NOT between the two users
          if (!((sender == user1 && recipient == user2) || 
                (sender == user2 && recipient == user1))) {
            filteredMessages.add(messageJson);
          }
        } catch (e) {
          print('StorageService: Error parsing message during clear: $e');
          continue;
        }
      }
      
      await prefs.setStringList(_localMessagesKey, filteredMessages);
      print('StorageService: Local messages cleared successfully');
    } catch (e) {
      print('StorageService: Exception clearing local messages: $e');
      throw Exception('Failed to clear local messages: $e');
    }
  }

  // Clear ALL local messages (for debugging)
  Future<void> clearAllLocalMessages() async {
    try {
      print('StorageService: Clearing ALL local messages');
      final prefs = await _getPrefs();
      await prefs.remove(_localMessagesKey);
      print('StorageService: All local messages cleared successfully');
    } catch (e) {
      print('StorageService: Exception clearing all local messages: $e');
      throw Exception('Failed to clear all local messages: $e');
    }
  }

  // ===== Notifications/Preferences =====
  Future<Set<int>> getMutedGroups() async {
    final prefs = await _getPrefs();
    final list = prefs.getStringList(_mutedGroupsKey) ?? [];
    return list.map((s) => int.tryParse(s)).whereType<int>().toSet();
  }

  Future<void> setMutedGroups(Set<int> ids) async {
    final prefs = await _getPrefs();
    await prefs.setStringList(_mutedGroupsKey, ids.map((e) => e.toString()).toList());
  }

  Future<Set<int>> getMutedChannels() async {
    final prefs = await _getPrefs();
    final list = prefs.getStringList(_mutedChannelsKey) ?? [];
    return list.map((s) => int.tryParse(s)).whereType<int>().toSet();
  }

  Future<void> setMutedChannels(Set<int> ids) async {
    final prefs = await _getPrefs();
    await prefs.setStringList(_mutedChannelsKey, ids.map((e) => e.toString()).toList());
  }

  // ===== Pinning =====
  Future<Map<String, dynamic>?> getPinnedGroupMessage(int groupId) async {
    final prefs = await _getPrefs();
    final raw = prefs.getString('$_pinnedGroupKeyPrefix$groupId');
    if (raw == null) return null;
    try {
      return json.decode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> setPinnedGroupMessage(int groupId, Map<String, dynamic> pinned) async {
    final prefs = await _getPrefs();
    await prefs.setString('$_pinnedGroupKeyPrefix$groupId', json.encode(pinned));
  }

  Future<void> clearPinnedGroupMessage(int groupId) async {
    final prefs = await _getPrefs();
    await prefs.remove('$_pinnedGroupKeyPrefix$groupId');
  }

  Future<Map<String, dynamic>?> getPinnedChannelPost(int channelId) async {
    final prefs = await _getPrefs();
    final raw = prefs.getString('$_pinnedChannelKeyPrefix$channelId');
    if (raw == null) return null;
    try {
      return json.decode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> setPinnedChannelPost(int channelId, Map<String, dynamic> pinned) async {
    final prefs = await _getPrefs();
    await prefs.setString('$_pinnedChannelKeyPrefix$channelId', json.encode(pinned));
  }

  Future<void> clearPinnedChannelPost(int channelId) async {
    final prefs = await _getPrefs();
    await prefs.remove('$_pinnedChannelKeyPrefix$channelId');
  }

  // ===== Group AES keys (shared_key mode) =====

  Future<void> storeGroupAesKey(int groupId, int version, Uint8List aesKey) async {
    await _secureStorage.write(
      key: 'group_aes_${groupId}_v$version',
      value: base64.encode(aesKey),
    );
  }

  Future<Uint8List?> getGroupAesKey(int groupId, int version) async {
    final val = await _secureStorage.read(key: 'group_aes_${groupId}_v$version');
    if (val == null) return null;
    return base64.decode(val);
  }

  Future<List<int>> getStoredGroupKeyVersions(int groupId) async {
    final all = await _secureStorage.readAll();
    final prefix = 'group_aes_${groupId}_v';
    final versions = <int>[];
    for (final key in all.keys) {
      if (key.startsWith(prefix)) {
        final vStr = key.substring(prefix.length);
        final v = int.tryParse(vStr);
        if (v != null) versions.add(v);
      }
    }
    versions.sort();
    return versions;
  }

  Future<void> clearGroupAesKeys(int groupId) async {
    final all = await _secureStorage.readAll();
    final prefix = 'group_aes_${groupId}_v';
    for (final key in all.keys) {
      if (key.startsWith(prefix)) await _secureStorage.delete(key: key);
    }
  }

  // ===== Last Read Tracking =====
  Future<void> setLastReadForGroup(int groupId, DateTime when) async {
    final prefs = await _getPrefs();
    await prefs.setString('$_lastReadGroupPrefix$groupId', when.toIso8601String());
  }

  Future<DateTime?> getLastReadForGroup(int groupId) async {
    final prefs = await _getPrefs();
    final raw = prefs.getString('$_lastReadGroupPrefix$groupId');
    if (raw == null) return null;
    try {
      return DateTime.parse(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> setLastReadForChannel(int channelId, DateTime when) async {
    final prefs = await _getPrefs();
    await prefs.setString('$_lastReadChannelPrefix$channelId', when.toIso8601String());
  }

  Future<DateTime?> getLastReadForChannel(int channelId) async {
    final prefs = await _getPrefs();
    final raw = prefs.getString('$_lastReadChannelPrefix$channelId');
    if (raw == null) return null;
    try {
      return DateTime.parse(raw);
    } catch (_) {
      return null;
    }
  }
}
