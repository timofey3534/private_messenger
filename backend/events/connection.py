"""Connection lifecycle and auth events: connect, login, register, authenticate, disconnect."""

from datetime import datetime, timedelta, timezone

import bcrypt
from flask import request
from flask_socketio import emit, join_room
from flask_jwt_extended import create_access_token, decode_token
from werkzeug.security import check_password_hash

from ..extensions import socketio, logger, Session
from ..models import User
from ..state import connected_users, user_rooms


@socketio.on('connect')
def handle_connect(auth):
    """Handle client connection"""
    logger.info(f"Client connected: {request.sid}")

    # Auth is optional on connect, we'll handle it in authenticate event
    emit('connection_established', {'status': 'connected', 'sid': request.sid})


@socketio.on('login')
def handle_login(data):
    """Login user with username and password"""
    try:
        username = data.get('username')
        password = data.get('password')

        if not all([username, password]):
            emit('login_response', {'success': False, 'message': 'Username and password are required'})
            return

        session = Session()
        user = session.query(User).filter_by(username=username).first()

        if not user:
            session.close()
            emit('login_response', {'success': False, 'message': 'Invalid username or password'})
            return

        # Verify password - support both old Werkzeug and new bcrypt hashes
        password_valid = False
        try:
            # Try bcrypt first (new format)
            stored_hash = user.password_hash
            if isinstance(stored_hash, str):
                stored_hash = stored_hash.encode('utf-8')
            password_valid = bcrypt.checkpw(password.encode('utf-8'), stored_hash)
        except Exception as bcrypt_error:
            logger.info(f"bcrypt failed for user {username}, trying Werkzeug: {bcrypt_error}")
            try:
                # Try Werkzeug format (old format)
                password_valid = check_password_hash(user.password_hash, password)

                # If Werkzeug worked, update to bcrypt format
                if password_valid:
                    logger.info(f"Upgrading password hash for user {username} to bcrypt")
                    new_hash = bcrypt.hashpw(password.encode('utf-8'), bcrypt.gensalt())
                    user.password_hash = new_hash.decode('utf-8')
                    session.commit()
                    logger.info(f"Password hash upgraded successfully for user {username}")
            except Exception as werkzeug_error:
                logger.error(f"Both bcrypt and Werkzeug failed for user {username}: bcrypt={bcrypt_error}, werkzeug={werkzeug_error}")

        if not password_valid:
            session.close()
            emit('login_response', {'success': False, 'message': 'Invalid username or password'})
            return

        # Prepare user data before modifying/closing session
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

        session.close()

        logger.info(f"User {username} logged in via WebSocket")

    except Exception as e:
        logger.error(f"Error during WebSocket login: {e}")
        emit('login_response', {'success': False, 'message': 'Login failed'})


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

        # Check if user already exists
        existing_user = session.query(User).filter_by(username=username).first()
        if existing_user:
            session.close()
            emit('register_response', {'success': False, 'message': 'Username already exists'})
            return

        # Hash password
        password_hash = bcrypt.hashpw(password.encode('utf-8'), bcrypt.gensalt())

        # Create new user
        user = User(
            username=username,
            password_hash=password_hash.decode('utf-8'),
            public_key=public_key,
            created_at=datetime.now(timezone.utc),
            last_seen=datetime.now(timezone.utc),
            is_online=False
        )

        session.add(user)
        session.commit()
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
        user = session.query(User).filter_by(username=username).first()
        if user:
            user.is_online = True
            user.last_seen = datetime.now(timezone.utc)
            session.commit()

            # Broadcast user online status to all users
            emit('user_online', {'username': username}, broadcast=True)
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

        # Avoid duplicate broadcast here; login/auth handlers broadcast already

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
        user = session.query(User).filter_by(username=username).first()
        if user:
            user.is_online = False
            user.last_seen = datetime.now(timezone.utc)
            user.is_typing = False
            user.typing_to = None
            session.commit()
        session.close()

        # Remove from connected users
        del connected_users[username]
        if username in user_rooms:
            del user_rooms[username]

        logger.info(f"User {username} disconnected and marked offline")

        # Notify others that user is offline
        emit('user_offline', {'username': username}, broadcast=True)
