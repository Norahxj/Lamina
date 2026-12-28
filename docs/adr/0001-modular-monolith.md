# 0001: Keep one backend, split into modules

Date: 2026-12-28. Status: accepted.

## Context

One small team maintains one FastAPI service and one PostgreSQL database. Photo identification, regions, accounts and learning content will be added over time.

## Decision

Keep a single backend. Each feature gets its own module under `backend/app/` and owns its tables. A module uses another one through its functions, not through its tables. Modules are created when their feature is built.

## Alternatives

Separate services would let parts scale on their own. They would also add deployments, network failures and cost, with no current need.

## Consequences

One deployment and one database to run. The boundaries depend on review until a second module exists and an import check can enforce them.
