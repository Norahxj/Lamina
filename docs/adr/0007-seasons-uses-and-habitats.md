# 0007: Show seasons, uses and landscapes

Date: 2026-12-31. Status: accepted.

## Context

Readers want to know when a plant flowers, when to plant it and what it is used for. They also need a way into the catalog as it grows past the first 19 plants. The same plant can flower in different months in different regions. *Vachellia tortilis*, for example, flowers from October to April in Al-Baha.

## Decision

A season belongs to a plant and a place. `plant_seasons` stores its kind, its place and its months, and the app always shows the place. We leave out a season when sources disagree about it, or when the only source is from outside Saudi Arabia.

`uses` is a short text about non-medicinal uses. It gives no doses, preparation or harvesting instructions, and it leaves out firewood because cutting threatens some of these plants.

Plants are grouped by landscape: mountains, valleys, sands, plains and meadows, coasts and salt flats. The landscape is stored as the `habitat` trait, so it has sources and works as a search filter like the other traits. A plant can belong to several landscapes.

## Alternatives

Grouping by plant type puts 13 of the 19 plants under shrubs. Grouping by use leaves some plants without a group. One season for each plant would be simpler, but it would hide the difference between regions.

## Consequences

Of the 19 plants, 14 have a season, 3 of them with planting months, and 16 have uses. A section stays hidden when a plant has no sourced fact for it. A new place or a corrected month is a change in `database/catalog/plants.json`, not in the code.
