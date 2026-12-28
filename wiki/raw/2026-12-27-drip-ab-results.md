# Blind 2x2 A/B evaluation: `djugular.drip` (2026-12-27)

Two frontier models (`claude-opus-5-6` and `gpt-6.3-astra`) independently implemented the same realistic Camp Redwater background-jobs feature (welcome email with permanent discard on deleted user, deduplicated + lock-keyed parent incident alert with quiet-hours snooze, end-of-week cabin export batch -> director summary -> archive chain with heartbeats/progress/cancellation, nightly head count + parameterized weekday digests for two channels, multi-app wiring with `billing`, transactional enqueue inside `hemorm.atomic`, and unit tests) against two competing specs, strictly blind to `docs/drip.md`, `src/djugular/drip/`, and `wiki/`.

## Proposals

- **Proposal A — Service-First (`@derive(djugular.drip.Tasks)`):** Django 6 `django.tasks` / `djugular.Views` style (`service` + `layer`, generated enqueue builders, `Context` service, `@drip.mount` multi-app composition).
- **Proposal B — Job-Struct-First (`@derive(djugular.drip.Job)` + `@derive(djugular.drip.Jobs)`):** River / Oban / `inertia.Page` style (self-contained job structs carrying queue/retry/uniqueness/lock metadata, exhaustive app enum dispatch without duplicate signatures, explicit `Ctx` + `Outcome`, parameterized cron schedules).

## Scores

| Model | Proposal | Guessability | Safety | Expressiveness | Blood Fit | Total / 40 |
|---|---|---:|---:|---:|---:|---:|
| Opus 5.6 | A (Service-First) | 7 | 5 | 6 | 6 | 24 |
| Opus 5.6 | B (Job-Struct-First) | 7 | 5 | 6 | 7 | 25 |
| Astra 6.3 | A (Service-First) | 8 | 6 | 7 | 8 | 29 |
| Astra 6.3 | B (Job-Struct-First) | 8 | 6 | 7 | 8 | 29 |

## Key findings

- **Proposal A structural Blood issues:** generated call builders (`CampTasks.welcome(...)`) collide with invoking the service operation itself; putting per-job `djugular.drip.Context` in a `main()`-provided handler layer puts `Context` in the wrong scope; zero-arg `@drip.task(cron: ...)` could not express parameterized weekday digests without extra fan-out tasks or duplicate methods; `snooze`/`discard` via `djugular.Error` risked being swallowed by broad `catch` blocks.
- **Proposal B advantages:** zero method-name collision with struct literals, per-job `Ctx` passed directly into `perform` (and mockable via `Ctx.fake`), native parameterized cron schedules, explicit `Outcome` return type, typed `enqueued_of<T>()` test assertions, and no duplicate handler signatures.
- **Unanimous fixes across all four evaluators:**
  1. Composable workflows (`batch(...).then(...).then(...).enqueue()?` and `chain(...).then(...).enqueue()?`) with explicit `.Stop`/`.Continue` failure policy and defined empty-batch behavior.
  2. Rolling-deploy-safe unknown job handling: `Worker.perform` returns `Option<Outcome>`, where `.None` releases without burning an attempt and alerts `Reports` rather than discarding; `try_decode` separates unknown kind from corrupt payload.
  3. Explicit `.Cancelled` outcome + `djugular.drip.cancel(handle)`.
  4. House attribute naming (`@djugular.drip.Job(...)`), `kind:` + `aliases:` overrides for safe renames, and `djugular.drip.job(struct)` builder to avoid collisions with job struct fields.
  5. `ctx.scheduled_for()`, `ctx.snoozes()`, `Ctx.fake()`, and `ctx.heartbeat()` without needing `Configuration`.
  6. Transactional, deterministic testing (`Database` on `hemorm.Memory` + `enqueued_of<T>`, `inspect`, `drain`, `advance_secs`).
  7. Startup validation (`djugular.drip.check()`), `lock_key` exclusivity, priority ordering, `--concurrency N`, and completed-job retention pruning.
