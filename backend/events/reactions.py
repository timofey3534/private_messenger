"""Reaction events: toggle_reaction (DMs, channels, groups)."""

from flask_socketio import emit

from ..extensions import socketio, logger, Session
from ..models import Message, ChannelPost, GroupMessage, Reaction
from ..state import get_ws_username


@socketio.on('toggle_reaction')
def handle_toggle_reaction(data):
    """Toggle reaction on a message"""
    try:
        username = get_ws_username()
        if not username:
            emit('error', {'message': 'Authentication required'})
            return

        target_type = data.get('target_type')
        target_id = data.get('target_id')
        emoji = data.get('emoji')

        if not all([target_type, target_id, emoji]):
            emit('error', {'message': 'Missing required fields'})
            return

        session = Session()

        # Authorization check BEFORE any mutation
        if target_type == 'dm':
            message = session.query(Message).filter_by(id=target_id).first()
            if not message or username not in (message.sender, message.recipient):
                session.close()
                emit('error', {'message': 'Not authorized to react to this message'})
                return

        # Check if reaction already exists
        existing_reaction = session.query(Reaction).filter_by(
            target_type=target_type,
            target_id=target_id,
            username=username,
            emoji=emoji
        ).first()

        if existing_reaction:
            session.delete(existing_reaction)
            action = 'removed'
        else:
            reaction = Reaction(
                target_type=target_type,
                target_id=target_id,
                username=username,
                emoji=emoji
            )
            session.add(reaction)
            action = 'added'

        session.commit()

        # Get updated reactions
        reactions = session.query(Reaction).filter_by(
            target_type=target_type,
            target_id=target_id
        ).all()

        reactions_data = {}
        for reaction in reactions:
            emoji_key = reaction.emoji
            if emoji_key not in reactions_data:
                reactions_data[emoji_key] = {
                    'count': 0,
                    'users': [],
                    'hasMyReaction': False
                }
            reactions_data[emoji_key]['count'] += 1
            reactions_data[emoji_key]['users'].append(reaction.username)
            if reaction.username == username:
                reactions_data[emoji_key]['hasMyReaction'] = True

        session.close()

        # Broadcast reaction update to all relevant users
        reaction_update = {
            'target_type': target_type,
            'target_id': target_id,
            'reactions': reactions_data,
            'action': action,
            'username': username,
            'emoji': emoji
        }

        # Broadcast to the right room
        if target_type == 'dm':
            dm_session = Session()
            dm_msg = dm_session.query(Message).filter_by(id=target_id).first()
            if dm_msg:
                for user in [dm_msg.sender, dm_msg.recipient]:
                    personalized = {
                        k: {**v, 'hasMyReaction': user in v['users']}
                        for k, v in reactions_data.items()
                    }
                    emit('reaction_updated', {
                        'target_type': target_type,
                        'target_id': target_id,
                        'reactions': personalized,
                        'action': action,
                        'username': username,
                        'emoji': emoji,
                    }, room=f"user_{user}")
            dm_session.close()
        elif target_type == 'group_message':
            gm_session = Session()
            gm = gm_session.query(GroupMessage).filter_by(id=target_id).first()
            if gm:
                emit('reaction_updated', reaction_update,
                     room=f"group_{gm.group_id}")
            else:
                emit('reaction_updated', reaction_update, broadcast=True)
            gm_session.close()
        elif target_type == 'channel_post':
            cp_session = Session()
            cp = cp_session.query(ChannelPost).filter_by(id=target_id).first()
            if cp:
                emit('reaction_updated', reaction_update,
                     room=f"channel_{cp.channel_id}")
            else:
                emit('reaction_updated', reaction_update, broadcast=True)
            cp_session.close()
        else:
            emit('reaction_updated', reaction_update, broadcast=True)

        logger.info(f"Reaction {action}: {username} {emoji} on {target_type}:{target_id}")

    except Exception as e:
        logger.error(f"Error toggling reaction: {e}")
        emit('error', {'message': 'Failed to toggle reaction'})
