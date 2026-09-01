"""User lookup events: public key, profile, and the discoverable-users list."""

from datetime import timezone

from flask_socketio import emit

from ..extensions import socketio, logger, Session
from ..models import User, Friendship, FriendRequest
from ..state import get_ws_username


@socketio.on('get_user_public_key')
def handle_get_user_public_key(data):
    """Get user's public key"""
    try:
        requester = get_ws_username()
        if not requester:
            emit('error', {'message': 'Authentication required'})
            return

        target_username = data.get('username')
        if not target_username:
            emit('error', {'message': 'Username required'})
            return

        session = Session()
        user = session.query(User).filter_by(username=target_username).first()

        if not user:
            session.close()
            emit('error', {'message': 'User not found'})
            return

        user_data = {
            'username': user.username,
            'public_key': user.public_key,
            'is_online': user.is_online,
            'last_seen': (user.last_seen.replace(tzinfo=timezone.utc)).isoformat().replace('+00:00', 'Z') if user.last_seen else None,
            'bio': user.bio
        }

        session.close()

        emit('user_public_key', user_data)

    except Exception as e:
        logger.error(f"Error getting user public key: {e}")
        emit('error', {'message': 'Failed to get user public key'})


@socketio.on('get_user_profile')
def handle_get_user_profile(data):
    """Get user profile information"""
    try:
        username = get_ws_username()
        if not username:
            emit('error', {'message': 'Authentication required'})
            return

        target_username = data.get('username')
        if not target_username:
            emit('error', {'message': 'Username required'})
            return

        session = Session()
        user = session.query(User).filter_by(username=target_username).first()

        if not user:
            session.close()
            emit('error', {'message': 'User not found'})
            return

        # Return profile data
        profile_data = {
            'username': user.username,
            'public_key': user.public_key,
            'bio': user.bio,
            'created_at': user.created_at.isoformat(),
            'last_seen': user.last_seen.isoformat() if user.last_seen else None,
            'is_online': user.is_online
        }

        session.close()
        emit('user_profile_data', profile_data)

        logger.info(f"Profile data sent for user {target_username}")

    except Exception as e:
        logger.error(f"Error getting user profile: {e}")
        emit('error', {'message': 'Failed to get user profile'})


@socketio.on('get_all_users')
def handle_get_all_users(data=None):
    """Get list of all users (for finding people to add as friends)"""
    try:
        requester = get_ws_username()
        if not requester:
            emit('error', {'message': 'Authentication required'})
            return

        session = Session()

        # Get all users except the requester
        users = session.query(User).filter(User.username != requester).all()

        # Get existing friendships to filter out already connected users
        friendships = session.query(Friendship).filter(
            (Friendship.user1 == requester) | (Friendship.user2 == requester)
        ).all()

        friend_usernames = set()
        for friendship in friendships:
            friend_usernames.add(friendship.user1 if friendship.user2 == requester else friendship.user2)

        # Get pending friend requests to filter them out too
        pending_requests = session.query(FriendRequest).filter(
            ((FriendRequest.from_user == requester) | (FriendRequest.to_user == requester)) &
            (FriendRequest.status == 'pending')
        ).all()

        pending_usernames = set()
        for req in pending_requests:
            pending_usernames.add(req.from_user if req.to_user == requester else req.to_user)

        users_data = []
        for user in users:
            # Skip friends and pending requests
            if user.username in friend_usernames or user.username in pending_usernames:
                continue

            users_data.append({
                'username': user.username,
                'public_key': user.public_key,
                'is_online': user.is_online,
                'last_seen': user.last_seen.isoformat() if user.last_seen else None,
                'bio': user.bio,
                'created_at': user.created_at.isoformat()
            })

        session.close()

        emit('all_users_data', {'users': users_data})

    except Exception as e:
        logger.error(f"Error getting all users: {e}")
        emit('error', {'message': 'Failed to get users'})
