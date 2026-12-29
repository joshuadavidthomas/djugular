# tourniquet

Feature flags and emergency kill-switches: `django-waffle` and `plain.flags`, built on Blood's unit enums. The docs are [Feature flags](../../docs/tourniquet.md).

## Design decision

Josh adopted the name `tourniquet` ([source](../sources/2026-12-28-josh-naming.md)) and approved the synthesized design after [a blind 2x2 A/B test](../sources/2026-12-28-josh-tourniquet.md) (`claude-opus-5-6` and `gpt-6.3-astra`) that tied Proposal A (Typed Enum-First) and Proposal B (Per-Flag Structs + Multivariate + Explicit `Context`) at 26.0/40 while uncovering Blood 0.0.21 and operational state-machine hazards in both.

## In the framework today

Built in [src/djugular.tourniquet/](../../src/djugular.tourniquet) as an opt-in sibling package (`djugular.tourniquet.manage(specs)`), with [docs/tourniquet.md](../../docs/tourniquet.md) type-checking against the real package:

- **Enum derive (`derive.blood`, `types.blood`):** `@derive(djugular.tourniquet.Flags)` validates unit enums, derives snake_case keys (or explicit `key:`), reads `description:` or variant doc comments, `default_on:`, and `expose:`, and rejects duplicate keys at compile time (and across apps at startup via `djugular.tourniquet.check()`). Deleting a variant breaks every callsite at compile time.
- **State machine and kill-switch (`types.blood`, `models.blood`):** `FlagRule` (`tourniquet_flagrule`, initial `bloodline` migration depending on `auth.0001_initial`, `morgue` admin with bulk Kill/Unkill actions) stores `mode` (`default` | `on` | `off` | `targeted`) separately from `killed: bool`. `killed == true` always wins over every rule and `default_on`, and only `unkill` clears it (`on`/`percent`/`staff` refuse while killed). `sync` creates `mode = "default"` rows so it never changes behavior.
- **Targeting and monotonic rollouts (`types.blood`, `engine.blood`):** unified `Context` (`from_request()`, `Context.user(u)` with no HTTP request for `drip`/CLI, `Context.entity(kind, id)`, `Context.key(k)`, `Context.anonymous(id)`). Inactive users (`is_active == false`) never receive `authenticated`, `staff`, or `superusers` grants. Percentage rollouts hash `(salt, flag_key, subject_key)` via SHA-256 into `0..10000` using a per-flag `salt` independent of `Settings.secret_key`, guaranteeing strict monotonicity and rotation stability.
- **Safe exposure and observability (`engine.blood`, `vitals/trace.blood`, `views.blood`):** `active_exposed<F>()` and `active_exposed_for<F>(ctx)` return only active `expose: true` flag keys (never leaking internal or off flags). `vitals.ObserveSwitches` records evaluated flags and their `Reason` into request traces automatically when monitored.
- **Fail-closed layers and CLI (`engine.blood`, `manage.blood`, `project.blood`):** `Disabled` is the default on `djugular.Host`/`djugular.Web` (refused at `runserver` startup when `tourniquet.app(...)` is installed without `Database` or `DatabaseWith(.{ cache_ttl_secs })`), alongside `Rules(rules()...)` (deterministic in-memory test layer sharing the production evaluator), `AllOn`, and `AllOff`. CLI supports `blood run -- tourniquet status | sync | <key> kill | unkill | on | off | default | percent <0-100> | staff <on|off> | status`.

## Open

- **Audit log and scheduled rollouts:** recording who toggled a flag and optional start/expiry timestamps on `FlagRule`.
- **Explicit deny lists:** per-user or per-entity exclusions alongside allowlists.
