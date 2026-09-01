"""Friendship events: send/respond/list friend requests and list friends."""

from datetime import datetime, timezone

from flask_socketio import emit

from ..extensions import socketio, logger, Session
from ..models import User, FriendRequest, Friendship
from ..state import get_ws_username


@socketio.on('send_friend_request')
def handle_send_friend_request(data):
    """Send friend request"""
    try:
        sender = get_ws_username()
        if not sender:
            emit('error', {'message': 'Authentication required'})
            return

        to_user = (data.get('to_user') or '').strip()
        if not to_user:
            emit('error', {'message': 'Missing to_user'})
            return
        if to_user == sender:
            emit('error', {'message': 'Cannot send friend request to yourself'})
            return
        logger.info(f"Friend request: {sender} -> {to_user}")

        session = Session()

        # Check if user exists
        target_user = session.query(User).filter_by(username=to_user).first()
        if not target_user:
            session.close()
            emit('error', {'message': 'User not found'})
            return

        # Check if already friends
        existing_friendship = session.query(Friendship).filter(
            ((Friendship.user1 == sender) & (Friendship.user2 == to_user)) |
            ((Friendship.user1 == to_user) & (Friendship.user2 == sender))
        ).first()

        if existing_friendship:
            session.close()
            emit('error', {'message': 'Already friends'})
            return

        # Check if request already exists
        existing_request = session.query(FriendRequest).filter_by(
            from_user=sender,
            to_user=to_user,
            status='pending'
        ).first()

        if existing_request:
            session.close()
            emit('error', {'message': 'Friend request already sent'})
            return

        # Create friend request
        friend_request = FriendRequest(
            from_user=sender,
            to_user=to_user,
            status='pending'
        )
        session.add(friend_request)
        session.commit()

        request_data = {
            'id': friend_request.id,
            'from_user': sender,
            'to_user': to_user,
            'status': 'pending',
            'created_at': friend_request.created_at.isoformat()
        }

        session.close()

        # Notify sender
        emit('friend_request_sent', request_data)

        # Notify recipient if online
        emit('friend_request_received', request_data, room=f"user_{to_user}")

        logger.info(f"Friend request sent from {sender} to {to_user}")

    except Exception as e:
        logger.error(f"Error sending friend request: {e}")
        emit('error', {'message': 'Failed to send friend request'})


@socketio.on('respond_friend_request')
def handle_respond_friend_request(data):
    """Respond to friend request (accept/reject)"""
    try:
        username = get_ws_username()
        if not username:
            emit('error', {'message': 'Authentication required'})
            return

        request_id = data.get('request_id')
        action = data.get('action')  # 'accept' or 'reject'

        if not all([request_id, action]):
            emit('error', {'message': 'Missing required fields'})
            return

        if action not in ['accept', 'reject']:
            emit('error', {'message': 'Invalid action'})
            return

        session = Session()

        # Get friend request
        friend_request = session.query(FriendRequest).filter_by(
            id=request_id,
            to_user=username,
            status='pending'
        ).first()

        if not friend_request:
            session.close()
            emit('error', {'message': 'Friend request not found'})
            return

        # Update request status
        friend_request.status = 'accepted' if action == 'accept' else 'rejected'
        friend_request.responded_at = datetime.now(timezone.utc)

        # If accepted, create friendship
        if action == 'accept':
            friendship = Friendship(
                user1=friend_request.from_user,
                user2=username
            )
            session.add(friendship)

        session.commit()

        response_data = {
            'id': friend_request.id,
            'from_user': friend_request.from_user,
            'to_user': username,
            'status': friend_request.status,
            'action': action
        }

        session.close()

        # Notify both users
        emit('friend_request_responded', response_data)
        emit('friend_request_response', response_data, room=f"user_{friend_request.from_user}")

        # If accepted, send updated friends list to both users
        if action == 'accept':
            # Update friends list for both users
            for updated_user in [username, friend_request.from_user]:
                room = f"user_{updated_user}"
                # Get fresh friends list for this user
                session_new = Session()
                friendships = session_new.query(Friendship).filter(
                    (Friendship.user1 == updated_user) | (Friendship.user2 == updated_user)
                ).all()

                friends_list = []
                for friendship in friendships:
                    friend_username = friendship.user2 if friendship.user1 == updated_user else friendship.user1
                    friend_user = session_new.query(User).filter_by(username=friend_username).first()
                    if friend_user:
                        friends_list.append({
                            'username': friend_username,
                            'public_key': friend_user.public_key,
                            'is_online': friend_user.is_online,
                            'last_seen': (friend_user.last_seen.replace(tzinfo=timezone.utc)).isoformat().replace('+00:00', 'Z') if friend_user.last_seen else None,
                            'bio': friend_user.bio
                        })

                session_new.close()
                emit('friends_data', {'friends': friends_list}, room=room)

        logger.info(f"Friend request {request_id} {action}ed by {username}")

    except Exception as e:
        logger.error(f"Error responding to friend request: {e}")
        emit('error', {'message': 'Failed to respond to friend request'})


@socketio.on('get_friend_requests')
def handle_get_friend_requests(data=None):
    """Get pending friend requests for current user"""
    try:
        username = get_ws_username()
        if not username:
            emit('error', {'message': 'Authentication required'})
            return

        session = Session()

        # Get incoming requests
        incoming_requests = session.query(FriendRequest).filter_by(
            to_user=username,
            status='pending'
        ).all()

        # Get outgoing requests
        outgoing_requests = session.query(FriendRequest).filter_by(
            from_user=username,
            status='pending'
        ).all()

        incoming_data = []
        for req in incoming_requests:
            incoming_data.append({
                'id': req.id,
                'from_user': req.from_user,
                'to_user': req.to_user,
                'status': req.status,
                'created_at': req.created_at.isoformat()
            })

        outgoing_data = []
        for req in outgoing_requests:
            outgoing_data.append({
                'id': req.id,
                'from_user': req.from_user,
                'to_user': req.to_user,
                'status': req.status,
                'created_at': req.created_at.isoformat()
            })

        session.close()

        emit('friend_requests_data', {
            'incoming': incoming_data,
            'outgoing': outgoing_data
        })

    except Exception as e:
        logger.error(f"Error getting friend requests: {e}")
        emit('error', {'message': 'Failed to get friend requests'})


@socketio.on('get_friends')
def handle_get_friends(data=None):
    """Get list of friends for current user"""
    try:
        username = get_ws_username()
        if not username:
            emit('error', {'message': 'Authentication required'})
            return

        session = Session()

        # Get friendships
        friendships = session.query(Friendship).filter(
            (Friendship.user1 == username) | (Friendship.user2 == username)
        ).all()

        friends_list = []
        for friendship in friendships:
            friend_username = friendship.user2 if friendship.user1 == username else friendship.user1

            # Get friend's info
            friend_user = session.query(User).filter_by(username=friend_username).first()
            if friend_user:
                friends_list.append({
                    'username': friend_username,
                    'public_key': friend_user.public_key,
                    'is_online': friend_user.is_online,
                    'last_seen': (friend_user.last_seen.replace(tzinfo=timezone.utc)).isoformat().replace('+00:00', 'Z') if friend_user.last_seen else None,
                    'bio': friend_user.bio
                })

        session.close()

        emit('friends_data', {'friends': friends_list})

    except Exception as e:
        logger.error(f"Error getting friends: {e}")
        emit('error', {'message': 'Failed to get friends'})
