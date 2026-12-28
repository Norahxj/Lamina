# 0003: Check every pull request with GitHub Actions

Date: 2026-12-28. Status: accepted.

## Context

Each part of the project has tests, but nothing ran them before a merge. The API tests used SQLite, so PostgreSQL behavior was not covered.

## Decision

Run all tests, a real PostgreSQL server, the Docker setup, Gitleaks, pip-audit and pnpm audit on every pull request. Actions are pinned to commit hashes and the workflow token can only read the repository.

## Alternatives

An external CI service would need another account and access to the repository.

## Consequences

A newly published vulnerability can fail a pull request that did not cause it. Pinned versions need updating by hand.
