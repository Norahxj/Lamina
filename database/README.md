# Fresh PostgreSQL catalog for the limited web beta

This procedure is for one new, empty, separately approved beta database.
Keep the local `lamina_db` and every production database out of this process.
The API never runs the initializer. Run commands from the repository root
with Python 3.13.

## Safe checks to run now

```sh
python -B database/beta_init.py
python -B -m unittest discover -s database -p "test_*.py"
```

Both checks run offline with the Python standard library. The first prints the
reviewed order and exits nonzero on a failed check. Tests replace DNS, terminal
prompts and the driver. No PostgreSQL instance, passwords or dotenv files are
needed. These checks do not prove that a particular PostgreSQL server will
accept the SQL.

## Authoritative order

[beta_plan.py](beta_plan.py) lists the only files to execute, in order.
Paths below are relative to `database/`. Never run a directory of SQL files.

| Step | File | Expected result and dependency |
| --- | --- | --- |
| 1 | [schema.sql](schema.sql) | 14 tables and 4 explicit indexes, once on an empty database |
| 2 | [beta/plants.sql](beta/plants.sql) | 3 scientific names and English fallback names |
| 3 | [seeds/plant_translations.sql](seeds/plant_translations.sql) | 6 Arabic and English names, joined to plants by scientific name |
| 4 | [seeds/plant_traits.sql](seeds/plant_traits.sql) | 6 trait definitions |
| 5 | [seeds/plant_trait_translations.sql](seeds/plant_trait_translations.sql) | 12 labels, joined by trait name |
| 6 | [seeds/plant_trait_value_translations.sql](seeds/plant_trait_value_translations.sql) | 14 labels for 7 values, matched by trait and code |
| 7 | [beta/plant_trait_values.sql](beta/plant_trait_values.sql) | 12 demo assignments, 4 per plant, after both parent sets and labels |

The baseline includes the tables from migrations 001, 002 and 003
(`plant_translations`, `plant_trait_translations` and
`plant_trait_value_translations`) and the name index from 001. Replaying them
would attempt to create existing objects. Keep these migrations as upgrade
history for older installations. Future migrations require a separate review
of what the baseline already contains.

The runner checks each file's SHA-256 after universal newline conversion,
compares historical DDL with the baseline, validates ordering, row counts,
join keys and both languages, then uses those same in-memory SQL strings.
A changed file or migration set stops the process. Review SQL, fixture
provenance, expected counts and tests before updating any digest. Never
refresh hashes automatically. The tuple checks cover the simple quoted
VALUES lists used here. They are not a general SQL parser.

## Demo content policy

- Keep the existing Arabic and English demo notices visible. Names and the
  four search filters are **unverified test data**. Treat raw API responses
  as demo content too. The API does not add a verification label to each row.
- The two beta seeds freeze the names and filter assignments from the local
  fixtures. The development files `seeds/sample_plants.sql` and
  `seeds/plant_trait_values.sql` are excluded. Both the base plant and the
  translation must have null descriptive fields because API fallback uses
  `COALESCE`. Family, habitat, care and toxicity also stay null.
- Do not load `seeds/plant_distributions.sql`. It contains unverified regional
  claims and depends on both plants and `seeds/regions.sql`. No retained seed
  needs regions. Keep both tables empty. The detail query and readiness probe
  still require them.
- The initializer also leaves `plant_images` empty. After approval, and once the
  web app with `web/photos/` is deployed, run `beta/plant_images.sql` with the
  setup role to add the three licensed photos. It changes no other table and
  skips plants that already have an image. Expect 3 rows afterward.
- The remaining tables, including users and learning content, stay empty.
  Never clone the local database into the beta.

## TLS trust for the initializer

The initializer always uses `sslmode=verify-full` to verify the certificate
chain and the full database hostname. Leave `LAMINA_BETA_DB_CA` unset or set
it to `system` to keep libpq's default trust roots. This mode needs no Certifi
installation. Empty values, paths and other source names are rejected.

If the local libpq trust store lacks the required roots, explicitly select
`certifi` in the isolated operator shell. For a new environment, install the
optional [pinned wheel](requirements-certifi.txt) separately from the backend
runtime dependencies. Skip installation if the reviewed package is present.

```sh
python -m pip install --require-hashes --only-binary=:all: -r database/requirements-certifi.txt
```

In PowerShell, select the reviewed bundle for this shell with
`$env:LAMINA_BETA_DB_CA = 'certifi'`. This mode requires TLS 1.2 or newer and
disables automatic client certificates. The runner verifies the installed
version, file location under the Python environment and SHA-256 of the PEM
before prompting and again before connecting. It passes the verified file
directly to libpq as `sslrootcert`. A verification or connection failure stops
the run without a retry or fallback. Keep the operator environment protected
from changes during the run.

For an upgrade, verify the official wheel checksum and its `certifi/cacert.pem`
contents independently. Review the version and wheel hash in
`requirements-certifi.txt` together with `CERTIFI_VERSION` and the separate
PEM hash in `beta_init.py`. Never update these pins automatically.

## Future operator procedure, only after separate approval

1. Obtain approval for a **specific fresh beta target and reviewed revision**.
   Use a separate trusted shell and the backend environment with the pinned
   [runtime dependencies](../backend/requirements.txt). Never attach this
   command to API startup, a build hook or a retry loop. A disposable
   PostgreSQL rehearsal also requires separate approval.
2. Confirm the provider, project, direct endpoint, database and role privately.
   Use a supported UTF-8 PostgreSQL server with built-in `gen_random_uuid()`,
   an empty `public` schema, no other application schemas and no concurrent
   writers. Only the trusted setup role should have schema creation privileges.
   Use a direct TLS endpoint trusted by the selected CA source. The runner
   requires [full hostname verification](https://www.postgresql.org/docs/current/libpq-connect.html#LIBPQ-CONNECT-SSLROOTCERT)
   and rejects private, mixed or local DNS results. If provider-managed objects
   or networking conflict with these checks, stop for review.
3. In that shell set the four required target variables below and optionally
   select the CA source. Remove inherited `PG*` settings from that isolated
   shell. The runner ignores application `DB_*` settings and connection URLs.
   Never put a password or a connection string in the command line, repository,
   shell history or logs.

| Variable | Value |
| --- | --- |
| `LAMINA_BETA_DB_HOST` | One lowercase, fully qualified DNS hostname without a scheme or port |
| `LAMINA_BETA_DB_PORT` | Explicit TCP port in the range 1–65535 |
| `LAMINA_BETA_DB_NAME` | Exactly `lamina_beta` or that name followed by an underscore and one lowercase alphanumeric provider suffix |
| `LAMINA_BETA_DB_USER` | Dedicated setup role with a simple lowercase identifier and USAGE and CREATE on public |
| `LAMINA_BETA_DB_CA` | Optional, exactly `system` (default) or `certifi` |

4. Run `python -B database/beta_init.py --check-target`. This validates the
   SQL files, target formats, CA selection and any selected Certifi bundle
   offline. Independently compare the target with the approved provider
   record. The check does not resolve DNS, connect or verify a server.
5. **Only after explicit authorization**, the one-time command is
   `python -B database/beta_init.py --apply`. At the hidden terminal prompt,
   type `INITIALIZE <host>:<port>/<database>` using the exact approved values
   without brackets. The second hidden prompt accepts the setup password.
   A missing confirmation, redirected input or mismatched target stops the run.
6. The runner pins a validated public address, checks the actual database and
   role, takes a transaction-scoped advisory lock and checks for existing
   objects before any DDL. Schema, seeds and postchecks use one
   [Psycopg transaction](https://www.psycopg.org/psycopg3/docs/basic/transactions.html).
   The first error stops processing. An exception before commit rolls back
   the transaction. A lost connection during commit can leave the outcome
   uncertain. Stop and inspect with authorized read-only access. Never retry
   blindly or clear a database to make the checks pass.

## Verify before inviting testers

Require a successful commit message and verify the table counts above plus
zero images, regions and distributions. The runner checks them before commit
because a join with a missing parent can silently insert fewer rows. Shared
translation seeds also contain conflict updates, so never run them manually
against an existing catalog.

Use a separate API role with schema USAGE and SELECT on only the six seeded
tables plus `plant_images`, `regions` and `plant_distributions`. Ensure its
search path resolves those tables in `public`. Follow the
[backend production settings](../backend/README.md#proposed-production-configuration)
and configure the approved HTTPS frontend origin. After the hosted API
exists, check these read-only requests against that approved API.

| GET request | Expected fresh beta result |
| --- | --- |
| `/health`, `/ready` | HTTP 200 with healthy and ready. Readiness alone does not validate the seeds. |
| `/plants/`, `/plants/?lang=en` | 3 records each, Arabic by default and English on request, no placeholder text |
| `/plants/traits/options?lang=ar`, `/plants/traits/options?lang=en` | 4 assigned trait groups with localized labels and 7 distinct trait/code pairs |
| `/plants/search/by-traits?plant_type=tree&lang=en` | 2 demo matches and the selected filter |
| `/plants/{id}`, `/plants/{id}/traits` | Use each returned UUID with both languages. Expect empty image and distribution arrays, null descriptive fields and 4 localized demo traits per plant. |

Verify the browser can read the API from the approved origin, other origins
receive no CORS permission, and the demo notice remains visible in both
languages. Do not infer real plant occurrence or safety from these fixtures.

## Schema changes after initialization

[Alembic](https://alembic.sqlalchemy.org/) applies every change made after the
baseline. Revision `0001` is `schema.sql` itself. Keep `schema.sql` and the three
files in `migrations/` as they are, and add each new change as a revision in
`revisions/versions/`. Revisions only move forward, so undo one by adding another.

Install [requirements-migrations.txt](requirements-migrations.txt) and run the
commands from the repository root. The connection comes from `PGHOST`, `PGPORT`,
`PGDATABASE`, `PGUSER` and `PGPASSWORD`. `PGSSLMODE` defaults to `verify-full`.
Set `PGSSLROOTCERT=system` to use the trusted certificates of the operating system.

| Command | Effect |
| --- | --- |
| `python -m alembic -c database/alembic.ini current` | Shows the revision of the database |
| `python -m alembic -c database/alembic.ini upgrade head --sql` | Prints the SQL without connecting |
| `python -m alembic -c database/alembic.ini upgrade head` | Applies the pending revisions in one transaction |
| `python -m alembic -c database/alembic.ini revision -m "add plant sources" --rev-id 0002` | Creates an empty revision to edit |

A database created by `beta_init.py` has the baseline tables but no recorded
revision. Record it once, before its first upgrade:

```sh
python -m alembic -c database/alembic.ini stamp 0001
```

Without the stamp, `upgrade` stops at the first existing table and changes nothing.

Revision `0002` adds review fields, plant sources, photo credits, new filter values
and the search function. Existing plants become `demo` and stay visible. New plants
start as `pending` and stay hidden. The API needs this revision, so upgrade in this order:

1. Run `upgrade head` with the role that owns the tables.
2. Give a separate API role access to the new table:
   `GRANT SELECT ON plant_sources TO <api role>`.
3. Deploy the backend and check `/ready`.
4. Add new plants only after that. The previous backend does not know the review
   status and would show them.

Revision `0003` adds the `sourced` review status and more filter labels.

Revision `0004` adds plant seasons, uses and the `habitat` trait. The API needs it, so
follow the same order as for `0002`: run `upgrade head`, give the API role access with
`GRANT SELECT ON plant_seasons TO <api role>`, deploy the backend, the Worker and the
web app, then load the catalog again.

## Sourced plants

[catalog/plants.json](catalog/plants.json) holds the 43 sourced plants with their
Arabic and English text, filter values, seasons, photo credit and sources. After revision
`0004`, and once the matching backend, Worker and web app are deployed, load it with:

```sh
python database/load_catalog.py
```

It uses the same `PG*` settings as Alembic. A plant that already exists, such as the
three demo plants, is replaced with all its translations, filter values, seasons,
sources and photos. Approved plants stay as they are, so a reviewer adds new kinds of
facts to them. The run stops without changes if a fact has no source.

Before changing a hosted database, get approval, take a backup with `pg_dump` and
try the same upgrade on a restored copy.
