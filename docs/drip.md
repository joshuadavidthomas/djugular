# Background tasks

drip is background tasks and scheduled jobs. A task is work to do after the response, such as making a report or calling another site, and drip gets through them reliably with retries, locks, workflows, and cron schedules. For a single message there's [`send_later`](capillary.md), which needs none of this.

## Declare jobs

Each job is a typed struct carrying its own queue, retry, uniqueness, and lock settings. Group an app's jobs in an enum so the compiler checks that your worker handles every one of them:

```blood
@derive(std.Json, djugular.drip.Job)
@djugular.drip.Job(queue: "mail", max_attempts: 5, timeout_secs: 60)
pub struct SendWelcome {
    pub user_id: i64
}

@derive(std.Json, djugular.drip.Job)
@djugular.drip.Job(
    queue: "alerts",
    max_attempts: 3,
    unique_secs: 300,
    lock_key: "incident:{incident_id}",
    backoff_secs: 15,
    max_backoff_secs: 3600,
)
pub struct NotifyParents {
    pub incident_id: i64
    pub urgent: bool = false
}

@derive(std.Json, djugular.drip.Job)
@djugular.drip.Job(queue: "maintenance", kind: "camp.nightly_head_count")
pub struct NightlyHeadCount {}

@derive(djugular.drip.Jobs)
pub enum CampJob {
    SendWelcome(SendWelcome)
    NotifyParents(NotifyParents)
    NightlyHeadCount(NightlyHeadCount)
}
```

Pass an id, not a row. The row may change before the job runs.

`@djugular.drip.Job(...)` accepts:

| Option | Default | What it does |
|---|---|---|
| `kind` | full type path | Stable wire name in the database. Set it if you may rename the struct later |
| `aliases` | `""` | Comma-separated old kind names still accepted during rolling deploys |
| `queue` | `"default"` | Queue name, for filtering workers with `--queues` |
| `priority` | `0` | Higher runs first |
| `max_attempts` | `5` | Attempts before the job is marked `failed` and reported |
| `timeout_secs` | `300` | Worker lease length in seconds; `ctx.heartbeat()` renews it to `timeout_secs` from now |
| `unique_secs` | `0` | Deduplicates identical `(kind, payload)` while active or within this window |
| `unique_active` | `false` | Deduplicates identical `(kind, payload)` while another copy is `waiting` or `running` |
| `lock_key` | `""` | Template like `"incident:{incident_id}"` (checked against the struct's fields at compile time); at most one job per key runs at once |
| `backoff` | `.Exponential` | `.Exponential` (with jitter) or `.Fixed` |
| `backoff_secs` | `15` | Base retry delay in seconds |
| `max_backoff_secs` | `3600` | Maximum retry delay for exponential backoff |

## Queue jobs and workflows

Queue a job with `djugular.drip.enqueue`, or customize delay, priority, lock key, or uniqueness via `djugular.drip.job`:

```blood
fn after_sign_up(user: djugular.auth.User) needs { djugular.drip.Queue } fails { djugular.Error } {
    let _ = djugular.drip.enqueue(SendWelcome { user_id: user.id })?
}

fn alert_soon(incident_id: i64) needs { djugular.drip.Queue } fails { djugular.Error } {
    let _ = djugular.drip.job(NotifyParents { incident_id, urgent: true })
        .in_secs(60)
        .priority(10)
        .unique_key("incident:$incident_id", 300)
        .enqueue()?
}
```

Enqueue returns a `JobHandle` with `id` and `deduplicated`. Queue a job inside `djugular.hemorm.atomic` with `djugular.drip.Database`, and it's committed or rolled back with your transaction.

Chain dependent steps with `djugular.drip.chain`, or fan out and wait with `djugular.drip.batch`. The whole workflow saves atomically:

```blood
fn start_weekly_report(incident_id: i64) needs { djugular.drip.Queue } fails { djugular.Error } {
    let _ = djugular.drip.batch([
        djugular.drip.job(NotifyParents { incident_id, urgent: false }),
        djugular.drip.job(SendWelcome { user_id: 1 }),
    ], .Stop)
        .then(NightlyHeadCount {})
        .enqueue()?
}
```

With `.Stop` (the default), a permanently failed, discarded, or cancelled job cancels downstream `.then(...)` steps. With `.Continue`, downstream steps run once every job in the batch reaches any terminal state. An empty batch completes immediately and releases its first `.then(...)` step.

## Write a worker

Implement `djugular.drip.Worker` to dispatch decoded jobs. Return `Option<djugular.drip.Outcome>`:

| Return | What happens |
|---|---|
| `.Some(.Done)` | Succeeded; unblocks chained and batch callbacks |
| `.Some(.Snooze { secs })` | Reschedules after `secs` without burning an attempt |
| `.Some(.Discard { reason })` | Permanently marks `discarded` without retrying or alerting `Coroner` |
| `.Some(.Cancelled)` | Marks `cancelled` cleanly when `ctx.is_cancelled()` is true |
| `.None` | Unknown job kind. Released without burning an attempt and reported to `Coroner`, keeping rolling deploys safe |

Any error raised with `?` retries with backoff up to `max_attempts`, then marks the job `failed` and reports it to `djugular.Coroner`. Jobs run at least once, so write handlers to be idempotent.

```blood
pub layer CampWorker: djugular.drip.Worker needs { djugular.hemorm.Db, djugular.Configuration, djugular.capillary.Mailer, djugular.coroner.Scope } {
    fn perform(raw: djugular.drip.RawJob, ctx: djugular.drip.Ctx) -> Option<djugular.drip.Outcome> fails { djugular.Error, djugular.hemorm.Error, djugular.capillary.Error } {
        if CampJob.try_decode(raw)? is .Some(job) {
            return .Some(match job {
                .SendWelcome(j) => {
                    let found = djugular.auth.User.objects().filter { u => u.id.eq(j.user_id) }.first()?
                    match found {
                        .None => .Discard { reason: "user ${j.user_id} no longer exists" }
                        .Some(user) => {
                            djugular.capillary.send(.{ to: [user.email], subject: "Welcome", body: "Lights out at nine." })?
                            .Done
                        }
                    }
                }
                .NotifyParents(j) => {
                    if ctx.snoozes() < 3 && ctx.is_cancelled()? { return .Some(.Cancelled) }
                    let _ = Incident.objects().filter { i => i.id.eq(j.incident_id) }.first()?
                    .Done
                }
                .NightlyHeadCount(_) => {
                    djugular.coroner.crumb("head_count", "counting cabins")
                    ctx.heartbeat()?
                    ctx.progress(100, "all cabins counted")?
                    let _ = Incident.objects().filter { i => i.status.eq(.Unexplained) }.delete()?
                    .Done
                }
            })
        }
        .None
    }
}
```

`ctx` also exposes `ctx.job_id()`, `ctx.attempt()`, `ctx.max_attempts()`, `ctx.snoozes()`, and `ctx.scheduled_for()`. `ctx.heartbeat()`, `ctx.progress()`, and the job's outcome only count while this claim still holds the job: once its lease ran out and another worker claimed it, they change nothing.

Breadcrumbs, tags, and extras a job leaves with `djugular.coroner.crumb`, `tag`, and `extra` go into the [Coroner](coroner.md) report if it fails for good, along with the job's kind, queue, and attempt. With `--concurrency` above 1, jobs running side by side would share them, so they're left out. For multi-app projects, chain each app's `try_decode` inside one `SiteWorker`.

## Run them

Add `djugular.drip.app()` to `settings.apps` (and run `migrate`), register each app's `jobs: CampJob.specs()`, then provide your worker and a queue in `main`:

| Provide | What happens |
|---|---|
| `djugular.drip.Database` | Jobs wait in your database (inside `djugular.hemorm.atomic`) until `runworker` runs them |
| `djugular.drip.Immediate` | Jobs run synchronously right away, for quick local development (does not defer to transaction commit) |

Start workers with:

```text
blood run -- runworker [--queues mail,alerts] [--concurrency 4] [--once] [--shutdown-timeout 30]
```

On Control-C, `runworker --concurrency 2` and up waits `--shutdown-timeout` seconds (default `30`) for running jobs to finish, then stops waiting and names the jobs it left; their leases run out and another worker runs them again. With one worker, it stops after the current job.

`runworker` validates your jobs and schedules with `djugular.drip.check()`, claims jobs atomically across any number of worker processes, reclaims leases from crashed workers, prunes old completed jobs (`Settings.drip_retain_days`, default `7`), and stops gracefully on Control-C. [The admin](morgue.md) lists jobs, batches, and schedules with actions to retry failed jobs, cancel waiting jobs, or trigger a schedule immediately.

## Run jobs on a schedule

Add `schedules` to your app using any `@derive(djugular.drip.Job)` struct, including jobs with arguments:

```blood
pub fn app() -> djugular.App {
    djugular.App {
        name: "camp"
        models: [Incident.model()]
        jobs: CampJob.specs()
        schedules: [
            djugular.drip.cron("head_count", "0 21 * * *", NightlyHeadCount {}, .RunOnce),
            djugular.drip.cron("morning_alert", "0 8 * * 1-5", NotifyParents { incident_id: 1, urgent: false }, .Skip),
        ]
    }
}
```

Times use standard 5-field cron (or `@hourly`, `@daily`, `@weekly`, `@monthly`) in `Settings.time_zone` (`UTC`, `+05:30`, or a common zone name such as `America/Chicago`; one it can't read counts as UTC). `missed` controls what happens after downtime: `.RunOnce` (default: queue once no matter how many ticks were missed), `.Skip` (jump to the next future tick), or `.RunAll` (catch up missed ticks, up to 10 each tick; the rest follow on the next ones). A tick's jobs are queued in the same transaction that moves the schedule on, so a failed insert never uses up a tick. Multiple workers deduplicate schedules automatically, and each scheduled job receives its nominal tick time in `ctx.scheduled_for()`.

## Testing

Use `djugular.drip.Database` with `djugular.hemorm.Memory` for transactional, deterministic tests:

| Helper | What it does |
|---|---|
| `djugular.drip.enqueued_of<SendWelcome>()?` | Decode all enqueued jobs of one type |
| `djugular.drip.inspect(handle)?` | Read `state`, `attempt`, `snoozes`, `progress`, `error`, and `run_at` |
| `djugular.drip.run_next()?` / `djugular.drip.drain()?` | Execute due jobs (including unblocked callbacks) without advancing time |
| `djugular.drip.advance_secs(900)?` | Advance scheduled, snoozed, retry, and cron timers deterministically |
| `djugular.drip.cancel(handle)?` | Cancel a waiting job or flag a running job for cooperative cancellation |
| `djugular.drip.Ctx.fake()` | Construct a synthetic `Ctx` to call a handler function directly |
