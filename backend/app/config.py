"""Validate settings without connecting to PostgreSQL or logging supplied values."""

import re
from collections.abc import Mapping
from dataclasses import dataclass, field
from ipaddress import ip_address

from sqlalchemy.engine import URL


@dataclass(frozen=True)
class Settings:
    production: bool
    docs_enabled: bool
    origins: tuple[str, ...]
    database_url: URL = field(repr=False)
    origin_token: bytes | None = field(repr=False, default=None)
    plantnet_api_key: str | None = field(repr=False, default=None)


def production_mode(env: Mapping[str, str]) -> bool:
    mode = env.get("LAMINA_ENV", "development").strip().lower()
    if mode not in {"development", "production"}:
        raise ValueError("LAMINA_ENV must be development or production")
    # Render sets RENDER=true. Never silently use development defaults there,
    # even before the local dotenv loader would run.
    if env.get("RENDER") == "true" and mode != "production":
        raise ValueError("Render requires LAMINA_ENV=production")
    return mode == "production"


# Match browser origins only, without credentials, paths, wildcards or queries.
_HTTPS_ORIGIN = re.compile(r"https://([a-z0-9.-]+)(?::([0-9]{1,5}))?", re.I | re.ASCII)
_DNS_LABEL = re.compile(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?")


def _validate_db_host(host: str) -> None:
    # libpq ignores sslmode for sockets. Allow one TCP host, including
    # provider-internal DNS names that may have only a single label.
    try:
        ip_address(host)
        return
    except ValueError:
        pass
    labels = host.lower().split(".")
    if len(host) > 253 or not all(_DNS_LABEL.fullmatch(label) for label in labels):
        raise ValueError("DB_HOST must be a single hostname or IP address")


def _production_origin(origin: str) -> str:
    message = "LAMINA_CORS_ORIGINS requires explicit HTTPS origins with DNS names"
    match = _HTTPS_ORIGIN.fullmatch(origin)
    if not match:
        raise ValueError(message)
    host = match[1].lower()
    labels = host.split(".")
    port = int(match[2] or "443")
    if (
        len(host) > 253
        or len(labels) < 2
        or not all(_DNS_LABEL.fullmatch(label) for label in labels)
        or not labels[-1][0].isalpha()
        or labels[-1] == "localhost"
        or not 1 <= port <= 65535
    ):
        raise ValueError(message)
    return f"https://{host}" if port == 443 else f"https://{host}:{port}"


def settings_from_env(env: Mapping[str, str]) -> Settings:
    production = production_mode(env)
    docs = env.get("LAMINA_ENABLE_DOCS", "false" if production else "true").strip().lower()
    if docs not in {"true", "false"}:
        raise ValueError("LAMINA_ENABLE_DOCS must be true or false")

    origins = tuple(s.strip() for s in env.get("LAMINA_CORS_ORIGINS", "").split(","))
    origin_token = None
    if production:
        token = env.get("LAMINA_ORIGIN_TOKEN", "")
        if not re.fullmatch(r"[0-9a-f]{64}", token) or len(set(token)) == 1:
            raise ValueError("LAMINA_ORIGIN_TOKEN requires 32 random bytes in lowercase hex")
        origin_token = token.encode("ascii")
        required = ("DB_USER", "DB_PASSWORD", "DB_HOST", "DB_PORT", "DB_NAME")
        missing = [name for name in required if not env.get(name, "").strip()]
        if missing:
            raise ValueError("Missing database settings: " + ", ".join(missing))
        _validate_db_host(env["DB_HOST"])
        origins = tuple(_production_origin(origin) for origin in origins)
    else:
        origins = tuple(filter(None, origins))
        if "*" in origins:
            raise ValueError("LAMINA_CORS_ORIGINS requires explicit origins")

    port = env.get("DB_PORT", "5432")
    if not re.fullmatch(r"[0-9]{1,5}", port) or not 1 <= int(port) <= 65535:
        raise ValueError("DB_PORT must be an integer from 1 to 65535")

    query = {}
    if production:
        sslmode = env.get("PGSSLMODE", "require")
        if sslmode not in {"require", "verify-ca", "verify-full"}:
            raise ValueError("PGSSLMODE must require TLS in production")
        # Without this, libpq can prefer GSS encryption over the TLS policy.
        query = {"sslmode": sslmode, "gssencmode": "disable"}

    url = URL.create(
        drivername="postgresql+psycopg",
        username=env.get("DB_USER"),
        password=env.get("DB_PASSWORD"),
        host=env.get("DB_HOST", "localhost"),
        port=int(port),
        database=env.get("DB_NAME"),
        query=query,
    )
    return Settings(
        production=production, docs_enabled=docs == "true", origins=origins,
        database_url=url, origin_token=origin_token,
        plantnet_api_key=env.get("PLANTNET_API_KEY", "").strip() or None,
    )
