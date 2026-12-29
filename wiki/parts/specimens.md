# specimens

Made-up rows for tests. Django leaves this to packages such as [factory_boy](https://github.com/FactoryBoy/factory_boy).

## In the framework today

Built in [`src/djugular.specimens/`](../../src/djugular.specimens/specimens.blood) and [`src/djugular.hemorm/derive.blood`](../../src/djugular.hemorm/derive.blood), documented in [docs/specimens.md](../../docs/specimens.md). Josh [agreed to the name and to having them](../sources/2026-12-23-josh-more-names.md#what-josh-decided) and approved the synthesized `Tray` + pure parent-tree design after [a blind 2x2 A/B test](../sources/2026-12-28-josh-specimens.md).

- `@derive(hemorm.Model)` emits `M.specimen(n)` plus pure `hemorm.Model` trait methods (`specimen_row`, `specimen_node`, `set_fk_id`). `hemorm.sample_str` respects `max_length` and `.Email`/`.Url`/`.Slug` kinds, and every `unique` or `unique_together` field varies with `n` even when defaulted.
- `djugular.specimens.tray()` creates a local deterministic `Tray` (zero global state) with `build`, `create`, `create_one`, `create_many`, `create_many_with`, `share`, `share_column`, `unshare`, `attach`, `limit`, `created`, and active auth helpers (`user`, `staff`, `superuser`, `user_with_password`).
- `tray.create` inserts missing non-null `ForeignKey<T>` parents inside `hemorm.atomic` (rolling back cleanly if the root save fails), detects required FK cycles via active-path tracking while allowing sibling FKs to the same table, and retries auto-generated parents on unique collisions. One-shot `djugular.specimens.create(row)` uses a fresh tray starting at `1001`.

## What Blood changes

- **A specimen has a number.** `Incident.specimen(1)` can't count up or pick at random without a `needs`. Taking the number instead keeps it an ordinary function, and gives the same row every time.
- **Pure trait methods + generic `Db` walker.** Blood 0.0.21 traits are strictly pure (cannot declare `needs`), so the derive builds a pure `SpecimenNode` parent tree and `djugular.specimens` inserts it with `needs { hemorm.Db }`.
- **Plain functions and `..` instead of factory classes.** Override fields with `Incident { screams: 12, ..tray.build<Incident>() }`, customize batches in place with `create_many_with(n) { mut row, i => ... }`, and write reusable presets as ordinary Blood functions taking `mut tray`.

## Open

- **Filling a site with specimens while you work on it:** a command could do it. The docs don't offer one.
