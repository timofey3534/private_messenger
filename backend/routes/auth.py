"""REST auth endpoints: /register and /login."""

from flask import request, jsonify
from flask_jwt_extended import create_access_token

from ..extensions import app, logger, Session
from ..models import User
from ..utils.auth import hash_password, verify_password


@app.route('/register', methods=['POST'])
def register():
    """Register a new user"""
    try:
        data = request.get_json()
        username = data.get('username')
        password = data.get('password')
        public_key = data.get('public_key')

        if not all([username, password, public_key]):
            return jsonify({'message': 'Missing required fields'}), 400

        session = Session()
        try:
            # Check if user exists
            if session.query(User).filter_by(username=username).first():
                return jsonify({'message': 'Username already exists'}), 400

            # Create user — unified bcrypt hashing
            user = User(
                username=username,
                password_hash=hash_password(password),
                public_key=public_key
            )
            session.add(user)
            session.commit()
        finally:
            session.close()

        return jsonify({'message': 'User registered successfully'}), 201

    except Exception as e:
        logger.error(f"Registration error: {e}")
        return jsonify({'message': 'Registration failed'}), 500


@app.route('/login', methods=['POST'])
def login():
    """Login user and return JWT token"""
    try:
        data = request.get_json()
        username = data.get('username')
        password = data.get('password')

        if not all([username, password]):
            return jsonify({'message': 'Missing username or password'}), 400

        session = Session()
        try:
            user = session.query(User).filter_by(username=username).first()
            if not user:
                return jsonify({'message': 'Invalid credentials'}), 401

            is_valid, needs_upgrade = verify_password(user.password_hash, password)
            if not is_valid:
                return jsonify({'message': 'Invalid credentials'}), 401

            # Upgrade legacy Werkzeug hash to bcrypt transparently
            if needs_upgrade:
                logger.info(f"Upgrading password hash for user {username} to bcrypt (REST)")
                user.password_hash = hash_password(password)
                session.commit()

        finally:
            session.close()

        # Create JWT token (outside session)
        access_token = create_access_token(identity=username)

        return jsonify({
            'access_token': access_token,
            'username': username,
            'message': 'Login successful'
        }), 200

    except Exception as e:
        logger.error(f"Login error: {e}")
        return jsonify({'message': 'Login failed'}), 500
