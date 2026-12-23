# specimens

Made-up rows for tests. Django leaves this to packages such as [factory_boy](https://github.com/FactoryBoy/factory_boy).

## In the framework today

Nothing is built yet. [docs/specimens.md](../../docs/specimens.md) drafts it, and [hemorm's stub](../../src/stubs/hemorm/derive.blood) already makes a simple `specimen` for each model. Josh [agreed to the name and to having them](../sources/2026-12-23-josh-more-names.md#what-josh-decided); the rest is an agent's proposal.

## What Blood changes

- **A specimen has a number.** `Incident.specimen(1)` can't count up or pick at random without a `needs`. Taking the number instead keeps it an ordinary function, and gives the same row every time.
- **The model's derive writes it,** because a specimen's foreign keys need specimens of other models.
- **You change one with `..`:** `Incident { screams: 12, ..Incident.specimen(1) }`, so there are no factory classes.

## Open

- **Which number a blank foreign key gets** when `create` fills it in, so that two incidents don't make the same reporter twice.
- **Filling a site with specimens while you work on it:** a command could do it. The docs don't offer one.
