# Blind 2x2 A/B evaluation: `djugular.vitals` (2026-12-27)

Two frontier models (`claude-opus-5-6` and `gpt-6.3-astra`) independently implemented the same realistic Camp Redwater profiling & debugging tasks (wiring `vitals` with `debug` + `internal_ips` gate, `slow_query_ms: 20`, `history: 50`, redacting `secret_note`, tagging an N+1 `bylines()` helper vs `select_related` fix without stack traces, inspecting HTML + JSON/redirect + 500 autopsy, and writing 3 unit tests including concurrent request isolation) against two competing specs, strictly blind to `docs/vitals.md`, `src/stubs/`, and `wiki/`.

## Proposals

- **Proposal A — Zero-Wiring Ambient Observer (`djugular.vitals.Monitor`):** `django-debug-toolbar` + Laravel Telescope style (one layer in `main()`, automatic per-request hooks in `@derive(djugular.Serve)`, automatic `/__vitals/` dashboard + `Server-Timing`, `record` / `assert_queries` / `assert_no_n_plus_one`).
- **Proposal B — Explicit Composable Instrumentation (`vitals.Store` + `vitals.watch` + `vitals.Dashboard` + `Profile.assert_budget`):** OpenTelemetry + Rack-Mini-Profiler + `morgue` mount style (explicit `/__vitals` mount, explicit `watch(mut req)` in `visitors`, spans/notes waterfall, unified `Profile` + `.assert_budget(...)`).

## Scores

| Model | Proposal | Guessability | Safety | Expressiveness | Blood Fit | Total / 40 |
|---|---|---:|---:|---:|---:|---:|
| Opus 5.6 | A (Zero-Wiring Monitor) | 7 | 5 | 8 | 6 | 26 |
| Opus 5.6 | B (Explicit Store + watch + Dashboard) | 6 | 5 | 8 | 7 | 26 |
| Astra 6.3 | A (Zero-Wiring Monitor) | 8 | 5 | 8 | 6 | 27 |
| Astra 6.3 | B (Explicit Store + watch + Dashboard) | 7 | 6 | 9 | 7 | 29 |

## Key findings

- **Proposal B won overall (55 vs 53)** on Expressiveness (9) and Blood Fit (7) because one unified `Profile` + structured `.assert_budget(...)` / `.over_budget(...)` covers interactive HTML pages, JSON/redirects, ORM helpers, and background jobs.
- **Proposal A won Guessability (+2)** because Proposal B required 5 separate edits across `Site`, `Urls`, `visitors`, and `main`, and `watch(mut req)` collided with Blood's exclusive `mut req` borrow.
- **Unanimous fixes across all four evaluators:**
  1. Make secret redaction strictly additive (`also_redact`), never replacing built-in scrubbing of passwords, tokens, cookies, and authorization headers; hide SQL param values by default (`capture_params: false`).
  2. Emit automatic `hemorm` N+1 hints (`table queried by id N times — consider .select_related(...)`) without requiring stack traces or mandatory spans, alongside optional `span(...)` / `note(...)`.
  3. Expose a first-class History API (`history()`, `find(id)`) correlated via `X-Vitals-Id`, and exclude `/__vitals/*` from recording itself.
  4. Provide non-throwing `Profile.over_budget(...) -> Option<BudgetViolation>` for negative tests, preserve `Profile` on failure (`profile`), and fail loudly if a test calls `capture` without `Profiler` in scope.
  5. Define duplicate, similar, and N+1 counts unambiguously, and apply one eligibility gate (`debug && internal_ips`, checking `X-Forwarded-For` when present behind a proxy) everywhere.
