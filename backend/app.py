"""Application assembly and entry point.

Importing this module wires the whole server together:
1. ``extensions`` builds the Flask app, SocketIO, JWT, CORS and the DB engine.
2. ``models`` defines the ORM tables (and creates them on import).
3. ``events`` / ``routes`` register every SocketIO handler and REST endpoint.

Run with ``python -m backend.app`` (or via the root ``websocket_app.py`` shim).
"""

from . import config
from .extensions import app, socketio, logger
from .models import init_db

# Importing these packages registers all SocketIO handlers and REST routes.
from . import events   # noqa: F401
from . import routes   # noqa: F401


def main():
    """Create tables (idempotent) and start the SocketIO server."""
    try:
        init_db()
        logger.info("Database tables created/verified successfully")
    except Exception as e:
        logger.error(f"Error creating database tables: {e}")

    socketio.run(
        app,
        host=config.SERVER_HOST,
        port=config.SERVER_PORT,
        debug=False,
        allow_unsafe_werkzeug=True,
    )


if __name__ == '__main__':
    main()
