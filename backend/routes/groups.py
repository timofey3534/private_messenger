"""REST group endpoints: create/list groups, members, join and leave."""

from datetime import datetime

from flask import request, jsonify
from flask_jwt_extended import jwt_required, get_jwt_identity

from ..extensions import app, logger, Session
from ..models import Group, GroupMembership, GroupMessage, GroupBan, GroupLastRead, GroupRole
from ..utils.permissions import create_system_roles, has_permission


@app.route('/groups', methods=['POST'])
@jwt_required()
def create_group():
    username = get_jwt_identity()
    data = request.get_json() or {}
    name = (data.get('name') or '').strip()
    is_public = bool(data.get('is_public', True))
    encryption_mode = data.get('encryption_mode', 'per_participant')

    if not name or len(name) > 100:
        return jsonify({'message': 'Group name must be 1–100 characters'}), 400
    if encryption_mode not in ('per_participant', 'shared_key'):
        return jsonify({'message': 'encryption_mode must be per_participant or shared_key'}), 400

    session = Session()
    try:
        grp = Group(name=name, creator=username, is_public=is_public, encryption_mode=encryption_mode)
        session.add(grp)
        session.flush()
        # Create system roles for the group
        owner_role, _ = create_system_roles(session, grp.id)
        # Add creator as owner
        session.add(GroupMembership(group_id=grp.id, username=username, role_id=owner_role.id))
        session.commit()
        return jsonify({
            'id': grp.id, 'name': name,
            'is_public': is_public, 'encryption_mode': encryption_mode,
            'creator': username,
        }), 201
    except Exception as e:
        session.rollback()
        logger.error(f"Create group error: {e}")
        return jsonify({'message': 'Failed to create group'}), 500
    finally:
        session.close()


@app.route('/groups', methods=['GET'])
@jwt_required()
def get_groups_rest():
    username = get_jwt_identity()
    session = Session()
    try:
        member_ids = {m.group_id for m in session.query(GroupMembership).filter_by(username=username).all()}
        public_ids = {g.id for g in session.query(Group).filter_by(is_public=True).all()}
        all_ids = member_ids | public_ids
        groups = session.query(Group).filter(Group.id.in_(all_ids)).all() if all_ids else []
        result = [{
            'id': g.id, 'name': g.name, 'creator': g.creator,
            'is_public': g.is_public, 'encryption_mode': g.encryption_mode,
            'is_member': g.id in member_ids,
        } for g in groups]
        return jsonify({'groups': result}), 200
    except Exception as e:
        logger.error(f"Get groups error: {e}")
        return jsonify({'message': 'Failed to get groups'}), 500
    finally:
        session.close()


@app.route('/groups/members/<int:group_id>', methods=['GET'])
@jwt_required()
def get_group_members_rest(group_id):
    username = get_jwt_identity()
    session = Session()
    try:
        grp = session.query(Group).filter_by(id=group_id).first()
        if not grp:
            return jsonify({'message': 'Group not found'}), 404
        is_member = session.query(GroupMembership).filter_by(group_id=group_id, username=username).first() is not None
        if not grp.is_public and not is_member:
            return jsonify({'message': 'Not a member'}), 403
        members = [m.username for m in session.query(GroupMembership).filter_by(group_id=group_id).all()]
        return jsonify({'members': members}), 200
    except Exception as e:
        logger.error(f"Get group members error: {e}")
        return jsonify({'message': 'Failed to get members'}), 500
    finally:
        session.close()


@app.route('/groups/join', methods=['POST'])
@jwt_required()
def join_group_rest():
    username = get_jwt_identity()
    data = request.get_json() or {}
    group_id = data.get('group_id')
    session = Session()
    try:
        grp = session.query(Group).filter_by(id=group_id).first()
        if not grp:
            return jsonify({'message': 'Group not found'}), 404
        if not grp.is_public:
            return jsonify({'message': 'This group is private'}), 403
        # Ban check — parity with WS handle_join_group
        if session.query(GroupBan).filter_by(group_id=group_id, username=username).first():
            return jsonify({'message': 'You are banned from this group'}), 403
        if not session.query(GroupMembership).filter_by(group_id=group_id, username=username).first():
            # Assign default member role (parity with WS)
            member_role = session.query(GroupRole).filter_by(
                group_id=group_id, name='member', is_system=True).first()
            session.add(GroupMembership(
                group_id=group_id, username=username,
                role_id=member_role.id if member_role else None))
            session.commit()
        return jsonify({'message': 'Joined successfully'}), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Join group error: {e}")
        return jsonify({'message': 'Failed to join group'}), 500
    finally:
        session.close()


@app.route('/groups/leave', methods=['POST'])
@jwt_required()
def leave_group_rest():
    username = get_jwt_identity()
    data = request.get_json() or {}
    group_id = data.get('group_id')
    session = Session()
    try:
        existing = session.query(GroupMembership).filter_by(group_id=group_id, username=username).first()
        if existing:
            session.delete(existing)
            session.commit()
        return jsonify({'message': 'Left successfully'}), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Leave group error: {e}")
        return jsonify({'message': 'Failed to leave group'}), 500
    finally:
        session.close()


# ── Moderation (REST wrappers for WS kick/ban) ────────────────────────────────

@app.route('/groups/kick', methods=['POST'])
@jwt_required()
def kick_group_member_rest():
    username = get_jwt_identity()
    data = request.get_json() or {}
    group_id = data.get('group_id')
    target = data.get('username')
    session = Session()
    try:
        if not has_permission(session, group_id, username, 'kick_members'):
            return jsonify({'message': 'No permission'}), 403
        m = session.query(GroupMembership).filter_by(group_id=group_id, username=target).first()
        if m:
            session.delete(m)
            session.commit()
        return jsonify({'message': 'Kicked'}), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Kick group member error: {e}")
        return jsonify({'message': 'Failed to kick'}), 500
    finally:
        session.close()


@app.route('/groups/ban', methods=['POST'])
@jwt_required()
def ban_group_member_rest():
    username = get_jwt_identity()
    data = request.get_json() or {}
    group_id = data.get('group_id')
    target = data.get('username')
    reason = data.get('reason', '')
    session = Session()
    try:
        if not has_permission(session, group_id, username, 'ban_members'):
            return jsonify({'message': 'No permission'}), 403
        m = session.query(GroupMembership).filter_by(group_id=group_id, username=target).first()
        if m:
            session.delete(m)
        existing = session.query(GroupBan).filter_by(group_id=group_id, username=target).first()
        if not existing:
            session.add(GroupBan(group_id=group_id, username=target, banned_by=username, reason=reason))
        session.commit()
        return jsonify({'message': 'Banned'}), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Ban group member error: {e}")
        return jsonify({'message': 'Failed to ban'}), 500
    finally:
        session.close()


# ── Message CRUD ──────────────────────────────────────────────────────────────

@app.route('/groups/message/<int:message_id>', methods=['DELETE'])
@jwt_required()
def delete_group_message(message_id):
    username = get_jwt_identity()
    session = Session()
    try:
        msg = session.query(GroupMessage).filter_by(id=message_id).first()
        if not msg:
            return jsonify({'message': 'Message not found'}), 404
        is_own = msg.author == username
        can_delete = is_own or has_permission(session, msg.group_id, username, 'delete_others_messages')
        if not can_delete:
            return jsonify({'message': 'Not authorized'}), 403
        session.delete(msg)
        session.commit()
        return jsonify({'message': 'Deleted'}), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Delete group message error: {e}")
        return jsonify({'message': 'Failed to delete message'}), 500
    finally:
        session.close()


@app.route('/groups/message/<int:message_id>', methods=['PATCH'])
@jwt_required()
def edit_group_message(message_id):
    username = get_jwt_identity()
    data = request.get_json() or {}
    session = Session()
    try:
        msg = session.query(GroupMessage).filter_by(id=message_id).first()
        if not msg:
            return jsonify({'message': 'Message not found'}), 404
        if msg.author != username:
            return jsonify({'message': 'Not authorized'}), 403
        # Plaintext edit stored in encrypted_message for now (client may send new ciphertext)
        if 'content' in data:
            msg.encrypted_message = data['content']
        session.commit()
        return jsonify({'message': 'Updated'}), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Edit group message error: {e}")
        return jsonify({'message': 'Failed to edit message'}), 500
    finally:
        session.close()


# ── Summary / Last-read ───────────────────────────────────────────────────────

@app.route('/groups/last_read', methods=['POST'])
@jwt_required()
def set_group_last_read():
    username = get_jwt_identity()
    data = request.get_json() or {}
    group_id = data.get('group_id')
    session = Session()
    try:
        existing = session.query(GroupLastRead).filter_by(group_id=group_id, username=username).first()
        now = datetime.utcnow()
        if existing:
            existing.last_read_at = now
        else:
            session.add(GroupLastRead(group_id=group_id, username=username, last_read_at=now))
        session.commit()
        return jsonify({'message': 'Last read updated'}), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Set group last read error: {e}")
        return jsonify({'message': 'Failed to update last read'}), 500
    finally:
        session.close()


@app.route('/groups/summary', methods=['GET'])
@jwt_required()
def get_groups_summary():
    username = get_jwt_identity()
    session = Session()
    try:
        member_ids = {m.group_id for m in session.query(GroupMembership).filter_by(username=username).all()}
        last_reads = {
            lr.group_id: lr.last_read_at
            for lr in session.query(GroupLastRead).filter_by(username=username).all()
        }
        result = []
        for group_id in member_ids:
            grp = session.query(Group).filter_by(id=group_id).first()
            if not grp:
                continue
            last_msg = session.query(GroupMessage).filter_by(group_id=group_id).order_by(
                GroupMessage.timestamp.desc()).first()
            last_msg_at = last_msg.timestamp.isoformat() if last_msg else None
            my_last_read = last_reads.get(group_id)
            unread = 0
            try:
                if last_msg and (my_last_read is None or last_msg.timestamp > my_last_read):
                    unread = session.query(GroupMessage).filter(
                        GroupMessage.group_id == group_id,
                        GroupMessage.timestamp > (my_last_read or datetime.min),
                    ).count()
            except Exception:
                unread = 0
            result.append({
                'id': grp.id, 'name': grp.name, 'creator': grp.creator,
                'is_public': grp.is_public, 'encryption_mode': grp.encryption_mode,
                'is_member': True,
                'last_message_at': last_msg_at,
                'my_last_read_at': my_last_read.isoformat() if my_last_read else None,
                'unread_count': unread,
            })
        return jsonify(result), 200
    except Exception as e:
        logger.error(f"Get groups summary error: {e}")
        return jsonify({'message': 'Failed to get groups summary'}), 500
    finally:
        session.close()
