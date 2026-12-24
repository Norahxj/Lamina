# Lamina catalog API

Run the commands below from `backend/` in a dedicated Python 3.13 virtual
environment. The proposed production interpreter is pinned to **3.13.18**
in `.python-version`.

## Local Flutter Web development

`requirements-dev.txt` includes the runtime packages from `requirements.txt`
plus pytest, the HTTP test client and the reload watcher. In PowerShell, use
your existing local PostgreSQL settings and start the API with reload enabled.

```powershell
python -m pip install -r requirements-dev.txt
$env:LAMINA_ENV = 'development'
$env:LAMINA_CORS_ORIGINS = "http://localhost:5173,http://127.0.0.1:5173"
python -m uvicorn app.main:app --reload --host 127.0.0.1 --port 8001
```

Development is the default when `LAMINA_ENV` is unset. It loads local
`backend/.env` settings without overriding process variables. Local startup
requires `DB_USER`, `DB_PASSWORD` and `DB_NAME`. The local defaults for `DB_HOST` and
`DB_PORT` are `localhost` and `5432`. CORS is off when no origins are supplied.
See the [Flutter instructions](../frontend/README.md) for running the browser
at `http://localhost:5173`. API docs are at `http://127.0.0.1:8001/docs`.

## Proposed production configuration

Set these variables in the backend process before startup. Store database
credentials in the host's secret manager. Keep them out of source control,
logs and Flutter builds.

| Variable | Production setting |
| --- | --- |
| `LAMINA_ENV` | Set to `production` to skip local dotenv loading and enforce startup checks. Unknown modes fail startup. |
| `DB_HOST`, `DB_PORT` | Required single PostgreSQL hostname or IP address and a port from 1 to 65535. Socket paths and connection URLs are rejected. |
| `DB_NAME`, `DB_USER`, `DB_PASSWORD` | Required individual PostgreSQL settings. Use a role with read access to the catalog. |
| `LAMINA_CORS_ORIGINS` | Required comma-separated list of exact HTTPS frontend origins with DNS names and optional ports. No wildcards, IP literals, localhost, paths or trailing slashes. Only GET is allowed across origins. |
| `PGSSLMODE` | Defaults to `require` for encrypted connections. Also accepts `verify-ca` and `verify-full`. Prefer `verify-full` with a trusted CA and a matching database hostname. |
| `PORT` | Listener port supplied by the host for the start command below. Separate from `DB_PORT`. |

For certificate verification, configure the trusted root bundle for libpq
(for example via `PGSSLROOTCERT`). See [PostgreSQL TLS verification](https://www.postgresql.org/docs/current/libpq-ssl.html).
The browser origin belongs in `LAMINA_CORS_ORIGINS`. The public HTTPS API URL
belongs in the [Flutter build](../frontend/README.md#production-web-build).
CORS does not restrict direct API clients.

Use `backend/` as the service root. Install only the runtime dependencies in
a clean environment and check the result.

```bash
python -m pip install -r requirements.txt
python -m pip check
```

On a host that provides `PORT` and terminates HTTPS, use this start command.

```bash
python -m uvicorn app.main:app --host 0.0.0.0 --port "$PORT" --workers 1 --no-access-log
```

These commands assume an existing catalog. They do not create or seed a database.

## Health checks

| GET path | Purpose | Expected response |
| --- | --- | --- |
| `/health` | Process liveness, independent of PostgreSQL | HTTP 200 `{"status":"healthy"}` |
| `/ready` | Traffic readiness, one read-only catalog query | HTTP 200 `{"status":"ready"}` or HTTP 503 `{"status":"unavailable"}` |

Readiness requires at least one plant and read access to all nine tables used
by the catalog routes. Related tables may be empty. A failed connection, missing
table or empty plant list returns the same generic 503. A successful check
does not certify the botanical content.

## Catalog

All catalog routes accept `lang=ar` (default) or `lang=en`. Missing plant
translations fall back to the base plant fields. Invalid UUIDs or languages
return HTTP 422. Unknown plant IDs return HTTP 404.

| GET path | Response |
| --- | --- |
| `/plants/?search=Sidr` | Plant list with optional scientific or common name search across languages |
| `/plants/traits/options` | Language, trait count and grouped distinct values currently assigned to plants |
| `/plants/search/by-traits?leaf_color=green&plant_type=tree` | Plants matching all supplied filters |
| `/plants/{plant_id}` | Language and a single `plant` with catalog fields, images and distributions |
| `/plants/{plant_id}/traits` | Localized traits assigned to one plant |

For example, a group in the `traits` array from `/plants/traits/options?lang=en`
looks like this.

```json
{
  "trait_name": "leaf_color",
  "trait_label": "Leaf color",
  "values": [{"value_code": "green", "value_label": "Green"}]
}
```

Display labels fall back to codes. Send codes as filter values. Search supports
`leaf_color`, `flower_color`, `leaf_shape` and `plant_type`.

Each entry in `plant.images` contains `id`, `image_url`, `image_type` and
`attribution`. Each entry in `plant.distributions` contains `region_id`,
localized `region_name`, `occurrence_status`, `source` and `last_verified`.
Both arrays are empty when no corresponding rows exist.

## Tests

Install `requirements-dev.txt` and run `python -m pytest -q`. Configuration
tests use synthetic settings and a mocked engine. Catalog and readiness tests
use in-memory SQLite fixtures with adapted UUID casts and `ILIKE`. The suite
does not require a live PostgreSQL database.
