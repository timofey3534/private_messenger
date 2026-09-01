import os
import sys
from sqlalchemy import text, inspect

# Canonical backend engine — was broken (import flask_app). Fixed to backend.extensions.
try:
    from backend.extensions import engine
    from backend.models import init_db  # noqa: F401 ensure models are imported
except ImportError:
    # Fallback for running from project root without package context
    sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
    from backend.extensions import engine  # type: ignore[no-redef]


def truncate_all_tables() -> None:
    """Truncate all tables in the configured database.

    Keeps schema intact while removing all data and resetting
    AUTO_INCREMENT counters. For SQLite uses DELETE + vacuum;
    for MySQL uses TRUNCATE with FK checks disabled.
    """
    # Detect dialect
    dialect = engine.dialect.name
    connection = engine.connect()
    try:
        inspector = inspect(engine)
        table_names = inspector.get_table_names()
        if not table_names:
            print("No tables to truncate.")
            return

        if dialect == "sqlite":
            # SQLite: DELETE FROM + reset sqlite_sequence
            for table_name in table_names:
                connection.execute(text(f'DELETE FROM "{table_name}"'))
            # Reset autoincrement
            try:
                connection.execute(text("DELETE FROM sqlite_sequence"))
            except Exception:
                pass
            connection.commit()
        else:
            # MySQL / others: TRUNCATE with FK checks disabled
            connection.execute(text("SET FOREIGN_KEY_CHECKS = 0"))
            for table_name in table_names:
                connection.execute(text(f"TRUNCATE TABLE `{table_name}`"))
            connection.execute(text("SET FOREIGN_KEY_CHECKS = 1"))
            connection.commit()
    finally:
        connection.close()


def main() -> None:
    # Safety guard: require explicit confirmation to avoid accidental wipes
    if os.getenv("NUKE_DB") != "1":
        print("Refusing to clear database. Set NUKE_DB=1 to proceed.")
        sys.exit(2)

    try:
        truncate_all_tables()
        print("Database cleared (all tables truncated).")
    except Exception as exc:
        print(f"Failed to clear database: {exc}")
        sys.exit(1)


if __name__ == "__main__":
    main()
