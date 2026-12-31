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
python -m uvicorn app.main:app --reload --host 127.0.0.1 --port 8001 --no-access-log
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
| `LAMINA_ENV` | Set to `production` to skip local dotenv loading and enforce startup checks. Unknown modes fail startup. When Render sets `RENDER=true`, development and an unset mode also fail before dotenv loading. |
| `LAMINA_ORIGIN_TOKEN` | Required in production. Use 32 cryptographically random bytes encoded as 64 lowercase hex characters, shared only with the Worker via separate secret stores. No default. |
| `LAMINA_ENABLE_DOCS` | Optional. Defaults to `false` in production and `true` in development. Only `true` and `false` are accepted, case-insensitively. |
| `DB_HOST`, `DB_PORT` | Required single PostgreSQL hostname or IP address and a port from 1 to 65535. Socket paths and connection URLs are rejected. |
| `DB_NAME`, `DB_USER`, `DB_PASSWORD` | Required individual PostgreSQL settings. Use a role with read access to the catalog. |
| `LAMINA_CORS_ORIGINS` | Required comma-separated list of exact HTTPS frontend origins with DNS names and optional ports. No wildcards, IP literals, localhost, paths or trailing slashes. GET and POST are allowed across origins. |
| `PGSSLMODE` | Defaults to `require` for encrypted connections. Also accepts `verify-ca` and `verify-full`. Prefer `verify-full` with a trusted CA and a matching database hostname. |
| `PLANTNET_API_KEY` | Secret key from a [Pl@ntNet API account](https://my.plantnet.org). Without it, photo identification returns 503 and the catalog keeps working. |
| `PORT` | Listener port supplied by the host for the start command below. Separate from `DB_PORT`. |

For certificate verification, configure the trusted root bundle for libpq
(for example via `PGSSLROOTCERT`). See [PostgreSQL TLS verification](https://www.postgresql.org/docs/current/libpq-ssl.html).
The browser origin belongs in `LAMINA_CORS_ORIGINS`. The public HTTPS API URL
belongs in the [Flutter build](../frontend/README.md#production-web-build).
For the hosted beta use the [same-origin Worker](../worker/README.md)
and set `LAMINA_CORS_ORIGINS=https://lamina-beta.lamina-n.workers.dev`.
The browser never supplies the origin credential.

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

These commands assume an [existing catalog](../database/README.md). They do not create or seed a database.

## Email-verified beta safeguards

The production service accepts an anonymous, query-free `GET /health` for
Render liveness probes. Treat this generic response as public. Every other
HTTP request needs exactly one `X-Lamina-Origin-Token` header matching the
server secret, including `/ready`, the root, redirects and any future routes.
Missing, duplicate or incorrect credentials return the same 403 before
validation, CORS or database work. Authenticated requests are GET-only,
except `POST /plants/identify`. Production GETs with declared bodies are rejected with 413. Responses
specify private, no-store caching.

Only the trusted Worker and a controlled operator readiness probe should have
this credential. An allowed CORS origin grants no access. The Worker
admits anyone with a confirmed Firebase account.
The origin token authenticates the forwarding service. Local development
keeps direct GET requests and CORS preflights.

### API documentation

Development serves `/docs`, `/redoc` and `/openapi.json`. Authenticated
production requests receive 404 for these routes and the Swagger OAuth
redirect by default. Even if `LAMINA_ENABLE_DOCS=true`, the origin gate
still applies. The Worker has no routes to the docs. Restart after changes.

### Request limits and errors

| Input | Limit | Rejection |
| --- | --- | --- |
| `search` | 1–255 Unicode characters when present | 422 |
| Each of `leaf_color`, `flower_color`, `leaf_shape`, `plant_type`, `habitat` | 1–150 Unicode characters when present | 422 |
| Encoded query string | 8,192 bytes | 414 |
| Query parameters | Up to 16 fields, each key once, valid percent escapes | 400 |

Omit unused filters. Blank values, control characters and invalid UTF-8
replacement characters in search or trait values are rejected before a
catalog query. Field validation errors retain the location and constraint
without returning the supplied input. Catalog database failures return a
generic 503. Other unexpected handler failures return a generic 500.

Production waits up to 2 seconds for a pooled connection, uses a 3-second
connection timeout and sets a 5-second [PostgreSQL statement timeout](https://www.postgresql.org/docs/current/runtime-config-client.html#GUC-STATEMENT-TIMEOUT)
on API connections. Confirm the database endpoint accepts the startup
`options` parameter. These are individual limits. A detail request runs
multiple queries. The small demo catalog still returns complete results,
and substring searches can scan rows. Review pagination and search indexes
before increasing catalog size.

### Hosting checklist

- Enforce HTTPS at the edge and on the Worker-to-Render connection. Trust
  forwarded headers only from known proxies. The same-origin web client
  needs no production cross-origin preflight.
- Verify both Worker request limits and configure provider abuse protection.
  Requests to the direct Render hostname reach Render outside those limits.
  Monitor health probes separately. See the [Worker checklist](../worker/README.md).
- Set request-line, header, body, connection and upstream time limits at the
  edge. Only photo identification expects a request body, up to 4 MB. Monitor 429, 5xx, query latency
  and pool saturation. Use a read-only database role and verify database TLS.
- Keep `--no-access-log` in the server command. Production disables Uvicorn's
  access logger and records the HTTP status on unexpected request failures.
  Local diagnostics add the route template and exception class. Keep raw
  URLs, search terms, SQL parameters, credentials and tracebacks out of
  proxy, database, tracing and error-reporting logs too.

## Health checks

| GET path | Purpose | Expected response |
| --- | --- | --- |
| `/health` | Process liveness, independent of PostgreSQL | HTTP 200 `{"status":"healthy"}` |
| `/ready` | Operator readiness, authenticated in production, one read-only catalog query | HTTP 200 `{"status":"ready"}` or HTTP 503 `{"status":"unavailable"}` |

Readiness requires at least one visible plant and read access to all eleven tables used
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
`leaf_color`, `flower_color`, `leaf_shape`, `plant_type` and `habitat`.

Plants in list and trait search responses include `image_url`, the first image
of the plant or `null`. It is the same image as the first one in `plant.images`.
The plant list also has `habitats`, the codes of the landscapes where each plant grows.

Search ignores case, Arabic diacritics, elongation and hamza forms, and treats ى
as ي and ة as ه. `العشر` therefore finds `العُشر`.

Every plant has a `review_status`. Plants with `pending` are left out of all
responses, and requests for them return 404. Show the demo notice for `demo`.
A `sourced` plant has sources but no reviewer yet, so show that it is not reviewed.
For `approved`, `reviewed_by` and `reviewed_on` are always set.

Each entry in `plant.sources` contains `fact`, `title` and `url`. `fact` is one of
`common_name`, `family`, `description`, `native_habitat`, `toxicity_information`,
`care_instructions`, `uses`, `seasons`, `habitat`, `plant_type`, `leaf_shape`,
`leaf_color` or `flower_color`. A fact can have several sources.

Each entry in `plant.seasons` contains `kind` (`flowering` or `planting`), the
localized `place` that the source studied, and `months` as numbers from 1 to 12.

Each entry in `plant.images` contains `id`, `image_url`, `image_type`,
`attribution`, `photographer`, `license` and `source_url`. The last three can be
`null` for older images, whose full credit is in `attribution`. When they are set,
`attribution` holds only a note about changes to the photo, such as
"Resized and cropped", which CC BY licenses require.

Each entry in `plant.distributions` contains `region_id`, localized `region_name`,
`occurrence_status`, `source` and `last_verified`.
These arrays are empty when no corresponding rows exist.

## Photo identification

`POST /plants/identify?lang=ar` takes the bytes of one JPEG or PNG photo, up to
4 MB, as the request body. The API sends the photo to
[Pl@ntNet](https://my.plantnet.org/doc/api/identify) and returns up to five
candidates. It does not store or log the photo.

```json
{
  "language": "ar",
  "count": 1,
  "candidates": [{
    "scientific_name": "Ziziphus spina-christi",
    "common_name": "السدر (النبق)",
    "english_name": "Christ's thorn",
    "score": 0.42,
    "plant_id": null,
    "images": [{
      "url": "https://bs.plantnet.org/image/m/abc",
      "credit": "Contributor / Pl@ntNet, cc-by-sa"
    }]
  }]
}
```

With `lang=ar`, `common_name` comes from the catalog, then from
`app/arabic_names.json`, then falls back to the English name. That file groups
Arabic names by the page they were copied from, and a name without a source does not
belong in it. `english_name` comes from Pl@ntNet, or from the catalog when Pl@ntNet
has none. `images` holds up to three Pl@ntNet photos that look most like the one
sent. Show `credit` next to each, because their license requires it.

`score` runs from 0 to 1 and comes from Pl@ntNet. `plant_id` is set when the
scientific name matches a catalog entry exactly, ignoring case. Synonyms are not
matched. An empty list means that no species was recognized.

| Status | Meaning |
| --- | --- |
| 400, 413, 415 | The photo is damaged, too large or not JPEG or PNG |
| 429 | The Pl@ntNet daily quota is used up |
| 503 | The key is missing or Pl@ntNet did not answer correctly |

## Tests

Install `requirements-dev.txt` and run `python -m pip check` and
`python -m pytest -q`. Configuration
tests use synthetic settings and a mocked engine. Catalog and readiness tests
use in-memory SQLite fixtures with adapted UUID casts and simple
stand-ins for the PostgreSQL search functions. The suite
does not require a live PostgreSQL database.

`tests/test_postgres.py` covers the migrations and the catalog queries on a real
server. It is skipped unless `PGHOST` is set. The role needs permission to create
databases, because each test creates its own database and drops it afterwards.
Never point these variables at a hosted database.

```bash
docker run --rm --detach --name lamina-test-db --publish 127.0.0.1:55432:5432 --env POSTGRES_PASSWORD=postgres postgres:18-alpine
PGHOST=127.0.0.1 PGPORT=55432 PGUSER=postgres PGPASSWORD=postgres PGDATABASE=postgres PGSSLMODE=disable python -m pytest -q
docker stop lamina-test-db
```
