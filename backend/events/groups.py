"""Group and channel events: listing, membership, messaging and typing."""

import json
from datetime import datetime, timezone

from flask_socketio import emit, join_room

from ..extensions import socketio, logger, Session
from ..models import Group, GroupMembership, GroupMessage, GroupBan, GroupRole, Channel, ChannelMembership, Reaction
from ..state import get_ws_username
from ..utils.permissions import has_permission


@socketio.on('get_channels')
def handle_get_channels(data):
    """Return all public channels plus channels the user is a member of."""
    try:
        username = get_ws_username()
        if not username:
            emit('error', {'message': 'Authentication required'})
            return

        session = Session()
        try:
            member_ids = {
                m.channel_id
                for m in session.query(ChannelMembership).filter_by(username=username).all()
            }
            channels = session.query(Channel).filter_by(is_public=True).all()
            channels_data = []
            for c in channels:
                settings = {}
                try:
                    settings = json.loads(c.settings_json or '{}')
                except Exception:
                    pass
                channels_data.append({
                    'id': c.id, 'name': c.name, 'creator': c.creator,
                    'is_public': c.is_public, 'is_member': c.id in member_ids,
                    'settings': settings,
                })
        finally:
            session.close()
        emit('channels_data', {'channels': channels_data})

    except Exception as e:
        logger.error(f"Error getting channels: {e}")
        emit('error', {'message': 'Failed to get channels'})


@socketio.on('get_groups')
def handle_get_groups(data):
    """Get groups list"""
    try:
        username = get_ws_username()
        if not username:
            emit('error', {'message': 'Authentication required'})
            return

        session = Session()
        try:
            member_ids = {m.group_id for m in session.query(GroupMembership).filter_by(username=username).all()}
            public_ids = {g.id for g in session.query(Group).filter_by(is_public=True).all()}
            all_ids = member_ids | public_ids
            groups = session.query(Group).filter(Group.id.in_(all_ids)).all() if all_ids else []
            groups_data = [{
                'id': g.id, 'name': g.name, 'creator': g.creator,
                'is_public': g.is_public, 'encryption_mode': g.encryption_mode,
                'is_member': g.id in member_ids,
            } for g in groups]
        finally:
            session.close()
        emit('groups_data', {'groups': groups_data})

    except Exception as e:
        logger.error(f"Error getting groups: {e}")
        emit('error', {'message': 'Failed to get groups'})


# --- Group membership and messaging ---
@socketio.on('get_group_members')
def handle_get_group_members(data):
    try:
        username = get_ws_username()
        if not username:
            emit('error', {'message': 'Authentication required'})
            return
        group_id = data.get('group_id') if data else None
        if not group_id:
            emit('error', {'message': 'group_id required'})
            return
        session = Session()
        try:
            grp = session.query(Group).filter_by(id=group_id).first()
            if not grp:
                emit('error', {'message': 'Group not found'})
                return
            is_member = session.query(GroupMembership).filter_by(group_id=group_id, username=username).first() is not None
            if not grp.is_public and not is_member:
                emit('error', {'message': 'Not a member of this group'})
                return
            members = session.query(GroupMembership).filter_by(group_id=group_id).all()
            usernames = [m.username for m in members]
        finally:
            session.close()
        emit('group_members', {'group_id': group_id, 'members': usernames})
    except Exception as e:
        logger.error(f"Error getting group members: {e}")
        emit('error', {'message': 'Failed to get group members'})


@socketio.on('join_group')
def handle_join_group(data):
    try:
        username = get_ws_username()
        if not username:
            emit('error', {'message': 'Authentication required'})
            return
        group_id = data.get('group_id') if data else None
        if not group_id:
            emit('error', {'message': 'group_id required'})
            return
        session = Session()
        try:
            grp = session.query(Group).filter_by(id=group_id).first()
            if not grp:
                emit('error', {'message': 'Group not found'})
                return
            if not grp.is_public:
                emit('error', {'message': 'This group is private'})
                return
            # Banned users cannot rejoin
            ban = session.query(GroupBan).filter_by(group_id=group_id, username=username).first()
            if ban:
                emit('error', {'message': 'You are banned from this group'})
                return
            existing = session.query(GroupMembership).filter_by(group_id=group_id, username=username).first()
            if not existing:
                # Assign default member role
                member_role = session.query(GroupRole).filter_by(
                    group_id=group_id, name='member', is_system=True).first()
                gm = GroupMembership(group_id=group_id, username=username,
                                     role_id=member_role.id if member_role else None)
                session.add(gm)
                session.commit()
        finally:
            session.close()
        join_room(f"group_{group_id}")
        emit('group_joined', {'group_id': group_id, 'username': username})
    except Exception as e:
        logger.error(f"Error joining group: {e}")
        emit('error', {'message': 'Failed to join group'})


@socketio.on('get_group_messages')
def handle_get_group_messages(data):
    try:
        username = get_ws_username()
        if not username:
            emit('error', {'message': 'Authentication required'})
            return
        group_id = data.get('group_id') if data else None
        if not group_id:
            emit('error', {'message': 'group_id required'})
            return
        session = Session()
        try:
            grp = session.query(Group).filter_by(id=group_id).first()
            if not grp:
                emit('error', {'message': 'Group not found'})
                return
            # Allow if public or user is a member
            is_member = session.query(GroupMembership).filter_by(group_id=group_id, username=username).first() is not None
            if not grp.is_public and not is_member:
                emit('error', {'message': 'Not a member of this group'})
                return
            messages = session.query(GroupMessage).filter_by(group_id=group_id).order_by(GroupMessage.timestamp.asc()).all()
            # Pre-fetch all reactions for these messages in one query
            msg_ids = [m.id for m in messages]
            all_reactions = session.query(Reaction).filter(
                Reaction.target_type == 'group_message',
                Reaction.target_id.in_(msg_ids)
            ).all() if msg_ids else []
            reactions_by_msg: dict = {}
            for r in all_reactions:
                d = reactions_by_msg.setdefault(r.target_id, {})
                if r.emoji not in d:
                    d[r.emoji] = {'count': 0, 'users': [], 'hasMyReaction': False}
                d[r.emoji]['count'] += 1
                d[r.emoji]['users'].append(r.username)
                if r.username == username:
                    d[r.emoji]['hasMyReaction'] = True

            messages_data = []
            for msg in messages:
                encrypted_aes_keys = {}
                if grp.encryption_mode == 'per_participant' and msg.encrypted_aes_keys_json:
                    try:
                        encrypted_aes_keys = json.loads(msg.encrypted_aes_keys_json)
                    except Exception as e:
                        logger.warning(f"Failed to parse encrypted_aes_keys_json for group msg {msg.id}: {e}")
                entry = {
                    'id': msg.id,
                    'group_id': msg.group_id,
                    'author': msg.author,
                    'encrypted_message': msg.encrypted_message,
                    'iv': msg.iv,
                    'encryption_mode': grp.encryption_mode,
                    'timestamp': msg.timestamp.isoformat(),
                    'reactions': reactions_by_msg.get(msg.id, {}),
                    'reply_to_message_id': msg.reply_to_message_id,
                }
                if grp.encryption_mode == 'shared_key':
                    entry['key_version'] = msg.key_version
                else:
                    entry['encrypted_aes_keys'] = encrypted_aes_keys
                messages_data.append(entry)
        finally:
            session.close()
        # Join room to receive live updates
        join_room(f"group_{group_id}")
        emit('group_messages_data', {'group_id': group_id, 'messages': messages_data})
    except Exception as e:
        logger.error(f"Error getting group messages: {e}")
        emit('error', {'message': 'Failed to get group messages'})


@socketio.on('create_group_message')
def handle_create_group_message(data):
    try:
        username = get_ws_username()
        if not username:
            emit('error', {'message': 'Authentication required'})
            return
        group_id = data.get('group_id')
        encrypted_message = data.get('encrypted_message')
        iv = data.get('iv')
        if not all([group_id, encrypted_message, iv]):
            emit('error', {'message': 'Missing required fields'})
            return
        session = Session()
        try:
            grp = session.query(Group).filter_by(id=group_id).first()
            if not grp:
                emit('error', {'message': 'Group not found'})
                return
            is_member = session.query(GroupMembership).filter_by(group_id=group_id, username=username).first() is not None
            if not is_member:
                emit('error', {'message': 'Not a member of this group'})
                return
            if not has_permission(session, group_id, username, 'send_messages'):
                emit('error', {'message': 'You do not have permission to send messages'})
                return

            reply_to_message_id = data.get('reply_to_message_id')

            if grp.encryption_mode == 'shared_key':
                key_version = data.get('key_version')
                if not key_version:
                    emit('error', {'message': 'key_version required for shared_key mode'})
                    return
                gm = GroupMessage(
                    group_id=group_id, author=username,
                    encrypted_message=encrypted_message, iv=iv,
                    key_version=int(key_version),
                    timestamp=datetime.now(timezone.utc),
                    reply_to_message_id=int(reply_to_message_id) if reply_to_message_id else None,
                )
                message_data_extra = {'key_version': int(key_version)}
            else:
                encrypted_aes_keys = data.get('encrypted_aes_keys') or {}
                if not isinstance(encrypted_aes_keys, dict):
                    emit('error', {'message': 'encrypted_aes_keys must be a dict'})
                    return
                gm = GroupMessage(
                    group_id=group_id, author=username,
                    encrypted_message=encrypted_message, iv=iv,
                    encrypted_aes_keys_json=json.dumps(encrypted_aes_keys),
                    timestamp=datetime.now(timezone.utc),
                    reply_to_message_id=int(reply_to_message_id) if reply_to_message_id else None,
                )
                message_data_extra = {'encrypted_aes_keys': encrypted_aes_keys}

            session.add(gm)
            session.commit()
            message_data = {
                'id': gm.id, 'group_id': group_id, 'author': username,
                'encrypted_message': encrypted_message, 'iv': iv,
                'encryption_mode': grp.encryption_mode,
                'timestamp': gm.timestamp.isoformat(),
                'reactions': {},
                **message_data_extra,
            }
        finally:
            session.close()
        # Acks and broadcasts
        emit('group_message_sent', message_data)
        emit('group_new_message', message_data, room=f"group_{group_id}")
    except Exception as e:
        logger.error(f"Error creating group message: {e}")
        emit('error', {'message': 'Failed to create group message'})


@socketio.on('set_group_last_read')
def handle_set_group_last_read(data):
    try:
        # Currently a no-op; placeholder for future persistence
        group_id = data.get('group_id') if data else None
        if not group_id:
            emit('error', {'message': 'group_id required'})
            return
        emit('group_last_read_set', {'group_id': group_id})
    except Exception as e:
        logger.error(f"Error setting group last read: {e}")
        emit('error', {'message': 'Failed to set group last read'})


@socketio.on('group_typing_start')
def handle_group_typing_start(data):
    try:
        username = get_ws_username()
        if not username:
            return
        group_id = data.get('group_id') if data else None
        if not group_id:
            return
        emit('group_user_typing', {'group_id': group_id, 'username': username, 'is_typing': True}, room=f"group_{group_id}")
    except Exception as e:
        logger.error(f"Error handling group typing start: {e}")


@socketio.on('group_typing_stop')
def handle_group_typing_stop(data):
    try:
        username = get_ws_username()
        if not username:
            return
        group_id = data.get('group_id') if data else None
        emit('group_user_typing', {'group_id': group_id, 'username': username, 'is_typing': False}, room=f"group_{group_id}")
    except Exception as e:
        logger.error(f"Error handling group typing stop: {e}")


@socketio.on('delete_group_message')
def handle_delete_group_message(data):
    """Delete a group message. Own messages always allowed; others require delete_others_messages."""
    try:
        username = get_ws_username()
        if not username:
            emit('error', {'message': 'Authentication required'}); return

        message_id = (data or {}).get('message_id')
        if not message_id:
            emit('error', {'message': 'message_id required'}); return

        session = Session()
        try:
            msg = session.query(GroupMessage).filter_by(id=message_id).first()
            if not msg:
                emit('error', {'message': 'Message not found'}); return

            is_own = msg.author == username
            if not is_own and not has_permission(session, msg.group_id, username, 'delete_others_messages'):
                emit('error', {'message': 'No permission to delete this message'}); return

            group_id = msg.group_id
            session.query(Reaction).filter_by(target_type='group_message', target_id=message_id).delete()
            session.delete(msg)
            session.commit()
        finally:
            session.close()

        emit('group_message_deleted', {'group_id': group_id, 'message_id': message_id},
             room=f"group_{group_id}")
        logger.info(f"Group message {message_id} deleted by {username}")
    except Exception as e:
        logger.error(f"Delete group message WS error: {e}")
        emit('error', {'message': 'Failed to delete message'})
