import os

from sqlalchemy import Engine, create_engine
from sqlalchemy.pool import NullPool

REQUIRED = ("PGHOST", "PGDATABASE", "PGUSER")


def postgres_engine() -> Engine:
    missing = [name for name in REQUIRED if not os.environ.get(name)]
    if missing:
        raise SystemExit("Missing PostgreSQL settings: " + ", ".join(missing))
    return create_engine(
        "postgresql+psycopg://",
        connect_args={"sslmode": os.environ.get("PGSSLMODE", "verify-full")},
        hide_parameters=True,
        poolclass=NullPool,
    )
