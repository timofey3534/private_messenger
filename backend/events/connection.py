"""Connection lifecycle and auth events: connect, login, register, authenticate, disconnect."""

from datetime import datetime, timedelta, timezone

from flask import request
from flask_socketio import emit, join_room
from flask_jwt_extended import create_access_token, decode_token

from ..extensions import socketio, logger, Session
from ..models import User
from ..state import connected_users, user_rooms
from ..utils.auth import hash_password, verify_password


@socketio.on('connect')
def handle_connect(auth):
    """Handle client connection"""
    logger.info(f"Client connected: {request.sid}")
    emit('connection_established', {'status': 'connected', 'sid': request.sid})


@socketio.on('login')
def handle_login(data):
    """Login user with username and password"""
    session = Session()
    try:
        username = data.get('username')
        password = data.get('password')

        if not all([username, password]):
            emit('login_response', {'success': False, 'message': 'Username and password are required'})
            return

        user = session.query(User).filter_by(username=username).first()
        if not user:
            emit('login_response', {'success': False, 'message': 'Invalid username or password'})
            return

        is_valid, needs_upgrade = verify_password(user.password_hash, password)
        if not is_valid:
            emit('login_response', {'success': False, 'message': 'Invalid username or password'})
            return

        if needs_upgrade:
            logger.info(f"Upgrading password hash for user {username} to bcrypt (WS)")
            user.password_hash = hash_password(password)

        # Prepare user data before commit
        user_public_key = user.public_key
        user_bio = user.bio

        # Create JWT token
        token = create_access_token(
            identity=username,
            expires_delta=timedelta(days=30)
        )

        # Update user online status
        user.is_online = True
        user.last_seen = datetime.now(timezone.utc)
        session.commit()

        # Respond to client
        emit('login_response', {
            'success': True,
            'token': token,
            'user': {
                'username': username,
                'public_key': user_public_key,
                'bio': user_bio
            }
        })

        # Broadcast user online status to all users
        emit('user_online', {'username': username}, broadcast=True)

        logger.info(f"User {username} logged in via WebSocket")

    except Exception as e:
        session.rollback()
        logger.error(f"Error during WebSocket login: {e}")
        emit('login_response', {'success': False, 'message': 'Login failed'})
    finally:
        session.close()


@socketio.on('register')
def handle_register(data):
    """Register new user with username, password and public key"""
    try:
        username = data.get('username')
        password = data.get('password')
        public_key = data.get('public_key')

        if not all([username, password, public_key]):
            emit('register_response', {'success': False, 'message': 'Username, password and public key are required'})
            return

        if not (3 <= len(username) <= 32) or not username.replace('_', '').replace('-', '').isalnum():
            emit('register_response', {'success': False, 'message': 'Username must be 3–32 characters (letters, digits, _ -)'})
            return

        if len(password) < 8:
            emit('register_response', {'success': False, 'message': 'Password must be at least 8 characters'})
            return

        session = Session()
        try:
            # Check if user already exists
            existing_user = session.query(User).filter_by(username=username).first()
            if existing_user:
                emit('register_response', {'success': False, 'message': 'Username already exists'})
                return

            # Hash password — unified bcrypt
            password_hash = hash_password(password)

            # Create new user
            user = User(
                username=username,
                password_hash=password_hash,
                public_key=public_key,
                created_at=datetime.now(timezone.utc),
                last_seen=datetime.now(timezone.utc),
                is_online=False
            )

            session.add(user)
            session.commit()
        finally:
            session.close()

        emit('register_response', {
            'success': True,
            'message': 'User registered successfully',
            'user': {
                'username': username,
                'public_key': public_key
            }
        })

        logger.info(f"User {username} registered via WebSocket")

    except Exception as e:
        logger.error(f"Error during WebSocket registration: {e}")
        emit('register_response', {'success': False, 'message': 'Registration failed'})


@socketio.on('authenticate')
def handle_authenticate(data):
    """Authenticate user and join their rooms"""
    try:
        logger.info(f"Authenticate event received: {data}")
        token = data.get('token')
        if not token:
            logger.error("No token provided")
            emit('auth_error', {'message': 'Token required'})
            return

        logger.info(f"Verifying token: {token[:20]}...")

        # Verify JWT token (simplified for WebSocket)
        try:
            decoded_token = decode_token(token)
            username = decoded_token['sub']
            logger.info(f"Token decoded successfully for user: {username}")
        except Exception as e:
            logger.error(f"Token verification failed: {e}")
            emit('error', {'message': 'Invalid or expired token'})
            return

        # Update user online status
        session = Session()
        try:
            user = session.query(User).filter_by(username=username).first()
            if user:
                user.is_online = True
                user.last_seen = datetime.now(timezone.utc)
                session.commit()

                # Broadcast user online status to all users
                emit('user_online', {'username': username}, broadcast=True)
        finally:
            session.close()

        # Store connection
        connected_users[username] = request.sid
        user_rooms[username] = []

        # Join user's personal room for direct messages
        join_room(f"user_{username}")
        user_rooms[username].append(f"user_{username}")

        logger.info(f"User {username} authenticated and joined personal room")

        emit('authenticated', {
            'username': username,
            'message': 'Successfully authenticated'
        })

    except Exception as e:
        logger.error(f"Authentication error: {e}")
        emit('auth_error', {'message': 'Authentication failed'})


@socketio.on('disconnect')
def handle_disconnect():
    """Handle client disconnection"""
    logger.info(f"Client disconnected: {request.sid}")

    # Find and remove user from connected users
    username = None
    for user, sid in connected_users.items():
        if sid == request.sid:
            username = user
            break

    if username:
        # Update user offline status
        session = Session()
        try:
            user = session.query(User).filter_by(username=username).first()
            if user:
                user.is_online = False
                user.last_seen = datetime.now(timezone.utc)
                user.is_typing = False
                user.typing_to = None
                session.commit()
        finally:
            session.close()

        # Remove from connected users
        del connected_users[username]
        if username in user_rooms:
            del user_rooms[username]

        logger.info(f"User {username} disconnected and marked offline")

        # Notify others that user is offline
        emit('user_offline', {'username': username}, broadcast=True)
