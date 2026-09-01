import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'notifiers.dart';

/// DM messaging — extracted from WebSocketService god-object.
class MessagingHandler {
  final IO.Socket Function() getSocket;
  final WsNotifiers n;
  final bool Function() isConnectedCheck;

  // Callbacks (kept for backward compat, normally would be streams)
  void Function(Map<String, dynamic>)? onNewMessage;
  void Function(Map<String, dynamic>)? onMessageSent;
  void Function(Map<String, dynamic>)? onMessageStatusUpdated;

  MessagingHandler({required this.getSocket, required this.n, required this.isConnectedCheck});

  void register(IO.Socket socket) {
    socket.on('new_message', (data) => _handleNewMessage(data));
    socket.on('message_sent', (data) {
      final msg = Map<String, dynamic>.from(data);
      final current = List<Map<String, dynamic>>.from(n.messages.value);
      current.removeWhere((m) => m['id'] == msg['id']);
      current.insert(0, msg);
      n.messages.value = current;
      if (onMessageSent != null) onMessageSent!(msg);
    });
    socket.on('messages_data', (data) {
      if (data['messages'] != null) {
        n.messages.value = List<Map<String, dynamic>>.from(data['messages']);
      }
    });
    socket.on('message_status_updated', (data) => _handleMessageStatusUpdate(data));
    socket.on('message_deleted', (data) {
      final messageId = (data['message_id'] as num).toInt();
      final updated = List<Map<String, dynamic>>.from(n.messages.value);
      updated.removeWhere((m) => m['id'] == messageId);
      n.messages.value = updated;
    });
  }

  void sendMessage({
    required String recipient,
    required String encryptedMessage,
    required String encryptedAesKey,
    required String iv,
    Map<String, String>? encryptedAesKeys,
    int? replyToMessageId,
  }) {
    if (!isConnectedCheck()) throw Exception('Not connected to server');
    getSocket().emit('send_message', {
      'recipient': recipient,
      'encrypted_message': encryptedMessage,
      'encrypted_aes_key': encryptedAesKey,
      'iv': iv,
      if (encryptedAesKeys != null) 'encrypted_aes_keys': encryptedAesKeys,
      if (replyToMessageId != null) 'reply_to_message_id': replyToMessageId,
    });
  }

  void getMessages({String? otherUser}) {
    if (!isConnectedCheck()) throw Exception('Not connected to server');
    final data = <String, dynamic>{};
    if (otherUser != null) data['other_user'] = otherUser;
    getSocket().emit('get_messages', data);
  }

  void deleteMessage(int messageId) {
    if (!isConnectedCheck()) return;
    getSocket().emit('delete_message', {'message_id': messageId});
  }

  void updateMessageStatus(int messageId, String status) {
    if (!isConnectedCheck()) return;
    getSocket().emit('update_message_status', {'message_id': messageId, 'status': status});
  }

  void _handleNewMessage(dynamic data) {
    final messageData = Map<String, dynamic>.from(data);
    final currentMessages = List<Map<String, dynamic>>.from(n.messages.value);
    currentMessages.insert(0, messageData);
    n.messages.value = currentMessages;
    if (onNewMessage != null) onNewMessage!(messageData);
  }

  void _handleMessageStatusUpdate(dynamic data) {
    final statusData = Map<String, dynamic>.from(data);
    final currentMessages = List<Map<String, dynamic>>.from(n.messages.value);
    for (int i = 0; i < currentMessages.length; i++) {
      if (currentMessages[i]['id'] == statusData['message_id']) {
        currentMessages[i]['status'] = statusData['status'];
        break;
      }
    }
    n.messages.value = currentMessages;
    if (onMessageStatusUpdated != null) onMessageStatusUpdated!(statusData);
  }
}
