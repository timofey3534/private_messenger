#!/usr/bin/env python3
"""
DEPRECATED shim — use ``backend.models.init_db()`` instead.

This file duplicated all ORM models with ``flask_sqlalchemy`` and drifted from
``backend/models.py`` (SQLAlchemy 2.x + ``backend.extensions``). It is kept
only for backward compatibility and will be removed.

New code should do::

    from backend.models import init_db
    init_db()
"""

import warnings
import os

warnings.warn(
    "init_db.py is deprecated — use backend.models.init_db() or backend.app.main()",
    DeprecationWarning,
    stacklevel=2,
)

# Delegate to the canonical implementation.
from backend.models import init_db as _init_db  # noqa: E402
from backend.extensions import Session  # noqa: E402
from backend.models import User  # noqa: E402


def create_tables():
    """Create tables via the canonical backend (kept for compatibility)."""
    print("🗄️  Создание базы данных (делегировано в backend.models.init_db)...")
    _init_db()
    print("✅ Таблицы созданы через backend.models")
    create_test_user()
    print("🎉 База готова.")


def create_test_user():
    """Create testuser/testpass123 if missing (uses backend Session)."""
    try:
        session = Session()
        try:
            existing = session.query(User).filter_by(username="testuser").first()
            if existing:
                print("👤 Тестовый пользователь уже существует")
                return
            # werkzeug hash is available; keep it simple for legacy script
            from werkzeug.security import generate_password_hash

            test_user = User(
                username="testuser",
                password_hash=generate_password_hash("testpass123"),
                public_key="test-public-key-placeholder",
            )
            session.add(test_user)
            session.commit()
            print("👤 Создан тестовый пользователь: testuser / testpass123")
        finally:
            session.close()
    except Exception as e:
        print(f"❌ Ошибка создания тестового пользователя: {e}")
        try:
            session.rollback()
        except Exception:
            pass


if __name__ == "__main__":
    print("🚀 Инициализация базы данных Private Messenger (deprecated shim)")
    print("=" * 50)
    db_file = os.path.join(os.path.dirname(__file__), "private_messenger.db")
    # Also check Docker path
    from backend.config import DATA_FOLDER

    docker_db = os.path.join(DATA_FOLDER, "private_messenger.db")
    if os.path.exists(db_file) or os.path.exists(docker_db):
        response = input("⚠️  Файл БД уже существует. Пересоздать? (y/N): ")
        if response.lower() != "y":
            print("❌ Операция отменена")
            raise SystemExit(0)
        # Do not drop here — backend init is create_all (non-destructive)
        print("ℹ️  Используется create_all — существующие данные сохранены.")

    create_tables()
    print("\n📋 Следующие шаги:")
    print("1. Запустите сервер: python -m backend.app")
    print("2. Или через shim: python websocket_app.py")
