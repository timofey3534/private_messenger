"""Environment-driven configuration for the backend.

All values are read from environment variables with sensible defaults so the
server runs locally without extra setup while staying configurable in Docker.
"""

import os
from datetime import timedelta

# Where the SQLite database lives (Docker volume mounts /app/data).
DATA_FOLDER = os.getenv('DATA_FOLDER', '/app/data')

SECRET_KEY = os.getenv('SECRET_KEY', 'your-secret-key-here')
JWT_SECRET_KEY = os.getenv('JWT_SECRET_KEY', 'jwt-secret-string')
JWT_ACCESS_TOKEN_EXPIRES = timedelta(days=30)

CORS_ORIGINS = os.getenv('CORS_ORIGINS', '*')
SOCKETIO_ASYNC_MODE = os.getenv('SOCKETIO_ASYNC_MODE', 'threading')

# Prefer DATABASE_URL env (e.g. mysql+pymysql://user:pass@host:3306/db). Fallback to SQLite.
DB_PATH = os.path.join(DATA_FOLDER, 'private_messenger.db')
DATABASE_URL = os.getenv('DATABASE_URL', f'sqlite:///{DB_PATH}')

SERVER_HOST = os.getenv('HOST', '0.0.0.0')
SERVER_PORT = int(os.getenv('PORT', '38237'))
