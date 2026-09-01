"""Direct-message events: send_message, get_messages, update_message_status, delete_message."""

import json
from datetime import datetime, timezone

from flask_socketio import emit

from ..extensions import socketio, logger, Session
from ..models import Message, Reaction
from ..state import connected_users, get_ws_username


def _msg_to_dict(msg: Message, username: str, session) -> dict:
    encrypted_aes_keys = {}
    if msg.encrypted_aes_keys_json:
        try:
            encrypted_aes_keys = json.loads(msg.encrypted_aes_keys_json)
        except Exception:
            pass

    reactions_rows = session.query(Reaction).filter_by(target_type='dm', target_id=msg.id).all()
    reactions_data: dict = {}
    for r in reactions_rows:
        if r.emoji not in reactions_data:
            reactions_data[r.emoji] = {'count': 0, 'users': [], 'hasMyReaction': False}
        reactions_data[r.emoji]['count'] += 1
        reactions_data[r.emoji]['users'].append(r.username)
        if r.username == username:
            reactions_data[r.emoji]['hasMyReaction'] = True

    return {
        'id': msg.id,
        'sender': msg.sender,
        'recipient': msg.recipient,
        'encrypted_message': msg.encrypted_message,
        'encrypted_aes_key': msg.encrypted_aes_key,
        'iv': msg.iv,
        'encrypted_aes_keys': encrypted_aes_keys,
        'timestamp': msg.timestamp.replace(tzinfo=timezone.utc).isoformat().replace('+00:00', 'Z'),
        'status': msg.status,
        'reactions': reactions_data,
        'reply_to_message_id': msg.reply_to_message_id,
    }


@socketio.on('send_message')
def handle_send_message(data):
    try:
        sender = get_ws_username()
        if not sender:
            emit('error', {'message': 'Authentication required'}); return

        recipient         = data.get('recipient')
        encrypted_message = data.get('encrypted_message')
        encrypted_aes_key = data.get('encrypted_aes_key')
        iv                = data.get('iv')
        encrypted_aes_keys    = data.get('encrypted_aes_keys', {})
        reply_to_message_id   = data.get('reply_to_message_id')

        if not all([recipient, encrypted_message, encrypted_aes_key, iv]):
            emit('error', {'message': 'Missing required fields'}); return

        session = Session()
        try:
            message = Message(
                sender=sender, recipient=recipient,
                encrypted_message=encrypted_message,
                encrypted_aes_key=encrypted_aes_key, iv=iv,
                encrypted_aes_keys_json=json.dumps(encrypted_aes_keys) if encrypted_aes_keys else None,
                timestamp=datetime.now(timezone.utc), status='sent',
                reply_to_message_id=int(reply_to_message_id) if reply_to_message_id else None,
            )
            session.add(message)
            session.commit()
            message_data = _msg_to_dict(message, sender, session)
        finally:
            session.close()

        emit('message_sent', message_data)
        emit('new_message', message_data, room=f"user_{recipient}")

        if recipient in connected_users:
            d_session = Session()
            try:
                msg = d_session.query(Message).filter_by(id=message_data['id']).first()
                if msg:
                    msg.status = 'delivered'
                    d_session.commit()
                    upd = {'message_id': message_data['id'], 'status': 'delivered', 'updated_by': recipient}
                    emit('message_status_updated', upd, room=f"user_{sender}")
                    emit('message_status_updated', upd, room=f"user_{recipient}")
            except Exception as e:
                d_session.rollback()
                logger.error(f"Delivered status error: {e}")
            finally:
                d_session.close()

        logger.info(f"Message sent from {sender} to {recipient}")
    except Exception as e:
        logger.error(f"Error sending message: {e}")
        emit('error', {'message': 'Failed to send message'})


@socketio.on('delete_message')
def handle_delete_message(data):
    """Any participant of the DM can delete their own or received messages."""
    try:
        username = get_ws_username()
        if not username:
            emit('error', {'message': 'Authentication required'}); return

        message_id = (data or {}).get('message_id')
        if not message_id:
            emit('error', {'message': 'message_id required'}); return

        session = Session()
        try:
            msg = session.query(Message).filter_by(id=message_id).first()
            if not msg:
                emit('error', {'message': 'Message not found'}); return
            if username not in (msg.sender, msg.recipient):
                emit('error', {'message': 'Not authorized'}); return
            sender, recipient = msg.sender, msg.recipient
            session.query(Reaction).filter_by(target_type='dm', target_id=message_id).delete()
            session.delete(msg)
            session.commit()
        finally:
            session.close()

        deleted_event = {'message_id': message_id}
        emit('message_deleted', deleted_event, room=f"user_{sender}")
        emit('message_deleted', deleted_event, room=f"user_{recipient}")
        logger.info(f"DM {message_id} deleted by {username}")
    except Exception as e:
        logger.error(f"Delete message error: {e}")
        emit('error', {'message': 'Failed to delete message'})


@socketio.on('get_messages')
def handle_get_messages(data):
    try:
        username = get_ws_username()
        if not username:
            emit('error', {'message': 'Authentication required'}); return

        other_user = data.get('other_user') if data else None
        session = Session()
        try:
            query = session.query(Message)
            if other_user:
                query = query.filter(
                    ((Message.sender == username) & (Message.recipient == other_user)) |
                    ((Message.sender == other_user) & (Message.recipient == username))
                )
            else:
                query = query.filter((Message.sender == username) | (Message.recipient == username))

            messages = query.order_by(Message.timestamp.desc()).limit(100).all()

            messages_to_deliver = [m for m in messages if m.recipient == username and m.status == 'sent']
            delivered_updates = []
            if messages_to_deliver:
                for m in messages_to_deliver:
                    m.status = 'delivered'
                    delivered_updates.append({'id': m.id, 'sender': m.sender, 'recipient': m.recipient})
                session.commit()

            messages_data = [_msg_to_dict(msg, username, session) for msg in messages]
        finally:
            session.close()

        for upd in delivered_updates:
            status_update = {'message_id': upd['id'], 'status': 'delivered', 'updated_by': username}
            emit('message_status_updated', status_update, room=f"user_{upd['sender']}")
            emit('message_status_updated', status_update, room=f"user_{upd['recipient']}")

        emit('messages_data', {'messages': messages_data})
    except Exception as e:
        logger.error(f"Error getting messages: {e}")
        emit('error', {'message': 'Failed to get messages'})


@socketio.on('update_message_status')
def handle_update_message_status(data):
    try:
        username = get_ws_username()
        if not username:
            emit('error', {'message': 'Authentication required'}); return

        message_id = data.get('message_id')
        status = data.get('status')

        if not all([message_id, status]) or status not in ['delivered', 'read']:
            emit('error', {'message': 'Missing or invalid fields'}); return

        session = Session()
        try:
            message = session.query(Message).filter_by(id=message_id).first()
            if not message or message.recipient != username:
                emit('error', {'message': 'Not authorized'}); return
            message.status = status
            session.commit()
            sender_username = message.sender
        finally:
            session.close()

        status_update = {'message_id': message_id, 'status': status, 'updated_by': username}
        emit('message_status_updated', status_update, room=f"user_{sender_username}")
        emit('message_status_updated', status_update, room=f"user_{username}")
    except Exception as e:
        logger.error(f"Error updating message status: {e}")
        emit('error', {'message': 'Failed to update message status'})
