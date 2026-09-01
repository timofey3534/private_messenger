"""REST channel endpoints."""

import json
import secrets
from datetime import datetime, timedelta

from flask import request, jsonify
from flask_jwt_extended import jwt_required, get_jwt_identity

from ..extensions import app, logger, Session
from ..models import Channel, ChannelPost, ChannelMembership, ChannelBan, ChannelInvite, ChannelComment, ChannelLastRead


def _is_member(session, channel_id, username):
    return session.query(ChannelMembership).filter_by(
        channel_id=channel_id, username=username).first() is not None


def _is_admin(session, channel_id, username):
    m = session.query(ChannelMembership).filter_by(
        channel_id=channel_id, username=username).first()
    return m is not None and m.is_admin


# ── Create ───────────────────────────────────────────────────────────────────

@app.route('/channels/create', methods=['POST'])
@jwt_required()
def create_channel():
    username = get_jwt_identity()
    data = request.get_json() or {}
    name = (data.get('name') or '').strip()
    is_public = bool(data.get('is_public', True))
    settings = data.get('settings') or {}

    if not name or len(name) > 100:
        return jsonify({'message': 'Channel name must be 1–100 characters'}), 400

    session = Session()
    try:
        channel = Channel(
            name=name,
            creator=username,
            is_public=is_public,
            settings_json=json.dumps(settings),
        )
        session.add(channel)
        session.flush()
        # Creator joins as admin
        session.add(ChannelMembership(channel_id=channel.id, username=username, is_admin=True))
        session.commit()
        return jsonify({
            'id': channel.id,
            'name': name,
            'is_public': is_public,
            'creator': username,
        }), 201
    except Exception as e:
        session.rollback()
        logger.error(f"Create channel error: {e}")
        return jsonify({'message': 'Failed to create channel'}), 500
    finally:
        session.close()


# ── List ─────────────────────────────────────────────────────────────────────

@app.route('/channels', methods=['GET'])
@jwt_required()
def get_channels_rest():
    username = get_jwt_identity()
    q = (request.args.get('q') or '').strip().lower()
    session = Session()
    try:
        member_ids = {m.channel_id for m in session.query(ChannelMembership).filter_by(username=username).all()}
        channels = session.query(Channel).filter_by(is_public=True).all()
        result = []
        for c in channels:
            if q and q not in c.name.lower():
                continue
            settings = {}
            try:
                settings = json.loads(c.settings_json or '{}')
            except Exception:
                pass
            result.append({
                'id': c.id, 'name': c.name, 'creator': c.creator,
                'is_public': c.is_public, 'is_member': c.id in member_ids,
                'settings': settings,
            })
        return jsonify({'channels': result}), 200
    except Exception as e:
        logger.error(f"Get channels error: {e}")
        return jsonify({'message': 'Failed to get channels'}), 500
    finally:
        session.close()


# ── Join / Leave ─────────────────────────────────────────────────────────────

@app.route('/channels/join', methods=['POST'])
@jwt_required()
def join_channel():
    username = get_jwt_identity()
    data = request.get_json() or {}
    channel_id = data.get('channel_id')
    session = Session()
    try:
        ch = session.query(Channel).filter_by(id=channel_id).first()
        if not ch:
            return jsonify({'message': 'Channel not found'}), 404
        if not ch.is_public:
            return jsonify({'message': 'Channel is private — use an invite code'}), 403
        ban = session.query(ChannelBan).filter_by(channel_id=channel_id, username=username).first()
        if ban:
            return jsonify({'message': 'You are banned from this channel'}), 403
        if not session.query(ChannelMembership).filter_by(channel_id=channel_id, username=username).first():
            session.add(ChannelMembership(channel_id=channel_id, username=username))
            session.commit()
        return jsonify({'message': 'Joined successfully'}), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Join channel error: {e}")
        return jsonify({'message': 'Failed to join channel'}), 500
    finally:
        session.close()


@app.route('/channels/leave', methods=['POST'])
@jwt_required()
def leave_channel():
    username = get_jwt_identity()
    data = request.get_json() or {}
    channel_id = data.get('channel_id')
    session = Session()
    try:
        m = session.query(ChannelMembership).filter_by(channel_id=channel_id, username=username).first()
        if m:
            session.delete(m)
            session.commit()
        return jsonify({'message': 'Left successfully'}), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Leave channel error: {e}")
        return jsonify({'message': 'Failed to leave channel'}), 500
    finally:
        session.close()


# ── Members ───────────────────────────────────────────────────────────────────

@app.route('/channels/members/<int:channel_id>', methods=['GET'])
@jwt_required()
def get_channel_members(channel_id):
    username = get_jwt_identity()
    session = Session()
    try:
        ch = session.query(Channel).filter_by(id=channel_id).first()
        if not ch:
            return jsonify({'message': 'Channel not found'}), 404
        if not ch.is_public and not _is_member(session, channel_id, username):
            return jsonify({'message': 'Not a member'}), 403
        members = [m.username for m in session.query(ChannelMembership).filter_by(channel_id=channel_id).all()]
        return jsonify({'members': members}), 200
    except Exception as e:
        logger.error(f"Get channel members error: {e}")
        return jsonify({'message': 'Failed to get members'}), 500
    finally:
        session.close()


# ── Settings ──────────────────────────────────────────────────────────────────

@app.route('/channels/settings', methods=['POST'])
@jwt_required()
def update_channel_settings():
    username = get_jwt_identity()
    data = request.get_json() or {}
    channel_id = data.get('channel_id')
    settings = data.get('settings') or {}
    session = Session()
    try:
        ch = session.query(Channel).filter_by(id=channel_id).first()
        if not ch:
            return jsonify({'message': 'Channel not found'}), 404
        if ch.creator != username and not _is_admin(session, channel_id, username):
            return jsonify({'message': 'Not authorized'}), 403
        ch.settings_json = json.dumps(settings)
        session.commit()
        return jsonify({'message': 'Settings updated'}), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Update channel settings error: {e}")
        return jsonify({'message': 'Failed to update settings'}), 500
    finally:
        session.close()


# ── Posts ─────────────────────────────────────────────────────────────────────

@app.route('/channels/post', methods=['POST'])
@jwt_required()
def create_channel_post():
    username = get_jwt_identity()
    data = request.get_json() or {}
    channel_id = data.get('channel_id')
    session = Session()
    try:
        ch = session.query(Channel).filter_by(id=channel_id).first()
        if not ch:
            return jsonify({'message': 'Channel not found'}), 404
        if not _is_member(session, channel_id, username):
            return jsonify({'message': 'Not a member'}), 403
        settings = {}
        try:
            settings = json.loads(ch.settings_json or '{}')
        except Exception:
            pass
        if settings.get('admins_only_post') and not _is_admin(session, channel_id, username) and ch.creator != username:
            return jsonify({'message': 'Only admins can post'}), 403

        post = ChannelPost(
            channel_id=channel_id,
            author=username,
            content=data.get('content'),
            encrypted_message=data.get('encrypted_message'),
            iv=data.get('iv'),
            encrypted_aes_keys_json=json.dumps(data['encrypted_aes_keys']) if data.get('encrypted_aes_keys') else None,
            timestamp=datetime.now(timezone.utc),
        )
        session.add(post)
        session.commit()
        return jsonify({
            'id': post.id, 'channel_id': channel_id, 'author': username,
            'content': post.content, 'timestamp': post.timestamp.isoformat(),
        }), 201
    except Exception as e:
        session.rollback()
        logger.error(f"Create channel post error: {e}")
        return jsonify({'message': 'Failed to create post'}), 500
    finally:
        session.close()


@app.route('/channels/posts', methods=['GET'])
@jwt_required()
def get_channel_posts():
    username = get_jwt_identity()
    channel_id = request.args.get('channel_id', type=int)
    session = Session()
    try:
        ch = session.query(Channel).filter_by(id=channel_id).first()
        if not ch:
            return jsonify({'message': 'Channel not found'}), 404
        if not ch.is_public and not _is_member(session, channel_id, username):
            return jsonify({'message': 'Not a member'}), 403
        posts = session.query(ChannelPost).filter_by(channel_id=channel_id).order_by(ChannelPost.timestamp.asc()).all()
        result = []
        for p in posts:
            entry = {
                'id': p.id, 'channel_id': p.channel_id, 'author': p.author,
                'content': p.content, 'timestamp': p.timestamp.isoformat(),
            }
            if p.encrypted_message:
                entry['encrypted_message'] = p.encrypted_message
                entry['iv'] = p.iv
            if p.encrypted_aes_keys_json:
                try:
                    entry['encrypted_aes_keys'] = json.loads(p.encrypted_aes_keys_json)
                except Exception:
                    pass
            result.append(entry)
        return jsonify(result), 200
    except Exception as e:
        logger.error(f"Get channel posts error: {e}")
        return jsonify({'message': 'Failed to get posts'}), 500
    finally:
        session.close()


@app.route('/channels/post/<int:post_id>', methods=['PATCH'])
@jwt_required()
def edit_channel_post(post_id):
    username = get_jwt_identity()
    data = request.get_json() or {}
    session = Session()
    try:
        post = session.query(ChannelPost).filter_by(id=post_id).first()
        if not post:
            return jsonify({'message': 'Post not found'}), 404
        if post.author != username:
            return jsonify({'message': 'Not authorized'}), 403
        if 'content' in data:
            post.content = data['content']
        session.commit()
        return jsonify({'message': 'Post updated'}), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Edit channel post error: {e}")
        return jsonify({'message': 'Failed to edit post'}), 500
    finally:
        session.close()


@app.route('/channels/post/<int:post_id>', methods=['DELETE'])
@jwt_required()
def delete_channel_post(post_id):
    username = get_jwt_identity()
    session = Session()
    try:
        post = session.query(ChannelPost).filter_by(id=post_id).first()
        if not post:
            return jsonify({'message': 'Post not found'}), 404
        ch = session.query(Channel).filter_by(id=post.channel_id).first()
        if post.author != username and not _is_admin(session, post.channel_id, username) and ch.creator != username:
            return jsonify({'message': 'Not authorized'}), 403
        # Delete comments first
        session.query(ChannelComment).filter_by(post_id=post_id).delete()
        session.delete(post)
        session.commit()
        return jsonify({'message': 'Post deleted'}), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Delete channel post error: {e}")
        return jsonify({'message': 'Failed to delete post'}), 500
    finally:
        session.close()


# ── Comments ──────────────────────────────────────────────────────────────────

@app.route('/channels/comments', methods=['POST'])
@jwt_required()
def add_channel_comment():
    username = get_jwt_identity()
    data = request.get_json() or {}
    post_id = data.get('post_id')
    session = Session()
    try:
        post = session.query(ChannelPost).filter_by(id=post_id).first()
        if not post:
            return jsonify({'message': 'Post not found'}), 404
        if not _is_member(session, post.channel_id, username):
            return jsonify({'message': 'Not a member'}), 403
        comment = ChannelComment(
            post_id=post_id,
            author=username,
            content=data.get('content'),
            encrypted_message=data.get('encrypted_message'),
            iv=data.get('iv'),
            encrypted_aes_keys_json=json.dumps(data['encrypted_aes_keys']) if data.get('encrypted_aes_keys') else None,
            timestamp=datetime.now(timezone.utc),
        )
        session.add(comment)
        session.commit()
        return jsonify({
            'id': comment.id, 'post_id': post_id, 'author': username,
            'content': comment.content, 'timestamp': comment.timestamp.isoformat(),
        }), 201
    except Exception as e:
        session.rollback()
        logger.error(f"Add channel comment error: {e}")
        return jsonify({'message': 'Failed to add comment'}), 500
    finally:
        session.close()


# ── Last read / Summary ───────────────────────────────────────────────────────

@app.route('/channels/last_read', methods=['POST'])
@jwt_required()
def set_channel_last_read():
    username = get_jwt_identity()
    data = request.get_json() or {}
    channel_id = data.get('channel_id')
    session = Session()
    try:
        existing = session.query(ChannelLastRead).filter_by(channel_id=channel_id, username=username).first()
        now = datetime.utcnow()
        if existing:
            existing.last_read_at = now
        else:
            session.add(ChannelLastRead(channel_id=channel_id, username=username, last_read_at=now))
        session.commit()
        return jsonify({'message': 'Last read updated'}), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Set channel last read error: {e}")
        return jsonify({'message': 'Failed to update last read'}), 500
    finally:
        session.close()


@app.route('/channels/summary', methods=['GET'])
@jwt_required()
def get_channels_summary():
    username = get_jwt_identity()
    q = (request.args.get('q') or '').strip().lower()
    session = Session()
    try:
        member_ids = {m.channel_id for m in session.query(ChannelMembership).filter_by(username=username).all()}
        public_ids = {c.id for c in session.query(Channel).filter_by(is_public=True).all()}
        all_ids = member_ids | public_ids

        last_reads = {
            lr.channel_id: lr.last_read_at
            for lr in session.query(ChannelLastRead).filter_by(username=username).all()
        }

        result = []
        for channel_id in all_ids:
            ch = session.query(Channel).filter_by(id=channel_id).first()
            if not ch:
                continue
            if q and q not in ch.name.lower():
                continue
            last_post = session.query(ChannelPost).filter_by(channel_id=channel_id).order_by(
                ChannelPost.timestamp.desc()).first()
            last_post_at = last_post.timestamp.isoformat() if last_post else None
            my_last_read = last_reads.get(channel_id)
            unread = 0
            try:
                if last_post and (my_last_read is None or last_post.timestamp > my_last_read):
                    unread = session.query(ChannelPost).filter(
                        ChannelPost.channel_id == channel_id,
                        ChannelPost.timestamp > (my_last_read or datetime.min),
                    ).count()
            except Exception:
                unread = 0
            settings = {}
            try:
                settings = json.loads(ch.settings_json or '{}')
            except Exception:
                pass
            result.append({
                'id': ch.id, 'name': ch.name, 'creator': ch.creator,
                'is_public': ch.is_public, 'is_member': channel_id in member_ids,
                'settings': settings,
                'last_post_at': last_post_at,
                'my_last_read_at': my_last_read.isoformat() if my_last_read else None,
                'unread_count': unread,
            })
        return jsonify(result), 200
    except Exception as e:
        logger.error(f"Get channels summary error: {e}")
        return jsonify({'message': 'Failed to get channels summary'}), 500
    finally:
        session.close()


# ── Invites ───────────────────────────────────────────────────────────────────

@app.route('/channels/invite/create', methods=['POST'])
@jwt_required()
def create_channel_invite():
    username = get_jwt_identity()
    data = request.get_json() or {}
    channel_id = data.get('channel_id')
    expires_in_hours = data.get('expires_in_hours')
    max_uses = data.get('max_uses')
    session = Session()
    try:
        ch = session.query(Channel).filter_by(id=channel_id).first()
        if not ch:
            return jsonify({'message': 'Channel not found'}), 404
        if not _is_member(session, channel_id, username):
            return jsonify({'message': 'Not a member'}), 403
        code = secrets.token_urlsafe(16)
        expires_at = None
        if expires_in_hours and int(expires_in_hours) > 0:
            expires_at = datetime.now(timezone.utc) + timedelta(hours=int(expires_in_hours))
        invite = ChannelInvite(
            channel_id=channel_id,
            code=code,
            created_by=username,
            expires_at=expires_at,
            max_uses=int(max_uses) if max_uses and int(max_uses) > 0 else None,
        )
        session.add(invite)
        session.commit()
        return jsonify({
            'code': code,
            'channel_id': channel_id,
            'expires_at': expires_at.isoformat() if expires_at else None,
            'max_uses': invite.max_uses,
        }), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Create channel invite error: {e}")
        return jsonify({'message': 'Failed to create invite'}), 500
    finally:
        session.close()


@app.route('/channels/invite/join', methods=['POST'])
@jwt_required()
def join_channel_with_invite():
    username = get_jwt_identity()
    data = request.get_json() or {}
    code = (data.get('code') or '').strip()
    session = Session()
    try:
        invite = session.query(ChannelInvite).filter_by(code=code).first()
        if not invite:
            return jsonify({'message': 'Invalid invite code'}), 404
        now = datetime.now(timezone.utc)
        if invite.expires_at and invite.expires_at < now:
            return jsonify({'message': 'Invite code expired'}), 410
        if invite.max_uses and invite.uses >= invite.max_uses:
            return jsonify({'message': 'Invite code exhausted'}), 410
        ban = session.query(ChannelBan).filter_by(channel_id=invite.channel_id, username=username).first()
        if ban:
            return jsonify({'message': 'You are banned from this channel'}), 403
        if not session.query(ChannelMembership).filter_by(channel_id=invite.channel_id, username=username).first():
            session.add(ChannelMembership(channel_id=invite.channel_id, username=username))
            invite.uses += 1
            session.commit()
        ch = session.query(Channel).filter_by(id=invite.channel_id).first()
        return jsonify({
            'channel_id': invite.channel_id,
            'channel_name': ch.name if ch else '',
            'message': 'Joined successfully',
        }), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Join channel with invite error: {e}")
        return jsonify({'message': 'Failed to join channel'}), 500
    finally:
        session.close()


# ── Moderation ────────────────────────────────────────────────────────────────

@app.route('/channels/kick', methods=['POST'])
@jwt_required()
def kick_channel_member():
    username = get_jwt_identity()
    data = request.get_json() or {}
    channel_id = data.get('channel_id')
    target = data.get('username')
    session = Session()
    try:
        ch = session.query(Channel).filter_by(id=channel_id).first()
        if not ch:
            return jsonify({'message': 'Channel not found'}), 404
        if ch.creator != username and not _is_admin(session, channel_id, username):
            return jsonify({'message': 'Not authorized'}), 403
        m = session.query(ChannelMembership).filter_by(channel_id=channel_id, username=target).first()
        if m:
            session.delete(m)
            session.commit()
        return jsonify({'message': 'Kicked'}), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Kick channel member error: {e}")
        return jsonify({'message': 'Failed to kick'}), 500
    finally:
        session.close()


@app.route('/channels/ban', methods=['POST'])
@jwt_required()
def ban_channel_member():
    username = get_jwt_identity()
    data = request.get_json() or {}
    channel_id = data.get('channel_id')
    target = data.get('username')
    reason = data.get('reason', '')
    session = Session()
    try:
        ch = session.query(Channel).filter_by(id=channel_id).first()
        if not ch:
            return jsonify({'message': 'Channel not found'}), 404
        if ch.creator != username and not _is_admin(session, channel_id, username):
            return jsonify({'message': 'Not authorized'}), 403
        m = session.query(ChannelMembership).filter_by(channel_id=channel_id, username=target).first()
        if m:
            session.delete(m)
        existing = session.query(ChannelBan).filter_by(channel_id=channel_id, username=target).first()
        if not existing:
            session.add(ChannelBan(channel_id=channel_id, username=target, banned_by=username, reason=reason))
        session.commit()
        return jsonify({'message': 'Banned'}), 200
    except Exception as e:
        session.rollback()
        logger.error(f"Ban channel member error: {e}")
        return jsonify({'message': 'Failed to ban'}), 500
    finally:
        session.close()
