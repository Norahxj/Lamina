import os
from pathlib import Path

from dotenv import load_dotenv
from sqlalchemy import create_engine, text
from sqlalchemy.exc import SQLAlchemyError

if __package__:
    from .config import production_mode, settings_from_env
else:  # Also support the existing python app/database.py diagnostic.
    from config import production_mode, settings_from_env

# Hosted deployments must set LAMINA_ENV in the process before startup.
if not production_mode(os.environ):
    load_dotenv(Path(__file__).resolve().parent.parent / ".env")
    # Preserve the original local startup requirements. Missing keys must
    # never redirect a connection to implicit libpq user or database defaults.
    for key in ("DB_USER", "DB_PASSWORD", "DB_NAME"):
        if key not in os.environ:
            raise ValueError(f"Missing database setting: {key}")

settings = settings_from_env(os.environ)
timeouts = {}
if settings.production:
    # Bound queries and lock waits on API connections only.
    timeouts = {
        "pool_timeout": 2,
        "connect_args": {"connect_timeout": 3, "options": "-c statement_timeout=5000"},
    }

engine = create_engine(
    settings.database_url,
    pool_pre_ping=True,
    hide_parameters=True,
    **timeouts,
)


def test_connection():
    """Local diagnostic. Do not print connection details or exception text."""
    try:
        with engine.connect() as connection:
            connection.execute(text("SELECT 1 FROM plants LIMIT 1"))
    except (SQLAlchemyError, OSError):
        raise SystemExit("Database connection failed") from None
    print("Database connection successful!")


if __name__ == "__main__":
    test_connection()
