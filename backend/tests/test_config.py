import os
import sys
from importlib import import_module
from unittest.mock import patch

import pytest
from fastapi.testclient import TestClient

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


def test_production_startup_and_cors():
    env = {
        **VALID,
        "LAMINA_CORS_ORIGINS": "https://Lamina.example.org:443, https://beta.example.org:8443",
    }
    with (
        patch.dict(os.environ, env, clear=True),
        patch.dict(sys.modules),
        patch("dotenv.load_dotenv", side_effect=AssertionError("Unexpected dotenv load")),
        patch("sqlalchemy.create_engine") as create_engine,
    ):
        from app.main import app

        assert create_engine.call_args.kwargs["hide_parameters"] is True
        with TestClient(app) as client:
            for origin in ("https://lamina.example.org", "https://beta.example.org:8443"):
                response = client.get("/health", headers={"Origin": origin})
                assert response.headers["access-control-allow-origin"] == origin
            for origin in (
                "http://localhost:5173", "https://beta.example.org", "https://other.example.org",
            ):
                response = client.get("/health", headers={"Origin": origin})
                assert "access-control-allow-origin" not in response.headers
        create_engine.return_value.connect.assert_not_called()


def test_local_development_origin():
    settings = settings_from_env({
        "LAMINA_ENV": "development",
        "LAMINA_CORS_ORIGINS": "http://localhost:5173",
    })
    assert settings.production is False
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
