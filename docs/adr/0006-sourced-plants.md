# 0006: Publish sourced plants before specialist review

Date: 2026-12-29. Status: accepted.

## Context

[ADR 0005](0005-reviewed-catalog.md) hides every plant until a reviewer approves it. The herbarium has not answered yet, and 19 of the first 20 plants have a public source for each fact we want to show. *Artemisia monosperma* waits, because sources disagree on whether the Saudi plants belong to that species.

## Decision

A new review status, `sourced`, makes a plant visible without a reviewer. The app then shows "Sourced, not yet reviewed by a specialist" in place of the demo notice, and links the source of each fact.

A fact without a source, or one that sources dispute, is left out. The loader refuses a plant that breaks the first rule. Missing toxicity information does not mean that a plant is safe, and the app must not say so.

The plants live in `database/catalog/plants.json`, and `load_catalog.py` writes them to the database. Search filters use broad groups, such as `oval` for elliptic and obovate leaves. The description keeps the exact term from the source.

## Alternatives

Waiting for the herbarium keeps ADR 0005 as it was, but leaves the catalog at three demo plants. Marking the plants `approved` would name a reviewer who has not checked them.

## Consequences

Readers may see a fact that the herbarium later corrects. After its answer, each plant moves to `approved` with a reviewer and a date. The loader never changes an approved plant.
