"""SQLAlchemy ORM models.

The encryption design these tables support:
- DMs/group messages store only ciphertext; the server never holds plaintext.
- ``Group.encryption_mode`` selects ``per_participant`` (AES key encrypted per
  member) or ``shared_key`` (one AES key per version, distributed via ``GroupKey``).
"""

from datetime import datetime, timezone

from sqlalchemy import Column, Integer, String, DateTime, Text, Boolean, ForeignKey

from .extensions import Base, engine


class User(Base):
    __tablename__ = 'users'

    id = Column(Integer, primary_key=True)
    username = Column(String(80), unique=True, nullable=False)
    password_hash = Column(String(128), nullable=False)
    public_key = Column(Text, nullable=False)
    created_at = Column(DateTime, default=datetime.now(timezone.utc))
    last_seen = Column(DateTime, default=datetime.now(timezone.utc))
    bio = Column(Text)
    privacy_json = Column(Text, default='{}')
    is_typing = Column(Boolean, default=False)
    typing_to = Column(String(80))
    is_online = Column(Boolean, default=False)


class Message(Base):
    __tablename__ = 'messages'

    id = Column(Integer, primary_key=True)
    sender = Column(String(80), nullable=False)
    recipient = Column(String(80), nullable=False)
    encrypted_message = Column(Text, nullable=False)
    encrypted_aes_key = Column(Text, nullable=False)
    iv = Column(String(32), nullable=False)
    timestamp = Column(DateTime, default=datetime.now(timezone.utc))
    status = Column(String(20), default='sent')  # sending, sent, delivered, read
    encrypted_aes_keys_json = Column(Text)
    reply_to_message_id = Column(Integer, nullable=True)  # ID of quoted message


class Reaction(Base):
    __tablename__ = 'reactions'

    id = Column(Integer, primary_key=True)
    target_type = Column(String(20), nullable=False)  # 'dm', 'channel_post', 'group_message'
    target_id = Column(Integer, nullable=False)
    username = Column(String(80), nullable=False)
    emoji = Column(String(10), nullable=False)
    created_at = Column(DateTime, default=datetime.now(timezone.utc))


class Channel(Base):
    __tablename__ = 'channels'

    id = Column(Integer, primary_key=True)
    name = Column(String(100), nullable=False)
    creator = Column(String(80), nullable=False)
    created_at = Column(DateTime, default=datetime.now(timezone.utc))
    is_public = Column(Boolean, default=True)
    settings_json = Column(Text, default='{}')


class ChannelPost(Base):
    __tablename__ = 'channel_posts'

    id = Column(Integer, primary_key=True)
    channel_id = Column(Integer, ForeignKey('channels.id'), nullable=False)
    author = Column(String(80), nullable=False)
    content = Column(Text)
    encrypted_message = Column(Text)
    iv = Column(String(32))
    encrypted_aes_keys_json = Column(Text)
    timestamp = Column(DateTime, default=datetime.now(timezone.utc))


class Group(Base):
    __tablename__ = 'groups'

    id = Column(Integer, primary_key=True)
    name = Column(String(100), nullable=False)
    creator = Column(String(80), nullable=False)
    created_at = Column(DateTime, default=datetime.now(timezone.utc))
    is_public = Column(Boolean, default=True)
    # 'per_participant' = AES key encrypted per member (true E2E, slower)
    # 'shared_key'     = one AES key per group version, distributed via GroupKey table
    encryption_mode = Column(String(20), default='per_participant')


class GroupMessage(Base):
    __tablename__ = 'group_messages'

    id = Column(Integer, primary_key=True)
    group_id = Column(Integer, ForeignKey('groups.id'), nullable=False)
    author = Column(String(80), nullable=False)
    encrypted_message = Column(Text, nullable=False)
    iv = Column(String(32), nullable=False)
    encrypted_aes_keys_json = Column(Text)   # per_participant mode only
    key_version = Column(Integer)             # shared_key mode only
    timestamp = Column(DateTime, default=datetime.now(timezone.utc))
    reply_to_message_id = Column(Integer, nullable=True)  # ID of quoted group message


class GroupKey(Base):
    """Stores group AES key (per version) encrypted with each member's RSA public key."""
    __tablename__ = 'group_keys'

    id = Column(Integer, primary_key=True)
    group_id = Column(Integer, ForeignKey('groups.id'), nullable=False)
    key_version = Column(Integer, nullable=False)
    username = Column(String(80), nullable=False)
    encrypted_key = Column(Text, nullable=False)   # base64(RSA-encrypt(AES_key, member_pubkey))
    created_at = Column(DateTime, default=datetime.now(timezone.utc))


class GroupRole(Base):
    """Custom role within a group. 'owner' and 'member' are system roles (is_system=True)."""
    __tablename__ = 'group_roles'

    id = Column(Integer, primary_key=True)
    group_id = Column(Integer, ForeignKey('groups.id'), nullable=False)
    name = Column(String(50), nullable=False)
    color = Column(String(7), default='#8B5CF6')   # hex
    permissions_json = Column(Text, default='{}')
    position = Column(Integer, default=0)           # higher = more powerful
    is_system = Column(Boolean, default=False)      # owner/member can't be deleted
    created_at = Column(DateTime, default=datetime.now(timezone.utc))


class GroupBan(Base):
    """Banned users — prevented from rejoining."""
    __tablename__ = 'group_bans'

    id = Column(Integer, primary_key=True)
    group_id = Column(Integer, ForeignKey('groups.id'), nullable=False)
    username = Column(String(80), nullable=False)
    banned_by = Column(String(80), nullable=False)
    reason = Column(Text)
    created_at = Column(DateTime, default=datetime.now(timezone.utc))


class GroupMembership(Base):
    __tablename__ = 'group_memberships'

    id = Column(Integer, primary_key=True)
    group_id = Column(Integer, ForeignKey('groups.id'), nullable=False)
    username = Column(String(80), nullable=False)
    role_id = Column(Integer, ForeignKey('group_roles.id'), nullable=True)
    joined_at = Column(DateTime, default=datetime.now(timezone.utc))


class FriendRequest(Base):
    __tablename__ = 'friend_requests'

    id = Column(Integer, primary_key=True)
    from_user = Column(String(80), nullable=False)
    to_user = Column(String(80), nullable=False)
    status = Column(String(20), default='pending')  # pending, accepted, rejected
    created_at = Column(DateTime, default=datetime.now(timezone.utc))
    responded_at = Column(DateTime)


class Friendship(Base):
    __tablename__ = 'friendships'

    id = Column(Integer, primary_key=True)
    user1 = Column(String(80), nullable=False)
    user2 = Column(String(80), nullable=False)
    created_at = Column(DateTime, default=datetime.now(timezone.utc))


class ChannelMembership(Base):
    __tablename__ = 'channel_memberships'

    id = Column(Integer, primary_key=True)
    channel_id = Column(Integer, ForeignKey('channels.id'), nullable=False)
    username = Column(String(80), nullable=False)
    is_admin = Column(Boolean, default=False)
    joined_at = Column(DateTime, default=datetime.now(timezone.utc))


class ChannelBan(Base):
    __tablename__ = 'channel_bans'

    id = Column(Integer, primary_key=True)
    channel_id = Column(Integer, ForeignKey('channels.id'), nullable=False)
    username = Column(String(80), nullable=False)
    banned_by = Column(String(80), nullable=False)
    reason = Column(Text)
    created_at = Column(DateTime, default=datetime.now(timezone.utc))


class ChannelInvite(Base):
    __tablename__ = 'channel_invites'

    id = Column(Integer, primary_key=True)
    channel_id = Column(Integer, ForeignKey('channels.id'), nullable=False)
    code = Column(String(32), unique=True, nullable=False)
    created_by = Column(String(80), nullable=False)
    expires_at = Column(DateTime)
    max_uses = Column(Integer)
    uses = Column(Integer, default=0)
    created_at = Column(DateTime, default=datetime.now(timezone.utc))


class ChannelComment(Base):
    __tablename__ = 'channel_comments'

    id = Column(Integer, primary_key=True)
    post_id = Column(Integer, ForeignKey('channel_posts.id'), nullable=False)
    author = Column(String(80), nullable=False)
    content = Column(Text)
    encrypted_message = Column(Text)
    iv = Column(String(32))
    encrypted_aes_keys_json = Column(Text)
    timestamp = Column(DateTime, default=datetime.now(timezone.utc))


class ChannelLastRead(Base):
    __tablename__ = 'channel_last_read'

    id = Column(Integer, primary_key=True)
    channel_id = Column(Integer, ForeignKey('channels.id'), nullable=False)
    username = Column(String(80), nullable=False)
    last_read_at = Column(DateTime, default=datetime.now(timezone.utc))


class GroupLastRead(Base):
    __tablename__ = 'group_last_read'

    id = Column(Integer, primary_key=True)
    group_id = Column(Integer, ForeignKey('groups.id'), nullable=False)
    username = Column(String(80), nullable=False)
    last_read_at = Column(DateTime, default=datetime.now(timezone.utc))


def init_db():
    """Create missing tables and safely add new columns (SQLite ALTER TABLE)."""
    Base.metadata.create_all(engine)
    # Safe column additions for existing DBs
    with engine.connect() as conn:
        _add_column_if_missing(conn, 'group_memberships', 'role_id', 'INTEGER')
        _add_column_if_missing(conn, 'messages', 'reply_to_message_id', 'INTEGER')
        _add_column_if_missing(conn, 'group_messages', 'reply_to_message_id', 'INTEGER')

def _add_column_if_missing(conn, table, column, col_type):
    from sqlalchemy import text
    try:
        rows = conn.execute(text(f"PRAGMA table_info({table})")).fetchall()
        existing = {r[1] for r in rows}
        if column not in existing:
            conn.execute(text(f"ALTER TABLE {table} ADD COLUMN {column} {col_type}"))
            conn.commit()
    except Exception:
        pass


# Ensure tables exist as soon as the models are imported (matches the original
# module-level create_all in websocket_app.py).
init_db()
