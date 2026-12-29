# vitals

A live debug toolbar, standalone request inspector, and test query profiler: `django-debug-toolbar` + `django-silk` + Django's `assertNumQueries`. The docs are [Debug toolbar and profiler](../../docs/vitals.md).

## Design decision

Josh [agreed to the name](../sources/2026-12-23-josh-more-names.md#what-josh-decided) and approved the synthesized design after [a blind 2x2 A/B test](../sources/2026-12-27-josh-vitals.md) (`claude-opus-5-6` and `gpt-6.3-astra`) comparing Zero-Wiring Ambient Observer (`Monitor`) vs Explicit Composable Instrumentation (`Store` + `watch` + `Dashboard` + `Profile.assert_budget`).

Proposal B won overall (55 vs 53) on Expressiveness and Blood Fit thanks to one unified `Profile` + `.assert_budget(...)` / `.over_budget(...)`, while Proposal A won Guessability (+2) via its one-line `Monitor(.{ ... })` setup. The shipped design combines both: a single `djugular.vitals.Monitor(.{ ... })` `Website` layer in `main` activates a ring buffer held on `djugular.Configuration` (zero extra `needs` on existing `visitors.Server` tests), `@derive(djugular.Serve)` opens a fiber-isolated per-request trace when `debug && internal_ips`, and `djugular.vitals.Profiler` powers deterministic test query budgets.

## In the framework today

Built in `src/djugular.vitals/` as an opt-in sibling package over core `djugular.Telemetry` + `djugular.Observer` (`Monitor` before `visitors.Server`, `WatchDb`/`WatchTemplates`, `Profiler`), with [docs/vitals.md](../../docs/vitals.md) type-checking against the real package:

- **Query introspection (`src/hemorm/db.blood`):** `hemorm.Query.describe()` builds parameterized SQL via `hemorm`'s own SQL writer, computes a normalized structural `fingerprint` and `@overflow(wrap)` FNV-1a `param_hash` (so exact duplicate vs similar-param N+1 grouping works with `capture_params: false`), marks transaction/DDL queries `is_internal`, and flags single-row PK lookups (`is_pk_lookup`) for automatic `.select_related(...)` hints. `Answer.row_count()` reports rows returned/affected.
- **Per-request fiber-isolated tracing (`trace.blood`, `views.blood`, `config.blood`):** `Monitor(opts)` enables the `StoreSlot` ring buffer on `djugular.Configuration`. Inside `visitors.Server.handle(mut req)`, `@derive(djugular.Serve)` checks `should_record()` (`vitals_enabled && debug && is_internal_ip && !/__vitals/*`). When off, it runs the fast path with `NoTrace` (zero allocations, zero wrappers, zero headers). When on, it opens a per-request `TraceSlot` and provides `LiveTrace(slot)`, `ObserveDb`, `ObserveTemplates`, and (if the site uses `drip`) `ObserveQueue` around `visitors(mut req)` and `complete(...)`.
- **UI, dashboard & autopsy (`ui.blood`, `middleware.blood`, `pages.blood`):** Attaches `Server-Timing` and `X-Vitals-Id` to all monitored responses (HTML, JSON, redirects), injects the collapsible floating side toolbar before `</body>` on full HTML documents (skipping HTMX partials and compressed/non-HTML responses), serves `/__vitals/` and `/__vitals/{id}` directly from `intercept` (returning `404` unless eligible and never recording itself), scrubs built-in secrets plus additive `also_redact` at capture time, and embeds `autopsy_panels()` directly into 500/404 debug pages.
- **Testing & query budgets (`trace.blood`, `testing.blood`):** `pub bundle Profiler = { Recording, ObserveDb, ObserveTemplates }` enables `capture`, `profile` (preserving `Profile` on inner failures), `assert_queries`, `assert_no_n_plus_one`, `Profile.over_budget`, and `Profile.assert_budget` — failing loudly if `capture`/`profile` is called without `Profiler`. `history()` and `find(id)` read recorded HTTP traces directly, and `djugular.testing.Client.from_ip(ip)` tests internal vs external peer IP gating.

## What Blood changes

- **No runtime stack traces:** Blood 0.0.21 has no stack inspection or `@caller_location`. `vitals` compensates with automatic `hemorm` table/PK-lookup N+1 hints (`table queried by id N times — consider .select_related(...)`) plus optional `djugular.vitals.span("name", || { ... })` and `djugular.vitals.note(cat, detail)` waterfall labels.
- **Lexical closure service capture:** Because Blood closures bind services lexically at the call site rather than from an inner `provide`, test profiling uses a one-word `provide { djugular.vitals.Profiler }` bundle around `capture` / `profile`, failing loudly if omitted so tests can never falsely pass with 0 queries.

## Open

- **Read-only `EXPLAIN QUERY PLAN` / `EXPLAIN` execution in `/__vitals/{id}`:** executing read-only `EXPLAIN` against live SQLite/PostgreSQL connections on demand from `/__vitals/{id}` can be wired next (strictly never `EXPLAIN ANALYZE`; the previously unused `Options.explain_slow` knob was removed until real execution is built).
