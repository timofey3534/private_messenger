"""Unified password hashing / verification.

Historically the codebase used Werkzeug (PBKDF2) then migrated to bcrypt.
This module is the single source of truth for hashing and verification,
used by both REST (routes/auth.py) and WebSocket (events/connection.py).

Rules:
- New passwords are always bcrypt.
- Verification tries bcrypt first, falls back to Werkzeug for legacy hashes.
- When a legacy Werkzeug hash validates, caller should upgrade it to bcrypt
  (``needs_upgrade`` flag). This keeps the DB consistent without breaking
  existing users.
"""

import bcrypt
from werkzeug.security import check_password_hash, generate_password_hash

# Werkzeug hashes start with "pbkdf2:" or "scrypt:" — bcrypt with "$2b$"
_WERKZEUG_PREFIXES = ("pbkdf2:", "scrypt:")


def hash_password(password: str) -> str:
    """Hash a plaintext password with bcrypt (new users / upgrades)."""
    return bcrypt.hashpw(password.encode("utf-8"), bcrypt.gensalt()).decode("utf-8")


def is_werkzeug_hash(stored: str) -> bool:
    return stored.startswith(_WERKZEUG_PREFIXES)


def verify_password(stored_hash: str, password: str) -> tuple[bool, bool]:
    """Verify ``password`` against ``stored_hash``.

    Returns:
        (is_valid, needs_upgrade)

    - ``is_valid`` — password matches.
    - ``needs_upgrade`` — hash was Werkzeug and should be re-hashed with bcrypt.
    """
    if not stored_hash or not password:
        return False, False

    # Try bcrypt first (current format)
    try:
        h = stored_hash.encode("utf-8") if isinstance(stored_hash, str) else stored_hash
        if bcrypt.checkpw(password.encode("utf-8"), h):
            return True, False
    except Exception:
        pass  # fall through to Werkzeug

    # Fallback: legacy Werkzeug hash
    try:
        if check_password_hash(stored_hash, password):
            return True, True  # valid but needs upgrade
    except Exception:
        pass

    return False, False


def legacy_hash_password(password: str) -> str:
    """Generate a Werkzeug hash (kept for testing legacy migration, not for new code)."""
    return generate_password_hash(password)
