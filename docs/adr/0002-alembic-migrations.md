# 0002: Use Alembic for schema changes

Date: 2026-12-28. Status: accepted.

## Context

`database/beta_init.py` works only on an empty database. Plant sources, review status and photo licenses need new columns in a database that already holds data.

## Decision

Use Alembic 1.20.1 with revisions written by hand. Revision `0001` runs the existing `schema.sql`, so the baseline has one definition. Existing databases are stamped with `0001` once.

## Alternatives

Numbered SQL files run by hand need no new package, but nothing records which ones ran.

## Consequences

Each database records its own revision. A failed upgrade rolls back. `schema.sql` no longer changes, and the full current schema is the baseline plus the revisions.
