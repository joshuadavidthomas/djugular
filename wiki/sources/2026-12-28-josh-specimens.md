# Source: Josh on sample rows (`specimens`) (2026-12-28)

- **Whose:** Josh's, picking `specimens` next and approving the synthesized design after a blind 2x2 A/B test (`claude-opus-5-6` and `gpt-6.3-astra`).

## What Josh decided

- Build `djugular.specimens` next, combining Proposal A's deterministic `M.specimen(n)` and plain-function presets with Proposal B's explicit local `Tray` handle and `share` / `create_many_with` helpers, plus all Blood 0.0.21 and safety fixes from the blind committee. [specimens](../parts/specimens.md)

## Blind 2x2 A/B test summary

Proposal A (Model-First + Ambient `Lab`) averaged **26.0 / 40** (Opus: 24, Astra: 28) vs Proposal B (Explicit `Tray` + `Recipe`) at **24.5 / 40** (Opus: 23, Astra: 26), with Proposal B beating Proposal A on Determinism and Test Safety (6.0 vs 5.0). Both models' Blood 0.0.21 probes caught six concrete traps fixed in the shipped design:

1. **Blood 0.0.21 traits are strictly pure** (`trait method cannot declare 'needs'`), making both `Model.fill_blanks needs { Db }` and `Recipe.create needs { Db }` illegal; fixed by having `@derive(hemorm.Model)` emit pure `specimen_row`, `specimen_node` (returning a pure `SpecimenNode` parent tree), and `set_fk_id`, while generic `djugular.specimens` functions walk and insert the tree with `needs { hemorm.Db }` and presets stay plain Blood functions taking `mut tray`.
2. **`create_many`'s `(M, u64) -> M` closure rejected both in-place mutation and struct update without `.clone()`**; fixed with `create_many_with(count) { mut row, index => ... }` taking `(mut M, u64) -> ()`, and `attach(mut field, count)` taking `mut` for `ManyToMany.add`.
3. **Collisions on the requested row, `unique_together` fields, and `unique: true` fields with defaults** broke multi-row tests and one-shot creates; fixed by varying every `unique` and `unique_together` field with `n` even when defaulted, retrying `create_one` and auth helpers on unique collisions, starting one-shot `djugular.specimens.create` at `1001`, and wrapping every `create` in `hemorm.atomic` so failed root saves roll back auto-created parents with zero orphans.
4. **Graph safety and parent sharing:** active-path cycle detection (pushing on enter, popping on leave) refuses required FK cycles (`A -> B -> A`) while allowing sibling FKs to the same table (`reporter` and `reviewer`), `tray.share(row)?` rejects unsaved `id == 0` rows and skips `unique: true` FK columns, `tray.share_column(table, col, id)` pins one specific FK column, and `tray.limit(n)` / `tray.created()` bound and report graph growth.
5. **String kinds and lengths:** `hemorm.sample_str` now respects `.Email`, `.Url`, `.Slug`, and `max_length` truncation.
6. **Auth helper needs:** `user`/`staff`/`superuser` avoid password hashing (`needs { hemorm.Db }`), while `user_with_password` declares `needs { hemorm.Db, std.sys.Random, djugular.Configuration }` to match `User.set_password`.
