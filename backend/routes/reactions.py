"""REST reaction endpoints: toggle, get, bulk-get."""

import json

from flask import request, jsonify
from flask_jwt_extended import jwt_required, get_jwt_identity

from ..extensions import app, logger, Session
from ..models import Reaction


def _reactions_map(session, target_type: str, target_id: int, viewer: str) -> dict:
    """Return {emoji: {count, users, hasMyReaction}} for a target."""
    rows = session.query(Reaction).filter_by(
        target_type=target_type, target_id=target_id).all()
    result: dict = {}
    for r in rows:
        if r.emoji not in result:
            result[r.emoji] = {'count': 0, 'users': [], 'hasMyReaction': False}
        result[r.emoji]['count'] += 1
        result[r.emoji]['users'].append(r.username)
        if r.username == viewer:
            result[r.emoji]['hasMyReaction'] = True
    return result


@app.route('/reactions/toggle', methods=['POST'])
@jwt_required()
def toggle_reaction():
    username = get_jwt_identity()
    data = request.get_json() or {}
    target_type = data.get('target_type')
    target_id = data.get('target_id')
    emoji = data.get('emoji', '').strip()

    if not all([target_type, target_id, emoji]):
        return jsonify({'message': 'target_type, target_id, emoji required'}), 400

    session = Session()
    try:
        existing = session.query(Reaction).filter_by(
            target_type=target_type, target_id=target_id,
            username=username, emoji=emoji).first()
        if existing:
            session.delete(existing)
            action = 'removed'
        else:
            session.add(Reaction(
                target_type=target_type, target_id=target_id,
                username=username, emoji=emoji))
            action = 'added'
        session.commit()
        reactions = _reactions_map(session, target_type, target_id, username)
        return jsonify({'action': action, 'reactions': reactions}), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Toggle reaction error: {e}")
        return jsonify({'message': 'Failed to toggle reaction'}), 500
    finally:
        session.close()


@app.route('/reactions', methods=['GET'])
@jwt_required()
def get_reactions():
    username = get_jwt_identity()
    target_type = request.args.get('target_type')
    target_id = request.args.get('target_id', type=int)
    if not target_type or not target_id:
        return jsonify({'message': 'target_type and target_id required'}), 400
    session = Session()
    try:
        reactions = _reactions_map(session, target_type, target_id, username)
        return jsonify({'reactions': reactions}), 200
    except Exception as e:
        logger.error(f"Get reactions error: {e}")
        return jsonify({'message': 'Failed to get reactions'}), 500
    finally:
        session.close()


@app.route('/reactions/bulk', methods=['POST'])
@jwt_required()
def get_bulk_reactions():
    username = get_jwt_identity()
    data = request.get_json() or {}
    target_type = data.get('target_type')
    target_ids = data.get('target_ids', [])
    if not target_type or not target_ids:
        return jsonify({'message': 'target_type and target_ids required'}), 400
    session = Session()
    try:
        result = {}
        for tid in target_ids:
            result[str(tid)] = _reactions_map(session, target_type, int(tid), username)
        return jsonify(result), 200
    except Exception as e:
        logger.error(f"Bulk reactions error: {e}")
        return jsonify({'message': 'Failed to get reactions'}), 500
    finally:
        session.close()
