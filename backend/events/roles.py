"""Group role management: create, update, delete roles; assign, kick, ban members."""

import json

from flask_socketio import emit

from ..extensions import socketio, logger, Session
from ..models import GroupRole, GroupMembership, GroupBan, Group
from ..state import get_ws_username, connected_users
from ..utils.permissions import (
    has_permission, get_member_position,
    parse_permissions, ALL_PERMISSIONS,
    DEFAULT_MEMBER_PERMISSIONS, OWNER_PERMISSIONS,
    create_system_roles,
)


def _emit_roles_updated(group_id: int, session):
    """Broadcast updated roles list to all group members."""
    roles = session.query(GroupRole).filter_by(group_id=group_id).order_by(GroupRole.position.desc()).all()
    roles_data = [_role_dict(r) for r in roles]
    from flask_socketio import emit as _emit
    _emit('group_roles_updated', {'group_id': group_id, 'roles': roles_data},
          room=f"group_{group_id}")


def _role_dict(role: GroupRole) -> dict:
    return {
        'id': role.id,
        'group_id': role.group_id,
        'name': role.name,
        'color': role.color,
        'permissions': parse_permissions(role.permissions_json),
        'position': role.position,
        'is_system': role.is_system,
    }


def _ensure_system_roles(session, group_id: int):
    """Make sure owner/member roles exist (for legacy groups)."""
    has_owner = session.query(GroupRole).filter_by(group_id=group_id, name='owner', is_system=True).first()
    if not has_owner:
        create_system_roles(session, group_id)
        session.flush()


# ─── Get roles ────────────────────────────────────────────────────────────────

@socketio.on('get_group_roles')
def handle_get_group_roles(data):
    username = get_ws_username()
    if not username:
        emit('error', {'message': 'Authentication required'}); return

    group_id = (data or {}).get('group_id')
    if not group_id:
        emit('error', {'message': 'group_id required'}); return

    session = Session()
    try:
        grp = session.query(Group).filter_by(id=group_id).first()
        if not grp:
            emit('error', {'message': 'Group not found'}); return

        is_member = session.query(GroupMembership).filter_by(
            group_id=group_id, username=username).first() is not None
        if not grp.is_public and not is_member:
            emit('error', {'message': 'Not a member'}); return

        _ensure_system_roles(session, group_id)
        roles = session.query(GroupRole).filter_by(group_id=group_id).order_by(GroupRole.position.desc()).all()
        emit('group_roles_data', {'group_id': group_id, 'roles': [_role_dict(r) for r in roles]})
    except Exception as e:
        logger.error(f"get_group_roles error: {e}")
        emit('error', {'message': 'Failed to get roles'})
    finally:
        session.close()


# ─── Create role ──────────────────────────────────────────────────────────────

@socketio.on('create_group_role')
def handle_create_group_role(data):
    username = get_ws_username()
    if not username:
        emit('error', {'message': 'Authentication required'}); return

    group_id = (data or {}).get('group_id')
    name = ((data or {}).get('name') or '').strip()
    color = (data or {}).get('color', '#8B5CF6')
    permissions = (data or {}).get('permissions', DEFAULT_MEMBER_PERMISSIONS)
    position = int((data or {}).get('position', 1))

    if not group_id or not name:
        emit('error', {'message': 'group_id and name required'}); return
    if len(name) > 50:
        emit('error', {'message': 'Role name max 50 chars'}); return

    session = Session()
    try:
        if not has_permission(session, group_id, username, 'manage_roles'):
            emit('error', {'message': 'No permission to manage roles'}); return

        my_position = get_member_position(session, group_id, username)
        # Can't create a role higher than your own position
        clamped_position = min(position, my_position - 1)

        # Validate permissions dict
        clean_perms = {k: bool(v) for k, v in permissions.items() if k in ALL_PERMISSIONS}

        role = GroupRole(
            group_id=group_id,
            name=name,
            color=color,
            permissions_json=json.dumps(clean_perms),
            position=max(1, clamped_position),
            is_system=False,
        )
        session.add(role)
        session.commit()

        emit('group_role_created', {'group_id': group_id, 'role': _role_dict(role)})
        _emit_roles_updated(group_id, session)
        logger.info(f"{username} created role '{name}' in group {group_id}")
    except Exception as e:
        session.rollback()
        logger.error(f"create_group_role error: {e}")
        emit('error', {'message': 'Failed to create role'})
    finally:
        session.close()


# ─── Update role ──────────────────────────────────────────────────────────────

@socketio.on('update_group_role')
def handle_update_group_role(data):
    username = get_ws_username()
    if not username:
        emit('error', {'message': 'Authentication required'}); return

    role_id = (data or {}).get('role_id')
    if not role_id:
        emit('error', {'message': 'role_id required'}); return

    session = Session()
    try:
        role = session.query(GroupRole).filter_by(id=role_id).first()
        if not role:
            emit('error', {'message': 'Role not found'}); return

        if not has_permission(session, role.group_id, username, 'manage_roles'):
            emit('error', {'message': 'No permission to manage roles'}); return

        my_position = get_member_position(session, role.group_id, username)
        if role.position >= my_position:
            emit('error', {'message': 'Cannot edit a role equal to or above yours'}); return

        if 'name' in data and not role.is_system:
            role.name = data['name'].strip()[:50]
        if 'color' in data:
            role.color = data['color']
        if 'permissions' in data and not (role.is_system and role.name == 'owner'):
            clean_perms = {k: bool(v) for k, v in data['permissions'].items() if k in ALL_PERMISSIONS}
            role.permissions_json = json.dumps(clean_perms)
        if 'position' in data and not role.is_system:
            role.position = max(1, min(int(data['position']), my_position - 1))

        session.commit()
        emit('group_role_updated', {'group_id': role.group_id, 'role': _role_dict(role)})
        _emit_roles_updated(role.group_id, session)
    except Exception as e:
        session.rollback()
        logger.error(f"update_group_role error: {e}")
        emit('error', {'message': 'Failed to update role'})
    finally:
        session.close()


# ─── Delete role ──────────────────────────────────────────────────────────────

@socketio.on('delete_group_role')
def handle_delete_group_role(data):
    username = get_ws_username()
    if not username:
        emit('error', {'message': 'Authentication required'}); return

    role_id = (data or {}).get('role_id')
    if not role_id:
        emit('error', {'message': 'role_id required'}); return

    session = Session()
    try:
        role = session.query(GroupRole).filter_by(id=role_id).first()
        if not role:
            emit('error', {'message': 'Role not found'}); return
        if role.is_system:
            emit('error', {'message': 'Cannot delete system roles'}); return

        if not has_permission(session, role.group_id, username, 'manage_roles'):
            emit('error', {'message': 'No permission to manage roles'}); return

        my_position = get_member_position(session, role.group_id, username)
        if role.position >= my_position:
            emit('error', {'message': 'Cannot delete a role equal to or above yours'}); return

        group_id = role.group_id
        # Reset members with this role to default (member role)
        member_role = session.query(GroupRole).filter_by(
            group_id=group_id, name='member', is_system=True).first()
        session.query(GroupMembership).filter_by(
            group_id=group_id, role_id=role_id).update(
            {'role_id': member_role.id if member_role else None})

        session.delete(role)
        session.commit()

        emit('group_role_deleted', {'group_id': group_id, 'role_id': role_id})
        _emit_roles_updated(group_id, session)
    except Exception as e:
        session.rollback()
        logger.error(f"delete_group_role error: {e}")
        emit('error', {'message': 'Failed to delete role'})
    finally:
        session.close()


# ─── Assign role to member ────────────────────────────────────────────────────

@socketio.on('assign_group_role')
def handle_assign_group_role(data):
    username = get_ws_username()
    if not username:
        emit('error', {'message': 'Authentication required'}); return

    group_id = (data or {}).get('group_id')
    target_username = (data or {}).get('target_username')
    role_id = (data or {}).get('role_id')  # None = reset to default member role

    if not group_id or not target_username:
        emit('error', {'message': 'group_id and target_username required'}); return

    session = Session()
    try:
        if not has_permission(session, group_id, username, 'manage_roles'):
            emit('error', {'message': 'No permission to manage roles'}); return

        my_position = get_member_position(session, group_id, username)
        target_position = get_member_position(session, group_id, target_username)

        if target_position >= my_position:
            emit('error', {'message': 'Cannot change role of an equal or higher member'}); return

        if role_id:
            role = session.query(GroupRole).filter_by(id=role_id, group_id=group_id).first()
            if not role:
                emit('error', {'message': 'Role not found'}); return
            if role.position >= my_position:
                emit('error', {'message': 'Cannot assign a role equal to or above yours'}); return

        membership = session.query(GroupMembership).filter_by(
            group_id=group_id, username=target_username).first()
        if not membership:
            emit('error', {'message': 'Target is not a member'}); return

        if role_id is None:
            member_role = session.query(GroupRole).filter_by(
                group_id=group_id, name='member', is_system=True).first()
            membership.role_id = member_role.id if member_role else None
        else:
            membership.role_id = role_id

        session.commit()

        new_role = session.query(GroupRole).filter_by(id=membership.role_id).first() if membership.role_id else None
        emit('group_role_assigned', {
            'group_id': group_id,
            'username': target_username,
            'role': _role_dict(new_role) if new_role else None,
        }, room=f"group_{group_id}")
        logger.info(f"{username} assigned role to {target_username} in group {group_id}")
    except Exception as e:
        session.rollback()
        logger.error(f"assign_group_role error: {e}")
        emit('error', {'message': 'Failed to assign role'})
    finally:
        session.close()


# ─── Kick member ──────────────────────────────────────────────────────────────

@socketio.on('kick_group_member')
def handle_kick_group_member(data):
    username = get_ws_username()
    if not username:
        emit('error', {'message': 'Authentication required'}); return

    group_id = (data or {}).get('group_id')
    target_username = (data or {}).get('target_username')

    if not group_id or not target_username:
        emit('error', {'message': 'group_id and target_username required'}); return

    session = Session()
    try:
        if not has_permission(session, group_id, username, 'kick_members'):
            emit('error', {'message': 'No permission to kick members'}); return

        my_position = get_member_position(session, group_id, username)
        target_position = get_member_position(session, group_id, target_username)
        if target_position >= my_position:
            emit('error', {'message': 'Cannot kick an equal or higher member'}); return

        membership = session.query(GroupMembership).filter_by(
            group_id=group_id, username=target_username).first()
        if not membership:
            emit('error', {'message': 'User is not a member'}); return

        session.delete(membership)
        session.commit()

        emit('group_member_kicked', {
            'group_id': group_id,
            'username': target_username,
            'kicked_by': username,
        }, room=f"group_{group_id}")

        # Notify kicked user
        target_sid = connected_users.get(target_username)
        if target_sid:
            socketio.emit('you_were_kicked', {'group_id': group_id}, room=target_sid)

        logger.info(f"{username} kicked {target_username} from group {group_id}")
    except Exception as e:
        session.rollback()
        logger.error(f"kick_group_member error: {e}")
        emit('error', {'message': 'Failed to kick member'})
    finally:
        session.close()


# ─── Ban member ───────────────────────────────────────────────────────────────

@socketio.on('ban_group_member')
def handle_ban_group_member(data):
    username = get_ws_username()
    if not username:
        emit('error', {'message': 'Authentication required'}); return

    group_id = (data or {}).get('group_id')
    target_username = (data or {}).get('target_username')
    reason = (data or {}).get('reason', '')

    if not group_id or not target_username:
        emit('error', {'message': 'group_id and target_username required'}); return

    session = Session()
    try:
        if not has_permission(session, group_id, username, 'ban_members'):
            emit('error', {'message': 'No permission to ban members'}); return

        my_position = get_member_position(session, group_id, username)
        target_position = get_member_position(session, group_id, target_username)
        if target_position >= my_position:
            emit('error', {'message': 'Cannot ban an equal or higher member'}); return

        # Remove membership
        membership = session.query(GroupMembership).filter_by(
            group_id=group_id, username=target_username).first()
        if membership:
            session.delete(membership)

        # Add ban record (skip if already banned)
        existing_ban = session.query(GroupBan).filter_by(
            group_id=group_id, username=target_username).first()
        if not existing_ban:
            session.add(GroupBan(
                group_id=group_id,
                username=target_username,
                banned_by=username,
                reason=reason,
            ))

        session.commit()

        emit('group_member_banned', {
            'group_id': group_id,
            'username': target_username,
            'banned_by': username,
            'reason': reason,
        }, room=f"group_{group_id}")

        target_sid = connected_users.get(target_username)
        if target_sid:
            socketio.emit('you_were_banned', {'group_id': group_id, 'reason': reason}, room=target_sid)

        logger.info(f"{username} banned {target_username} from group {group_id}")
    except Exception as e:
        session.rollback()
        logger.error(f"ban_group_member error: {e}")
        emit('error', {'message': 'Failed to ban member'})
    finally:
        session.close()


# ─── Unban member ─────────────────────────────────────────────────────────────

@socketio.on('unban_group_member')
def handle_unban_group_member(data):
    username = get_ws_username()
    if not username:
        emit('error', {'message': 'Authentication required'}); return

    group_id = (data or {}).get('group_id')
    target_username = (data or {}).get('target_username')

    session = Session()
    try:
        if not has_permission(session, group_id, username, 'ban_members'):
            emit('error', {'message': 'No permission'}); return

        ban = session.query(GroupBan).filter_by(
            group_id=group_id, username=target_username).first()
        if ban:
            session.delete(ban)
            session.commit()

        emit('group_member_unbanned', {'group_id': group_id, 'username': target_username},
             room=f"group_{group_id}")
    except Exception as e:
        session.rollback()
        logger.error(f"unban_group_member error: {e}")
        emit('error', {'message': 'Failed to unban'})
    finally:
        session.close()


# ─── Get members with roles ───────────────────────────────────────────────────

@socketio.on('get_group_members_with_roles')
def handle_get_group_members_with_roles(data):
    username = get_ws_username()
    if not username:
        emit('error', {'message': 'Authentication required'}); return

    group_id = (data or {}).get('group_id')
    if not group_id:
        emit('error', {'message': 'group_id required'}); return

    session = Session()
    try:
        grp = session.query(Group).filter_by(id=group_id).first()
        if not grp:
            emit('error', {'message': 'Group not found'}); return

        is_member = session.query(GroupMembership).filter_by(
            group_id=group_id, username=username).first() is not None
        if not grp.is_public and not is_member:
            emit('error', {'message': 'Not a member'}); return

        _ensure_system_roles(session, group_id)

        memberships = session.query(GroupMembership).filter_by(group_id=group_id).all()
        roles_map = {
            r.id: _role_dict(r)
            for r in session.query(GroupRole).filter_by(group_id=group_id).all()
        }

        members_data = []
        for m in memberships:
            role_data = roles_map.get(m.role_id) if m.role_id else None
            members_data.append({
                'username': m.username,
                'role': role_data,
                'joined_at': m.joined_at.isoformat(),
            })

        bans = session.query(GroupBan).filter_by(group_id=group_id).all()
        bans_data = [{'username': b.username, 'banned_by': b.banned_by, 'reason': b.reason} for b in bans]

        emit('group_members_with_roles', {
            'group_id': group_id,
            'members': members_data,
            'bans': bans_data,
        })
    except Exception as e:
        logger.error(f"get_group_members_with_roles error: {e}")
        emit('error', {'message': 'Failed to get members'})
    finally:
        session.close()
