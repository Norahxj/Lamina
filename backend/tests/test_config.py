import logging
import os
import sys
from contextlib import contextmanager
from importlib import import_module
from unittest.mock import patch

import pytest
from fastapi.testclient import TestClient
from sqlalchemy.exc import OperationalError

from app.config import settings_from_env


VALID = {
    "LAMINA_ENV": "production",
    "DB_USER": "test_user",
    "DB_PASSWORD": "fake_password",
    "DB_HOST": "db.example.org",
    "DB_PORT": "5432",
    "DB_NAME": "test_db",
    "LAMINA_CORS_ORIGINS": "https://lamina.example.org",
    "PGSSLMODE": "require",
}


def test_valid_production_settings():
    settings = settings_from_env(VALID)
    assert settings.production is True
    assert settings.docs_enabled is False
    assert settings.origins == ("https://lamina.example.org",)
    assert settings.database_url.drivername == "postgresql+psycopg"
    assert VALID["DB_PASSWORD"] not in repr(settings)
    assert VALID["DB_HOST"] not in repr(settings)


@pytest.mark.parametrize("changes", [
    {"LAMINA_CORS_ORIGINS": "http://lamina.example.org"},
    {"LAMINA_CORS_ORIGINS": "https://localhost"},
    {"LAMINA_CORS_ORIGINS": "*"},
    {"LAMINA_CORS_ORIGINS": ""},
    {"LAMINA_CORS_ORIGINS": "https://lamina.example.org,http://localhost:5173"},
    {"LAMINA_CORS_ORIGINS": "https://*.example.org"},
    {"LAMINA_CORS_ORIGINS": "https://lamina.example.org/path"},
    {"LAMINA_CORS_ORIGINS": "https://lamina.example.org:65536"},
    {"LAMINA_CORS_ORIGINS": "https://user@lamina.example.org"},
    {"LAMINA_CORS_ORIGINS": "https://127.0.0.1"},
    {"LAMINA_CORS_ORIGINS": "https://[::1]"},
    {"LAMINA_ENV": "prodution"},
    {"LAMINA_ENABLE_DOCS": "yes"},
    {"LAMINA_ENABLE_DOCS": ""},
    {"PGSSLMODE": "disable"},
    {"PGSSLMODE": "prefer"},
    {"DB_PASSWORD": ""},
    {"DB_PORT": "0"},
    {"DB_PORT": "65536"},
    {"DB_PORT": "not-a-number"},
    {"DB_HOST": "/var/run/postgresql"},
    {"DB_HOST": "postgresql://db.example.org"},
])
def test_invalid_production_settings(changes):
    with pytest.raises(ValueError) as error:
        settings_from_env({**VALID, **changes})
    assert VALID["DB_PASSWORD"] not in str(error.value)
    assert VALID["DB_HOST"] not in str(error.value)


@pytest.mark.parametrize("key", [
    "DB_USER", "DB_PASSWORD", "DB_HOST", "DB_PORT", "DB_NAME", "LAMINA_CORS_ORIGINS",
])
def test_missing_production_setting(key):
    env = VALID.copy()
    del env[key]
    with pytest.raises(ValueError, match=key):
        settings_from_env(env)


@pytest.mark.parametrize("mode", [None, "verify-ca", "verify-full"])
def test_production_tls(mode):
    env = VALID.copy()
    if mode is None:
        del env["PGSSLMODE"]
    else:
        env["PGSSLMODE"] = mode
    query = settings_from_env(env).database_url.query
    assert query["sslmode"] == (mode or "require")
    assert query["gssencmode"] == "disable"


@contextmanager
def production_client(**overrides):
    with (
        patch.dict(os.environ, {**VALID, **overrides}, clear=True),
        patch.dict(sys.modules),
        patch.object(logging.getLogger("uvicorn.access"), "disabled", False),
        patch("dotenv.load_dotenv", side_effect=AssertionError("Unexpected dotenv load")),
        patch("sqlalchemy.create_engine") as create_engine,
    ):
        from app.main import app

        with TestClient(app) as client:
            yield client, create_engine


def test_production_startup_and_cors():
    origins = "https://Lamina.example.org:443, https://beta.example.org:8443"
    with production_client(LAMINA_CORS_ORIGINS=origins) as (client, create_engine):
        options = create_engine.call_args.kwargs
        assert options["hide_parameters"] is True
        assert options["connect_args"]["options"] == "-c statement_timeout=5000"
        assert logging.getLogger("uvicorn.access").disabled
        for origin in ("https://lamina.example.org", "https://beta.example.org:8443"):
            response = client.get("/health", headers={"Origin": origin})
            assert response.headers["access-control-allow-origin"] == origin
        for origin in (
            "http://localhost:5173", "https://beta.example.org", "https://other.example.org",
        ):
            response = client.get("/health", headers={"Origin": origin})
            assert "access-control-allow-origin" not in response.headers
        create_engine.return_value.connect.assert_not_called()


@pytest.mark.parametrize("overrides,status", [
    ({}, 404), ({"LAMINA_ENABLE_DOCS": "false"}, 404), ({"LAMINA_ENABLE_DOCS": "true"}, 200),
])
def test_production_docs(overrides, status):
    with production_client(**overrides) as (client, create_engine):
        for path in ("/docs", "/redoc", "/openapi.json", "/docs/oauth2-redirect"):
            assert client.get(path).status_code == status
        create_engine.return_value.connect.assert_not_called()


@pytest.mark.parametrize("failure,status,message", [
    (OperationalError("SELECT private_sql", None, Exception("private detail")),
     503, "Catalog unavailable"),
    (TimeoutError("private backend path"), 503, "Catalog unavailable"),
    (RuntimeError("private internal error"), 500, "Internal server error"),
])
def test_production_failures_are_sanitized(caplog, failure, status, message):
    with production_client() as (client, create_engine):
        create_engine.return_value.connect.side_effect = failure
        origin = VALID["LAMINA_CORS_ORIGINS"]
        response = client.get("/plants/?search=private_term", headers={"Origin": origin})
        assert response.status_code == status
        assert response.json() == {"detail": message}
        assert response.headers["access-control-allow-origin"] == origin
        assert client.get("/health").json() == {"status": "healthy"}
    assert f"HTTP {status}" in caplog.text
    assert "private" not in caplog.text and "Traceback" not in caplog.text
    assert all(record.exc_info is None for record in caplog.records)


def test_production_readiness_and_validation():
    with production_client() as (client, create_engine):
        engine = create_engine.return_value
        for path in ("/plants/private-id", "/plants/?lang=private-lang"):
            response = client.get(path)
            assert response.status_code == 422
            assert "private" not in response.text
        engine.connect.assert_not_called()
        engine.connect.return_value.__enter__.return_value.execute.return_value.scalar_one.return_value = True
        assert client.get("/ready").json() == {"status": "ready"}
        engine.connect.side_effect = OperationalError(None, None, Exception("private detail"))
        response = client.get("/ready")
        assert response.status_code == 503
        assert response.json() == {"status": "unavailable"}


def test_local_development_origin():
    settings = settings_from_env({
        "LAMINA_ENV": "development",
        "LAMINA_CORS_ORIGINS": "http://localhost:5173",
    })
    assert settings.production is False
    assert settings.docs_enabled is True
    assert settings.origins == ("http://localhost:5173",)
    assert settings.database_url.host == "localhost"
    assert settings.database_url.port == 5432
    assert not settings.database_url.query
    assert not settings_from_env({}).origins


@pytest.mark.parametrize("missing", ["DB_USER", "DB_PASSWORD", "DB_NAME"])
def test_local_startup_requires_existing_database_settings(missing):
    env = {key: VALID[key] for key in ("DB_USER", "DB_PASSWORD", "DB_NAME") if key != missing}
    with (
        patch.dict(os.environ, env, clear=True),
        patch.dict(sys.modules),
        patch("dotenv.load_dotenv") as load_local,
        patch("sqlalchemy.create_engine") as create_engine,
    ):
        with pytest.raises(ValueError, match=missing):
            import_module("app.database")
        load_local.assert_called_once()
        create_engine.assert_not_called()
