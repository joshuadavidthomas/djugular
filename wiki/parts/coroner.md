# coroner

Agent-first error tracking, structured crash dossiers, honest reproduction scaffolding, proof-carrying resolution, and Sentry envelope export. Documented in [docs/coroner.md](../../docs/coroner.md).

## Direction

After a blind 2×2 A/B test comparing an in-app SQLite tracker (`coroner` in `morgue`) against a separate SQLite + collector + Sentry envelope design, and a follow-up review from two models (Astra 6.3 and Opus 5.6), Josh chose to cut the Sentry-clone bloat and build what djugular uniquely knows: routes, models, flags, safe SQL row counts, `specimens` fixtures, and tests.

The core loop:
1. Capture structured errors (`error_kind`, `source`, `table`, safe parameterized SQL + row counts, active flags, value-free input shapes, breadcrumbs) with zero allocations when disabled.
2. Hand an agent `coroner show <id> --json`, isolating attacker-controlled strings under `untrusted` and surfacing prior resolution notes.
3. Emit an honest test scaffold (`coroner repro <id> --json`) that explicitly lists `captured`, `missing`, and `assumed` facts plus `specimens` fixture hints.
4. Require proof before closing an issue (`coroner verify` / `resolve --test`): the candidate test must fail with the exact fingerprint on the crashing release (checked in a detached git worktree) and pass on HEAD, with `--unproven --note "..."` as the explicit escape hatch for outages and races.
5. Ship a lean `djugular.coroner.Sentry(opts)` exporter for teams that already run Sentry, GlitchTip, or Bugsink.

## In the framework today

- **Capture fixes (`src/djugular/`, `src/hemorm/`):** `Configuration.now()` delegates to `std.sys.Clock.wall()`; `hemorm.Query.describe_safe()` returns value-free parameterized SQL (redacting raw SQL to `"<raw sql>"` and never hashing bind values); `vitals.ObserveDb` and `ObserveCache` record failing ops before propagating errors; `djugular.Report` carries defaulted `source`, `level`, `culprit`, `error_kind`, `table`, `release`, `fingerprint`, and `context`; `views.blood` and `pages.blood` preserve structured `error_kind` via an internal header stripped before returning responses; `drip`, `health`, `capillary`, and `middleware` tag `source`/`culprit`/`error_kind`.
- **Isolated storage (`src/djugular.coroner/store.blood`):** `Sqlite(path, opts)` opens its own `bsqlite.Database` handle in WAL mode inside `Shared<Mutex<SqliteHolder>>` (never sharing the app DB or stalling on open app transactions). `Memory(opts)` provides synchronous in-memory storage for tests, and `djugular.coroner.Capture` / `IdentityScrubber` / `manage()` plug in via core `djugular.Observer` and `djugular.Telemetry` (`bsqlite` lives in `djugular.coroner`, not core `djugular`).
- **No provider cycle:** `Store` and `Capture` never depend on `capillary.Mailer` (which itself depends on `Coroner` via `Sender`). Email alerts stay separate in `capillary.ErrorReports`.
- **Release-ordered regressions:** releases are recorded in `coroner_releases(seq)` so delayed events from an older release never reopen an issue resolved in a newer release; strictly newer releases reopen and increment `regressed_count` while preserving `last_resolution_note` and `proving_test`.
- **Trap-slot crash recovery:** `record_inflight` / `clear_inflight` / `recover_crashed_slots` (run on `runserver` boot) turn uncatchable Blood runtime traps (`exit 101`) into `fatal` issues on the next startup.
- **Scrubbing and quarantine:** `Scrubber` + built-in pattern scrubbers + `Configuration.scrub_secrets` run before fingerprinting, persistence, Sentry export, or stderr fallback. `Dossier.untrusted` quarantines attacker-controlled strings, and `build_repro` escapes all embedded strings with `blood_string_literal`.
- **CLI (`src/djugular/coroner/cli.blood`):** `blood run -- coroner` (`list`, `show`, `repro`, `verify`, `resolve`, `reopen`, `prune`, `test-event`, all supporting `--json`).

## Deferred

- PostgreSQL coroner store, web inbox UI under `/coroner`, `ignore` rules, and public browser `/envelope/` ingestion (excluded so coroner never becomes an unauthenticated public write surface).
