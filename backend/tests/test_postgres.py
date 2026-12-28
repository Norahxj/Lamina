import os
import sys
from pathlib import Path
from unittest.mock import patch
from uuid import uuid4

import psycopg
import pytest
from alembic import command
from alembic.config import Config
from fastapi.testclient import TestClient
from sqlalchemy.exc import OperationalError, ProgrammingError

DATABASE = Path(__file__).resolve().parents[2] / "database"
ALEMBIC = Config(DATABASE / "alembic.ini")

pytestmark = pytest.mark.skipif(
    not os.environ.get("PGHOST"), reason="Set PGHOST to run the PostgreSQL tests"
)


@pytest.fixture
def database(monkeypatch):
    monkeypatch.syspath_prepend(DATABASE)
    name = f"lamina_test_{uuid4().hex[:12]}"
    with psycopg.connect(autocommit=True) as server:
        server.execute(f"CREATE DATABASE {name}")
        monkeypatch.setenv("PGDATABASE", name)
        yield name
        server.execute(f"DROP DATABASE {name} WITH (FORCE)")


@pytest.fixture
def client(database, monkeypatch):
    from postgres import postgres_engine
    from sample_data import load_sample_data

    command.upgrade(ALEMBIC, "head")
    with postgres_engine().begin() as connection:
        load_sample_data(connection)

    monkeypatch.setenv("LAMINA_ENV", "development")
    monkeypatch.setenv("DB_HOST", os.environ["PGHOST"])
    monkeypatch.setenv("DB_PORT", os.environ.get("PGPORT", "5432"))
    monkeypatch.setenv("DB_NAME", database)
    monkeypatch.setenv("DB_USER", os.environ["PGUSER"])
    monkeypatch.setenv("DB_PASSWORD", os.environ.get("PGPASSWORD", ""))
    with patch.dict(sys.modules):
        from app.main import app, engine

        with TestClient(app) as session:
            yield session
        engine.dispose()


def create_unversioned_catalog():
    from beta_plan import load_plan

    with psycopg.connect() as connection:
        for sql in load_plan().values():
            connection.execute(sql, prepare=False)


def plant_names():
    with psycopg.connect() as connection:
        rows = connection.execute("SELECT scientific_name FROM plants ORDER BY 1")
        return [name for (name,) in rows]


def test_catalog_queries(client):
    assert client.get("/ready").json() == {"status": "ready"}

    found = client.get("/plants/", params={"search": "السدر"}).json()
    assert [plant["scientific_name"] for plant in found["plants"]] == ["Ziziphus spina-christi"]
    assert client.get("/plants/", params={"search": "SIDR", "lang": "en"}).json()["count"] == 1

    trees = client.get("/plants/search/by-traits", params={"plant_type": "tree"}).json()
    assert trees["count"] == 2
    assert client.get("/plants/traits/options").json()["count"] == 4

    plant_id = found["plants"][0]["id"]
    assert client.get(f"/plants/{plant_id}").json()["plant"]["images"] == []
    assert client.get(f"/plants/{plant_id}/traits").json()["count"] == 4
    assert client.get(f"/plants/{uuid4()}").status_code == 404


def test_existing_catalog_keeps_its_data(database):
    create_unversioned_catalog()
    before = plant_names()

    command.stamp(ALEMBIC, "0001")
    command.upgrade(ALEMBIC, "head")

    assert len(before) == 3
    assert plant_names() == before


def test_unstamped_catalog_is_left_unchanged(database):
    create_unversioned_catalog()
    before = plant_names()

    with pytest.raises(ProgrammingError, match="already exists"):
        command.upgrade(ALEMBIC, "head")

    assert plant_names() == before
    with psycopg.connect() as connection:
        assert connection.execute("SELECT to_regclass('alembic_version')").fetchone() == (None,)


def test_unencrypted_server_is_refused_by_default(database, monkeypatch):
    monkeypatch.delenv("PGSSLMODE")

    with pytest.raises(OperationalError):
        command.upgrade(ALEMBIC, "head")
