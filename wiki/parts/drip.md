# drip

Background tasks and cron scheduling: Django's `tasks` (DEP 0014) plus `django-celery-beat`. The docs are [Background tasks](../../docs/drip.md).

## In the framework today

Built in `src/djugular/drip/`, with its stub deleted so [docs/drip.md](../../docs/drip.md) type-checks against the real package:

- **Models & admin (`models.blood`, `migrations/`):** `Job` (`drip_job`) and `ScheduleState` (`drip_schedulestate`) with a `bloodline` initial migration, registered via `djugular.drip.app()`. Ships `morgue` `ModelAdmin` panels with a `"Retry failed jobs"` action on `Job` and a `"Run now"` action on `ScheduleState`.
- **Queues & runner (`queue.blood`):** `Queue` service with `Database` (writes inside the active `hemorm.atomic` transaction) and `Immediate` (runs synchronously in dev/tests). `Runner` service has `NoTasks` as its default layer on `djugular.Host`. Helpers `enqueue<T>`, `enqueue_in<T>`, `read<T>`, and `cron<T>`.
- **Cron parser (`cron.blood`):** Pure-Blood 5-field cron parser (`*`, `*/step`, `a-b`, `a-b/step`, comma lists, Sunday as `0` or `7`, `@hourly`/`@daily`/`@midnight`/`@weekly`/`@monthly`), Vixie day-of-month/day-of-week matching, civil calendar math, and fixed-offset `Settings.time_zone` parsing (`UTC`, `Z`, `±HH:MM`, and common IANA names).
- **Worker & CLI (`worker.blood`, `manage.blood`):** Multi-worker-safe atomic job claiming with 10-minute lease expiration (`claimed_until`) so crashed workers' jobs are reclaimed; exponential backoff retries (`15s`, `60s`, `300s`, `900s`, `3600s`) up to `max_tries` (default 5) before dead-lettering and calling `djugular.Reports.failed(...)`; atomic `tick_schedules()` that deduplicates across workers, queues missed runs once regardless of how many cycles were missed, and honors admin `run_now`; and `blood run -- runworker [--queue NAME] [--once]` with instant `SIGINT`/`SIGTERM` wake via `std.sys.Signals.wait`.

## What Blood changes

- **An enum and a `Runner` layer replace `@task`.** Blood can't store database-using closures or function pointers inside a global task registry shared across workers. Projects list tasks in a `@derive(std.Json)` enum and handle them in a `djugular.drip.Runner` layer, so forgetting to handle a task variant is a compile error.

## Open

- **Daylight saving time for IANA time zones:** `Settings.time_zone` currently resolves fixed UTC offsets (`±HH:MM` and standard offsets for common IANA zones) rather than full tzdb DST transitions. Proposed: wait until Blood's `std.time` ships tzdb support, or load system zoneinfo files if needed.
- **Concurrent worker execution inside one `runworker` process:** `runworker` currently claims and runs one job at a time per process (scale out by running multiple `runworker` processes against the same database). Proposed: add `--concurrency N` with `fork` tasks if projects want multi-job concurrency in a single worker process.
