"""Permission definitions and helpers for group roles."""

import json

ALL_PERMISSIONS = {
    'send_messages':          'Отправлять сообщения',
    'pin_messages':           'Закреплять сообщения',
    'delete_others_messages': 'Удалять сообщения участников',
    'invite_members':         'Приглашать участников',
    'kick_members':           'Удалять участников',
    'ban_members':            'Банить участников',
    'manage_roles':           'Управлять ролями',
    'manage_group':           'Редактировать группу',
    'view_members':           'Видеть список участников',
    'view_message_history':   'Видеть историю сообщений',
}

OWNER_PERMISSIONS = {k: True for k in ALL_PERMISSIONS}

DEFAULT_MEMBER_PERMISSIONS = {
    'send_messages':          True,
    'pin_messages':           False,
    'delete_others_messages': False,
    'invite_members':         False,
    'kick_members':           False,
    'ban_members':            False,
    'manage_roles':           False,
    'manage_group':           False,
    'view_members':           True,
    'view_message_history':   True,
}


def parse_permissions(permissions_json: str) -> dict:
    try:
        return json.loads(permissions_json or '{}')
    except Exception:
        return {}


def has_permission(session, group_id: int, username: str, permission: str) -> bool:
    """Return True if username has the given permission in the group."""
    from ..models import GroupMembership, GroupRole

    membership = session.query(GroupMembership).filter_by(
        group_id=group_id, username=username
    ).first()
    if not membership:
        return False

    if membership.role_id is None:
        # No role assigned → default member perms
        return DEFAULT_MEMBER_PERMISSIONS.get(permission, False)

    role = session.query(GroupRole).filter_by(id=membership.role_id).first()
    if not role:
        return DEFAULT_MEMBER_PERMISSIONS.get(permission, False)

    # Owner system role always has all permissions
    if role.name == 'owner' and role.is_system:
        return True

    perms = parse_permissions(role.permissions_json)
    return perms.get(permission, False)


def get_member_role(session, group_id: int, username: str):
    """Return the GroupRole object for a member, or None."""
    from ..models import GroupMembership, GroupRole

    membership = session.query(GroupMembership).filter_by(
        group_id=group_id, username=username
    ).first()
    if not membership or not membership.role_id:
        return None
    return session.query(GroupRole).filter_by(id=membership.role_id).first()


def get_member_position(session, group_id: int, username: str) -> int:
    """Return role position for hierarchy checks. Higher = more powerful."""
    role = get_member_role(session, group_id, username)
    return role.position if role else 0


def create_system_roles(session, group_id: int) -> tuple:
    """Create owner and member system roles. Returns (owner_role, member_role)."""
    from ..models import GroupRole

    owner_role = GroupRole(
        group_id=group_id,
        name='owner',
        color='#FFD700',
        permissions_json=json.dumps(OWNER_PERMISSIONS),
        position=1000,
        is_system=True,
    )
    member_role = GroupRole(
        group_id=group_id,
        name='member',
        color='#8B5CF6',
        permissions_json=json.dumps(DEFAULT_MEMBER_PERMISSIONS),
        position=0,
        is_system=True,
    )
    session.add(owner_role)
    session.add(member_role)
    session.flush()
    return owner_role, member_role
