"""Group key distribution events (shared_key encryption mode).

These move encrypted AES keys between members so newcomers can decrypt history:
- ``distribute_group_keys`` stores per-member encrypted keys for a version.
- ``get_group_keys`` returns the caller's key versions for a group.
- ``request_group_key_for_member`` asks online members to re-encrypt for a newcomer.
"""

from flask_socketio import emit
from sqlalchemy import func

from ..extensions import socketio, logger, Session
from ..models import Group, GroupMembership, GroupKey
from ..state import connected_users, get_ws_username


@socketio.on('distribute_group_keys')
def handle_distribute_group_keys(data):
    """Member stores encrypted AES key for other members (creation or invite)."""
    try:
        username = get_ws_username()
        if not username:
            emit('error', {'message': 'Authentication required'}); return

        group_id   = data.get('group_id')
        key_version = int(data.get('key_version', 1))
        keys       = data.get('keys') or []   # [{username, encrypted_key}]

        if not group_id or not keys:
            emit('error', {'message': 'group_id and keys required'}); return

        session = Session()
        grp = session.query(Group).filter_by(id=group_id).first()
        if not grp or grp.encryption_mode != 'shared_key':
            session.close(); emit('error', {'message': 'Group not found or not shared_key mode'}); return

        is_member = session.query(GroupMembership).filter_by(group_id=group_id, username=username).first() is not None
        if not is_member:
            session.close(); emit('error', {'message': 'Not authorized'}); return

        for entry in keys:
            target = entry.get('username')
            enc_key = entry.get('encrypted_key')
            if not target or not enc_key:
                continue
            session.query(GroupKey).filter_by(group_id=group_id, key_version=key_version, username=target).delete()
            session.add(GroupKey(group_id=group_id, key_version=key_version, username=target, encrypted_key=enc_key))

        session.commit()

        # Notify online recipients
        for entry in keys:
            target = entry.get('username')
            if target and target != username:
                target_sid = connected_users.get(target)
                if target_sid:
                    socketio.emit('group_keys_available', {'group_id': group_id, 'key_version': key_version}, room=target_sid)

        session.close()
        emit('group_keys_distributed', {'group_id': group_id, 'key_version': key_version})

    except Exception as e:
        logger.error(f"Error distributing group keys: {e}")
        emit('error', {'message': 'Failed to distribute keys'})


@socketio.on('get_group_keys')
def handle_get_group_keys(data):
    """Return all encrypted key versions for the calling user in a group."""
    try:
        username = get_ws_username()
        if not username:
            emit('error', {'message': 'Authentication required'}); return

        group_id = (data or {}).get('group_id')
        if not group_id:
            emit('error', {'message': 'group_id required'}); return

        session = Session()
        keys = session.query(GroupKey).filter_by(group_id=group_id, username=username).all()
        keys_data = [{'key_version': k.key_version, 'encrypted_key': k.encrypted_key} for k in keys]
        session.close()
        emit('group_keys_data', {'group_id': group_id, 'keys': keys_data})

    except Exception as e:
        logger.error(f"Error getting group keys: {e}")
        emit('error', {'message': 'Failed to get group keys'})


@socketio.on('request_group_key_for_member')
def handle_request_group_key_for_member(data):
    """New member broadcasts a key request to online group members."""
    try:
        username = get_ws_username()
        if not username:
            return

        group_id   = (data or {}).get('group_id')
        public_key = (data or {}).get('public_key')
        if not group_id or not public_key:
            return

        session = Session()
        grp = session.query(Group).filter_by(id=group_id).first()
        if not grp or grp.encryption_mode != 'shared_key':
            session.close(); return

        is_member = session.query(GroupMembership).filter_by(group_id=group_id, username=username).first() is not None
        if not is_member:
            session.close(); return

        max_ver = session.query(func.max(GroupKey.key_version)).filter_by(group_id=group_id).scalar() or 1
        session.close()

        emit('group_key_requested', {
            'group_id': group_id,
            'requester': username,
            'requester_public_key': public_key,
            'max_version': max_ver,
        }, room=f"group_{group_id}", include_self=False)

    except Exception as e:
        logger.error(f"Error requesting group key: {e}")
