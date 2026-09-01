import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'notifiers.dart';

/// Groups — messaging, keys, typing, moderation — extracted from god-object.
class GroupHandler {
  final IO.Socket Function() getSocket;
  final WsNotifiers n;
  final bool Function() isConnectedCheck;

  // Callbacks
  void Function(int groupId, List<Map<String, dynamic>> keys)? onGroupKeysReceived;
  void Function(int groupId, int keyVersion)? onGroupKeysAvailable;
  void Function(int groupId, String requester, String requesterPublicKey, int maxVersion)? onGroupKeyRequested;
  void Function(int groupId, List<Map<String, dynamic>> roles)? onGroupRolesData;
  void Function(int groupId, List<Map<String, dynamic>> members, List<Map<String, dynamic>> bans)? onGroupMembersWithRoles;
  void Function(int groupId)? onGroupRolesChanged;
  void Function(int groupId)? onKickedFromGroup;
  void Function(int groupId, String reason)? onBannedFromGroup;

  GroupHandler({required this.getSocket, required this.n, required this.isConnectedCheck});

  void register(IO.Socket socket) {
    socket.on('group_members', (data) {
      final groupId = (data['group_id'] as num).toInt();
      final members = List<String>.from(data['members'] ?? []);
      final next = Map<int, List<String>>.from(n.groupMembers.value);
      next[groupId] = members;
      n.groupMembers.value = next;
    });
    socket.on('group_messages_data', (data) {
      final groupId = (data['group_id'] as num).toInt();
      final msgs = List<Map<String, dynamic>>.from(data['messages'] ?? []);
      final next = Map<int, List<Map<String, dynamic>>>.from(n.groupMessages.value);
      next[groupId] = msgs;
      n.groupMessages.value = next;
    });
    socket.on('group_new_message', (data) {
      final groupId = (data['group_id'] as num).toInt();
      final message = Map<String, dynamic>.from(data);
      final next = Map<int, List<Map<String, dynamic>>>.from(n.groupMessages.value);
      final list = List<Map<String, dynamic>>.from(next[groupId] ?? const []);
      list.add(message);
      next[groupId] = list;
      n.groupMessages.value = next;
    });
    socket.on('group_message_deleted', (data) {
      final groupId = (data['group_id'] as num).toInt();
      final messageId = (data['message_id'] as num).toInt();
      final allGroups = Map<int, List<Map<String, dynamic>>>.from(n.groupMessages.value);
      if (allGroups.containsKey(groupId)) {
        allGroups[groupId] = allGroups[groupId]!.where((m) => m['id'] != messageId).toList();
        n.groupMessages.value = allGroups;
      }
    });
    socket.on('group_user_typing', (data) {
      final groupId = (data['group_id'] as num).toInt();
      final username = data['username'] as String?;
      final isTyping = data['is_typing'] == true;
      if (username == null) return;
      final typingMap = Map<int, Set<String>>.from(n.groupTyping.value);
      final current = Set<String>.from(typingMap[groupId] ?? const {});
      if (isTyping) {
        current.add(username);
      } else {
        current.remove(username);
      }
      typingMap[groupId] = current;
      n.groupTyping.value = typingMap;
    });
    socket.on('group_keys_data', (data) {
      final groupId = (data['group_id'] as num).toInt();
      final keys = List<Map<String, dynamic>>.from((data['keys'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
      if (onGroupKeysReceived != null) onGroupKeysReceived!(groupId, keys);
    });
    socket.on('group_keys_available', (data) {
      final groupId = (data['group_id'] as num).toInt();
      final keyVersion = (data['key_version'] as num).toInt();
      if (onGroupKeysAvailable != null) onGroupKeysAvailable!(groupId, keyVersion);
    });
    socket.on('group_key_requested', (data) {
      final groupId = (data['group_id'] as num).toInt();
      final requester = data['requester'] as String? ?? '';
      final requesterPublicKey = data['requester_public_key'] as String? ?? '';
      final maxVersion = (data['max_version'] as num?)?.toInt() ?? 1;
      if (onGroupKeyRequested != null) onGroupKeyRequested!(groupId, requester, requesterPublicKey, maxVersion);
    });
    socket.on('group_roles_data', (data) {
      final groupId = (data['group_id'] as num).toInt();
      final roles = List<Map<String, dynamic>>.from((data['roles'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
      if (onGroupRolesData != null) onGroupRolesData!(groupId, roles);
    });
    socket.on('group_roles_updated', (data) {
      final groupId = (data['group_id'] as num).toInt();
      final roles = List<Map<String, dynamic>>.from((data['roles'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
      if (onGroupRolesData != null) onGroupRolesData!(groupId, roles);
      if (onGroupRolesChanged != null) onGroupRolesChanged!(groupId);
    });
    socket.on('group_members_with_roles', (data) {
      final groupId = (data['group_id'] as num).toInt();
      final members = List<Map<String, dynamic>>.from((data['members'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
      final bans = List<Map<String, dynamic>>.from((data['bans'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
      if (onGroupMembersWithRoles != null) onGroupMembersWithRoles!(groupId, members, bans);
    });
    for (final ev in ['group_role_created', 'group_role_updated', 'group_role_deleted', 'group_role_assigned', 'group_member_kicked', 'group_member_banned', 'group_member_unbanned']) {
      socket.on(ev, (data) {
        final groupId = (data['group_id'] as num?)?.toInt();
        if (groupId != null && onGroupRolesChanged != null) onGroupRolesChanged!(groupId);
      });
    }
    socket.on('you_were_kicked', (data) {
      final groupId = (data['group_id'] as num).toInt();
      if (onKickedFromGroup != null) onKickedFromGroup!(groupId);
    });
    socket.on('you_were_banned', (data) {
      final groupId = (data['group_id'] as num).toInt();
      final reason = data['reason'] as String? ?? '';
      if (onBannedFromGroup != null) onBannedFromGroup!(groupId, reason);
    });
  }

  // ── Public API (delegated by facade) ─────────
  void getGroupMembers(int groupId) {
    if (!isConnectedCheck()) return;
    getSocket().emit('get_group_members', {'group_id': groupId});
  }

  void joinGroup(int groupId) {
    if (!isConnectedCheck()) return;
    getSocket().emit('join_group', {'group_id': groupId});
  }

  void getGroupMessages(int groupId) {
    if (!isConnectedCheck()) return;
    getSocket().emit('get_group_messages', {'group_id': groupId});
  }

  void createGroupMessage({required int groupId, required String encryptedMessage, required String iv, required Map<String, String> encryptedAesKeys, int? replyToMessageId}) {
    if (!isConnectedCheck()) return;
    getSocket().emit('create_group_message', {
      'group_id': groupId,
      'encrypted_message': encryptedMessage,
      'iv': iv,
      'encrypted_aes_keys': encryptedAesKeys,
      if (replyToMessageId != null) 'reply_to_message_id': replyToMessageId,
    });
  }

  void createGroupMessageSharedKey({required int groupId, required String encryptedMessage, required String iv, required int keyVersion, int? replyToMessageId}) {
    if (!isConnectedCheck()) return;
    getSocket().emit('create_group_message', {
      'group_id': groupId,
      'encrypted_message': encryptedMessage,
      'iv': iv,
      'key_version': keyVersion,
      if (replyToMessageId != null) 'reply_to_message_id': replyToMessageId,
    });
  }

  void distributeGroupKeys({required int groupId, required int keyVersion, required List<Map<String, String>> keys}) {
    if (!isConnectedCheck()) return;
    getSocket().emit('distribute_group_keys', {'group_id': groupId, 'key_version': keyVersion, 'keys': keys});
  }

  void getGroupKeys(int groupId) {
    if (!isConnectedCheck()) return;
    getSocket().emit('get_group_keys', {'group_id': groupId});
  }

  void requestGroupKeyForMember(int groupId, String myPublicKey) {
    if (!isConnectedCheck()) return;
    getSocket().emit('request_group_key_for_member', {'group_id': groupId, 'public_key': myPublicKey});
  }

  void deleteGroupMessage(int messageId) {
    if (!isConnectedCheck()) return;
    getSocket().emit('delete_group_message', {'message_id': messageId});
  }

  void setGroupLastRead(int groupId) {
    if (!isConnectedCheck()) return;
    getSocket().emit('set_group_last_read', {'group_id': groupId});
  }

  void startTypingInGroup(int groupId) {
    if (!isConnectedCheck()) return;
    getSocket().emit('group_typing_start', {'group_id': groupId});
  }

  void stopTypingInGroup(int groupId) {
    if (!isConnectedCheck()) return;
    getSocket().emit('group_typing_stop', {'group_id': groupId});
  }

  void getGroupRoles(int groupId) {
    if (!isConnectedCheck()) return;
    getSocket().emit('get_group_roles', {'group_id': groupId});
  }

  void getGroupMembersWithRoles(int groupId) {
    if (!isConnectedCheck()) return;
    getSocket().emit('get_group_members_with_roles', {'group_id': groupId});
  }

  void createGroupRole({required int groupId, required String name, required String color, required Map<String, bool> permissions, int position = 1}) {
    if (!isConnectedCheck()) return;
    getSocket().emit('create_group_role', {'group_id': groupId, 'name': name, 'color': color, 'permissions': permissions, 'position': position});
  }

  void updateGroupRole({required int roleId, String? name, String? color, Map<String, bool>? permissions, int? position}) {
    if (!isConnectedCheck()) return;
    getSocket().emit('update_group_role', {'role_id': roleId, if (name != null) 'name': name, if (color != null) 'color': color, if (permissions != null) 'permissions': permissions, if (position != null) 'position': position});
  }

  void deleteGroupRole(int roleId) {
    if (!isConnectedCheck()) return;
    getSocket().emit('delete_group_role', {'role_id': roleId});
  }

  void assignGroupRole({required int groupId, required String targetUsername, int? roleId}) {
    if (!isConnectedCheck()) return;
    getSocket().emit('assign_group_role', {'group_id': groupId, 'target_username': targetUsername, 'role_id': roleId});
  }

  void kickGroupMember(int groupId, String targetUsername) {
    if (!isConnectedCheck()) return;
    getSocket().emit('kick_group_member', {'group_id': groupId, 'target_username': targetUsername});
  }

  void banGroupMember(int groupId, String targetUsername, {String reason = ''}) {
    if (!isConnectedCheck()) return;
    getSocket().emit('ban_group_member', {'group_id': groupId, 'target_username': targetUsername, 'reason': reason});
  }

  void unbanGroupMember(int groupId, String targetUsername) {
    if (!isConnectedCheck()) return;
    getSocket().emit('unban_group_member', {'group_id': groupId, 'target_username': targetUsername});
  }
}
