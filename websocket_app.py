"""Backwards-compatible entry point.

The server implementation now lives in the ``backend/`` package, split into
focused modules (see ``backend/__init__.py``). This shim keeps the documented
entry point working — ``python websocket_app.py`` — and preserves WSGI/ASGI
references such as ``websocket_app:app`` and ``websocket_app:socketio``.
"""

from backend.app import app, socketio, main  # noqa: F401  (re-exported for WSGI servers)

if __name__ == '__main__':
    main()
