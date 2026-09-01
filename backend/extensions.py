"""Shared application objects: Flask app, SocketIO, JWT, CORS and the database.

Everything here is created once at import time and imported by the event and
route modules. Keeping these in a single module avoids circular imports between
the handlers (which need ``socketio``/``app``) and the models (which need ``Base``).
"""

import logging
import os

from flask import Flask
from flask_socketio import SocketIO
from flask_jwt_extended import JWTManager
from flask_cors import CORS
from contextlib import contextmanager

from sqlalchemy import create_engine
from sqlalchemy.orm import declarative_base, sessionmaker

from . import config

# Логирование
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger('private_messenger')

# Папка для данных
os.makedirs(config.DATA_FOLDER, exist_ok=True)

# Flask app
app = Flask(__name__)
app.config['SECRET_KEY'] = config.SECRET_KEY
app.config['JWT_SECRET_KEY'] = config.JWT_SECRET_KEY
app.config['JWT_ACCESS_TOKEN_EXPIRES'] = config.JWT_ACCESS_TOKEN_EXPIRES
app.config['SQLALCHEMY_DATABASE_URI'] = config.DATABASE_URL

# Extensions
jwt = JWTManager(app)
CORS(app, origins=config.CORS_ORIGINS)
socketio = SocketIO(
    app,
    cors_allowed_origins=config.CORS_ORIGINS,
    logger=True,
    engineio_logger=True,
    async_mode=config.SOCKETIO_ASYNC_MODE,
)

# Database (use the same DSN as the Flask config)
engine = create_engine(config.DATABASE_URL, pool_pre_ping=True)
Base = declarative_base()
Session = sessionmaker(bind=engine)


@contextmanager
def session_scope():
    """Provide a transactional scope that always closes the session.

    Usage:
        with session_scope() as session:
            session.add(obj)

    Commits on success, rolls back on exception, always closes.
    For read-only handlers that manage commit explicitly, use
    ``Session()`` with ``try/finally: session.close()`` or
    ``with session_scope() as s:`` and avoid extra ``commit()``.
    """
    session = Session()
    try:
        yield session
        session.commit()
    except Exception:
        session.rollback()
        raise
    finally:
        session.close()
