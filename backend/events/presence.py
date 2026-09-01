"""Presence events: typing indicators and the online-users list."""

from flask_socketio import emit

from ..extensions import socketio, logger, Session
from ..models import User
from ..state import get_ws_username


@socketio.on('typing_start')
def handle_typing_start(data):
    """Handle typing indicator start"""
    try:
        username = get_ws_username()
        if not username:
            return

        typing_to = data.get('typing_to')
        if not typing_to:
            return

        # Update database
        session = Session()
        user = session.query(User).filter_by(username=username).first()
        if user:
            user.is_typing = True
            user.typing_to = typing_to
            session.commit()
        session.close()

        # Notify the recipient
        emit('user_typing', {
            'username': username,
            'typing_to': typing_to,
            'is_typing': True
        }, room=f"user_{typing_to}")

    except Exception as e:
        logger.error(f"Error handling typing start: {e}")


@socketio.on('typing_stop')
def handle_typing_stop(data):
    """Handle typing indicator stop"""
    try:
        username = get_ws_username()
        if not username:
            return

        typing_to = data.get('typing_to')

        # Update database
        session = Session()
        user = session.query(User).filter_by(username=username).first()
        if user:
            user.is_typing = False
            user.typing_to = None
            session.commit()
        session.close()

        # Notify the recipient
        if typing_to:
            emit('user_typing', {
                'username': username,
                'typing_to': typing_to,
                'is_typing': False
            }, room=f"user_{typing_to}")

    except Exception as e:
        logger.error(f"Error handling typing stop: {e}")


@socketio.on('get_online_users')
def handle_get_online_users(data=None):
    """Get list of online users"""
    try:
        session = Session()
        online_users = session.query(User).filter_by(is_online=True).all()

        users_data = []
        for user in online_users:
            users_data.append({
                'username': user.username,
                'last_seen': user.last_seen.isoformat() if user.last_seen else None,
                'is_typing': user.is_typing,
                'typing_to': user.typing_to
            })

        session.close()

        emit('online_users', {'users': users_data})

    except Exception as e:
        logger.error(f"Error getting online users: {e}")
        emit('error', {'message': 'Failed to get online users'})
