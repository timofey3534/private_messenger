import 'package:flutter/foundation.dart';

/// Centralized reactive state for WebSocket — extracted from god-object.
class WsNotifiers {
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
  final ValueNotifier<Map<int, List<String>>> groupMembers = ValueNotifier<Map<int, List<String>>>({});
  final ValueNotifier<Map<int, List<Map<String, dynamic>>>> groupMessages = ValueNotifier<Map<int, List<Map<String, dynamic>>>>({});
  final ValueNotifier<Map<int, Set<String>>> groupTyping = ValueNotifier<Map<int, Set<String>>>({});

  void disposeAll() {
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
    groupMembers.dispose();
    groupMessages.dispose();
    groupTyping.dispose();
  }
}
