# drip

Background tasks, workflows, and cron scheduling: Django's `tasks` (DEP 0014) plus River/Oban/Procrastinate patterns and `django-celery-beat`. The docs are [Background tasks](../../docs/drip.md).

## Design decision

After an initial prototype against the original enum-only draft, Josh chose to explore the full modern job-queue design space and run [a blind 2x2 A/B test](../sources/2026-12-27-josh-drip.md) (`claude-opus-5-6` and `gpt-6.3-astra`) comparing Service-First (`@derive(djugular.drip.Tasks)`) vs Job-Struct-First (`@derive(djugular.drip.Job)` + `@derive(djugular.drip.Jobs)`).

Proposal B (Job-Struct-First) won on Blood fit (54 vs 53 overall, with Opus scoring Blood fit 7 vs 6) because service-generated enqueue builders collide with calling the service itself, per-job `Context` layers don't fit `main()`'s startup scope, and job structs support parameterized cron schedules, explicit `Outcome` returns, and typed `enqueued_of<T>()` assertions without duplicating method signatures. Seven unanimous fixes from the blind runs were folded into the final API: composable `batch(...).then(...).then(...)` and `chain(...)` workflows with `.Stop`/`.Continue` failure policies, rolling-deploy-safe `Option<Outcome>` routing (`.None` releases without burning an attempt), explicit `.Cancelled` outcome, house attribute naming (`@djugular.drip.Job`) with `kind:`/`aliases:` and collision-free `djugular.drip.job(...)` builders, richer `Ctx` (`scheduled_for`, `snoozes`, `Ctx.fake`, `heartbeat` needing only `hemorm.Db`), deterministic test helpers, and `--concurrency N` + retention pruning.

## In the framework today

Built in `src/djugular.drip/` as an opt-in sibling package (`djugular.drip.Registered`, `Alongside`, `manage()`), with [docs/drip.md](../../docs/drip.md) and [docs/hemorm.md](../../docs/hemorm.md) type-checking against the real package:

- **Derives (`derive.blood`):** `@derive(djugular.drip.Job)` implements `Job` (`spec`, `kind`, `aliases`, JSON encode/decode, and compile-time-validated `lock_key` field interpolation like `"incident:{incident_id}"`). `@derive(djugular.drip.Jobs)` generates `try_decode(raw)` (distinguishing unknown kinds `.None` from corrupt payloads `fail`) and `specs()` for app enums (supporting both positional and named-field variants).
- **Models & admin (`models.blood`, `migrations/`):** `JobRecord` (`drip_job`), `BatchRecord` (`drip_batch`), and `ScheduleState` (`drip_schedulestate`) with a `bloodline` initial migration, registered via `djugular.drip.app()`. Ships `morgue` `ModelAdmin` panels with `"Retry failed jobs"` and `"Cancel waiting jobs"` on `JobRecord`, read-only `BatchRecord` summaries, and `"Run now"` on `ScheduleState`.
- **Queues, workflows & `Ctx` (`queue.blood`):** `Queue` service with `Database` (transactional inside `hemorm.atomic`, deduplicating via `unique_key`/`unique_secs`/`unique_active`, and persisting chains/batches atomically) and `Immediate` (synchronous execution for quick dev). `Worker` service (`NoWorker` default on `djugular.Host`) returning `Option<Outcome>` (`.Done`, `.Snooze { secs }`, `.Discard { reason }`, `.Cancelled`). `Ctx` exposes `job_id`, `attempt`, `max_attempts`, `snoozes`, `scheduled_for`, `heartbeat` (needs only `hemorm.Db`), `progress`, `is_cancelled`, and `Ctx.fake`. Test helpers: `enqueued_of<T>`, `inspect`, `cancel`, `drain`, `advance_secs`.
- **Cron parser (`cron.blood`):** Pure-Blood 5-field cron parser (`*`, `*/step`, `a-b`, `a-b/step`, comma lists, Sunday as `0` or `7`, `@hourly`/`@daily`/`@midnight`/`@weekly`/`@monthly`), Vixie day/weekday matching, `all_between` for catch-up, civil calendar math, and fixed-offset `Settings.time_zone` resolution.
- **Worker & CLI (`worker.blood`, `manage.blood`):** Multi-worker-safe atomic job claiming ordered by `priority DESC, run_at ASC, id ASC` with `lock_key` exclusivity, lease reclamation, exponential+jitter or fixed backoff, dead-lettering + `djugular.Reports.failed(...)`, workflow DAG propagation (`on_failure: .Stop`/`.Continue`, empty batches), `tick_schedules()` supporting `Missed.RunOnce`/`.Skip`/`.RunAll` and `run_now`, `prune_completed()` (`Settings.drip_retain_days`, default `7`), startup `djugular.drip.check()`, and `blood run -- runworker [--queues a,b] [--concurrency N] [--once] [--shutdown-timeout 30]` with `SIGINT`/`SIGTERM` graceful shutdown.

## What Blood changes

- **Typed job structs + an exhaustive app enum replace `@task`.** Blood can't store database-using closures or function pointers in a global registry shared across workers. Each job is a `@derive(std.Json, djugular.drip.Job)` struct and each app groups its jobs in a `@derive(djugular.drip.Jobs)` enum, so forgetting to handle a variant in `Worker.perform` is a compile error, while unknown kinds from newer workers during rolling deploys safely return `.None` instead of discarding.

## Open

- **Daylight saving time for IANA time zones:** `Settings.time_zone` currently resolves fixed UTC offsets (`±HH:MM` and standard offsets for common IANA zones) rather than full tzdb DST transitions. Proposed: wait until Blood's `std.time` ships tzdb support, or load system zoneinfo files if needed.
