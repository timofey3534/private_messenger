"""In-memory registry of live SocketIO connections.

These dicts are process-local and intentionally not persisted: they map online
usernames to their current SID and joined rooms for the lifetime of a connection.
"""

from flask import request

connected_users = {}  # {username: sid}
user_rooms = {}       # {username: [room1, room2, ...]}


def get_ws_username():
    """Resolve the authenticated username for the current SocketIO request.

    Returns ``None`` if the SID isn't registered (i.e. the client never
    completed ``authenticate``/``login``).
    """
    for user, sid in connected_users.items():
        if sid == request.sid:
            return user
    return None
