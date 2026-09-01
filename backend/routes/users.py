"""REST user endpoints: /users, /profile."""

import json

from flask import request, jsonify
from flask_jwt_extended import jwt_required, get_jwt_identity

from ..extensions import app, logger, Session
from ..models import User


@app.route('/profile', methods=['GET'])
@jwt_required()
def get_own_profile():
    username = get_jwt_identity()
    session = Session()
    try:
        user = session.query(User).filter_by(username=username).first()
        if not user:
            return jsonify({'message': 'User not found'}), 404
        privacy = {}
        try:
            privacy = json.loads(user.privacy_json or '{}')
        except Exception:
            pass
        return jsonify({
            'username': user.username,
            'bio': user.bio or '',
            'created_at': user.created_at.isoformat(),
            'last_seen': user.last_seen.isoformat() if user.last_seen else None,
            'is_online': user.is_online,
            'privacy': privacy,
        }), 200
    except Exception as e:
        logger.error(f"Get profile error: {e}")
        return jsonify({'message': 'Failed to get profile'}), 500
    finally:
        session.close()


@app.route('/profile', methods=['PATCH'])
@jwt_required()
def update_profile():
    username = get_jwt_identity()
    data = request.get_json() or {}
    session = Session()
    try:
        user = session.query(User).filter_by(username=username).first()
        if not user:
            return jsonify({'message': 'User not found'}), 404
        if 'bio' in data:
            user.bio = (data['bio'] or '').strip()[:500]
        if 'privacy' in data and isinstance(data['privacy'], dict):
            user.privacy_json = json.dumps(data['privacy'])
        session.commit()
        return jsonify({'message': 'Profile updated'}), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Update profile error: {e}")
        return jsonify({'message': 'Failed to update profile'}), 500
    finally:
        session.close()


@app.route('/user/<username>', methods=['GET'])
@jwt_required()
def get_user_profile_rest(username):
    session = Session()
    try:
        user = session.query(User).filter_by(username=username).first()
        if not user:
            return jsonify({'message': 'User not found'}), 404
        return jsonify({
            'username': user.username,
            'bio': user.bio or '',
            'public_key': user.public_key,
            'created_at': user.created_at.isoformat(),
            'last_seen': user.last_seen.isoformat() if user.last_seen else None,
            'is_online': user.is_online,
        }), 200
    except Exception as e:
        logger.error(f"Get user profile error: {e}")
        return jsonify({'message': 'Failed to get user profile'}), 500
    finally:
        session.close()


@app.route('/users', methods=['GET'])
@jwt_required()
def get_users():
    """Get list of all users"""
    try:
        session = Session()
        users = session.query(User).all()

        users_data = []
        for user in users:
            users_data.append({
                'username': user.username,
                'public_key': user.public_key,
                'created_at': user.created_at.isoformat(),
                'last_seen': user.last_seen.isoformat() if user.last_seen else None,
                'is_online': user.is_online,
                'bio': user.bio
            })

        session.close()
        return jsonify(users_data), 200

    except Exception as e:
        logger.error(f"Error getting users: {e}")
        return jsonify({'message': 'Failed to get users'}), 500
