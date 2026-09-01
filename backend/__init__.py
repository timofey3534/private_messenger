"""Private Messenger backend package.

The Flask + SocketIO server, split into focused modules:

- ``config``      — environment-driven configuration values.
- ``extensions``  — the Flask app, SocketIO, JWT, CORS and the SQLAlchemy engine/Session.
- ``models``      — SQLAlchemy ORM models.
- ``state``       — in-memory connection registry (``connected_users`` / ``user_rooms``).
- ``events``      — SocketIO event handlers, grouped by domain.
- ``routes``      — REST endpoints, grouped by domain.
- ``app``         — wires everything together and exposes :func:`app.main`.
"""
