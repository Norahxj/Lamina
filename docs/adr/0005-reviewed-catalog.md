# 0005: Publish plants only after review

Date: 2026-12-28. Status: accepted, amended by [0006](0006-sourced-plants.md).

## Context

The three plants in the beta are unverified demo data. A herbarium will review the first real list of 20 plants. Readers need to see where each fact comes from and who reviewed the plant.

## Decision

Each plant has a review status. `pending` is the default and the API hides it everywhere. `approved` requires a reviewer and a date. `demo` marks the plants that existed before this change, which stay visible with the demo notice.

Each source belongs to one fact of one plant. A fact that the reviewer rejects is left empty instead of being published with a warning.

Search compares names through the `normalize_name` database function. It ignores Arabic diacritics, elongation and hamza forms, and treats ى as ي and ة as ه.

## Alternatives

A status for each fact would allow partial approval inside a published plant, but every query and screen would have to handle it. Storing a second, normalized name column would make large searches faster, but it must be kept in step with every edit. A list of 20 plants does not need it.

## Consequences

A plant added to the database is invisible until someone approves it. The database rejects an approval without a reviewer. The database must be upgraded before a backend that includes this change is deployed.
