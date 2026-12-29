# Error tracking

coroner is error tracking built for debugging and agents. It catches 500s, failed [drip](drip.md) jobs, gave-up [capillary](capillary.md) mail, [cache](cache.md) outages, and failed `/readyz` checks, groups them by fingerprint in an isolated SQLite file, hands an agent a scrubbed JSON dossier, scaffolds a `blood test`, and refuses to mark a bug proven fixed until a test reproduces the original fingerprint and passes on the current tree.

If you already use Sentry, GlitchTip, or Bugsink, swap in `djugular.coroner.Sentry` instead (or alongside it).

## Turn it on

`djugular.coroner` is a package of its own, next to `djugular`. Add `Dep { name: "djugular.coroner", caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio] }` to `deps` in your site's `package.blood`.

Provide `djugular.coroner.Sqlite` (its own WAL SQLite file, separate from your app database so a locked or down `camp.db` never blocks error recording), `djugular.coroner.IdentityScrubber`, and `djugular.coroner.Capture` before `visitors.Server` in `main`, and let `djugular.coroner.manage()` run the `coroner` command before `djugular.manage()`:

```blood
pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        djugular.Config(settings())
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        djugular.templatelet.Dir("templates")
        djugular.coroner.Sqlite("coroner.db", .{ release: "v1.0", environment: "production" })
        djugular.coroner.IdentityScrubber
        djugular.coroner.Capture
        visitors.Server
    } {
        if djugular.coroner.manage()? { return }
        djugular.manage()?
    }
}
```

`djugular.coroner.manage()` runs `coroner ...` and says it did, so `main` stops there. Before `runserver`, it files the crashes that the last run's trap slots recorded (see `trap_dir` below).

| Provide | What happens |
|---|---|
| `djugular.coroner.Sqlite("coroner.db", .{ ... })` | Stores issues, releases, events, and resolution proofs in an isolated WAL SQLite database (tables are created automatically) |
| `djugular.coroner.Memory(.{ ... })` | Synchronous in-memory store for tests |
| `djugular.coroner.Disabled` | The default: stores nothing |
| `djugular.coroner.IdentityScrubber` | The `Scrubber` that changes nothing. Secret Guard still runs. Stack your own on it (below) |
| `djugular.coroner.Capture` | Bridges `djugular.Coroner` reports into `Store`, falling back to scrubbed stderr if storage fails. It's a `djugular.Observer` too, so it has every request watched for the error context below |

Without coroner, djugular reports through `djugular.PrintCoroner`, which prints each report to stderr.

## Breadcrumbs, tags, and manual capture

Leave breadcrumbs and tags during a request or background job. On a 500, or a [drip](drip.md) job that fails for good, djugular snapshots them onto the report before unwinding. They go on `djugular.telemetry.Telemetry`: a request `Capture` watches gets one of its own, and outside a request `djugular.Host` provides `djugular.telemetry.JobTelemetry`, which `runworker` clears around each job. `djugular.telemetry` is a package of its own, beneath `djugular`, so add `Dep { name: "djugular.telemetry", caps: [.Clock, .Fs, .Net, .Random, .Stdio] }` to `deps` to name it:

```blood
fn check_boathouse(cabin: str) needs { djugular.Configuration, djugular.telemetry.Telemetry, djugular.coroner.Store, djugular.coroner.Scrubber } {
    djugular.coroner.tag("cabin", cabin.clone())
    djugular.coroner.crumb("boathouse", "counting canoes")
    djugular.coroner.extra("dock", "north")
    let _ = djugular.coroner.capture(.{
        level: .Warning
        message: "one canoe is missing"
        culprit: "camp.boathouse"
        fingerprint: ["missing-canoe", cabin.clone()]
    })
}
```

Use `djugular.coroner.with_scope` to attach temporary breadcrumbs and tags around a block. Even when the block fails with `?`, its scoped context stays attached to the captured failure:

```blood
fn run_headcount(count: i64) -> i64 needs { djugular.telemetry.Telemetry } fails { djugular.Error } {
    djugular.coroner.with_scope { mut s =>
        s.tag("job", "headcount")
        s.crumb("step", "checking eleven cabins")
        if count <= 0 { fail djugular.Error.Broken { message: "no counselors on site" } }
        count
    }?
}
```

Stack a custom `djugular.coroner.Scrubber` layer (`needs { djugular.coroner.Scrubber }`) after `IdentityScrubber` and before `Capture` to drop noisy events or redact app-specific fields before storage. Secret Guard always runs *after* your scrubber and *before* fingerprinting, persistence, or stderr fallback.

## What gets captured

With `Capture` provided, `@derive(djugular.Serve)` runs a cheap per-request recorder (bounded last-N ring buffer):

- Structured error identity (`source`, `error_kind`, `table`, `culprit`, `release`) so `djugular.hemorm.Error.DoesNotExist` and dynamic paths like `/incidents/42/` and `/incidents/99/` group cleanly instead of splintering.
- Last-N parameterized SQL queries, **including the failing query** and each query's row count (e.g. `SELECT ... FROM camp_incident WHERE id = ? -> 0 rows`), never storing bind values or raw SQL literals.
- Value-free input shape (query, form, and path parameter names, presence, empty vs non-empty, byte length, and whether a value parses as an integer), never storing raw input values.
- [Feature flags](tourniquet.md) the request checked with `is_on`, `require`, or `active_exposed` (`flag -> bool`), active `ribosome` locale, user role flags (`authenticated`, `is_staff`, `is_superuser`, never passwords or session keys), and exact `std.sys.Clock` timestamp.
- Breadcrumbs, tags, and extra entries from `djugular.telemetry.Telemetry`.

Blood traps (such as out-of-bounds indexing or division by zero) end the process immediately and cannot be caught in-process. `coroner` keeps small on-disk worker slots when `trap_dir` is set so the next `runserver` boot (through `djugular.coroner.manage()`) detects uncleared slots and files a `fatal` issue naming the method and route that was in flight.

## Agent dossier and triage CLI

Every operational command supports `--json` on stdout for scripts and agents:

```sh
blood run -- coroner list [--status open|resolved|all] [--release <r>] [--json]
blood run -- coroner show <issue_id> [--events 10] [--json]
blood run -- coroner repro <issue_id> [--helper "ask"] [--json]
blood run -- coroner verify <issue_id> --test "<test name>" [--json]
blood run -- coroner resolve <issue_id> --test "<test name>" [--release <r>] [--note "..."]
blood run -- coroner resolve <issue_id> --unproven --note "transient upstream outage"
blood run -- coroner reopen <issue_id>
blood run -- coroner prune [--days 30]
blood run -- coroner test-event
```

`coroner show <id> --json` returns one self-contained dossier: issue metadata, release history, prior resolution notes and proving test names (so a regression tells the next agent what was supposed to prevent it), SQL trail with row counts, input shape, active flags, and breadcrumbs. Attacker-controlled request strings (`path`, `message`, `extra`) live under an explicit `untrusted` section so agents treat them as data rather than instructions.

Releases are ordered by when `coroner` first saw them (not alphabetical comparison). Resolving an issue in `v1.0` keeps delayed events from `v1.0` quiet during a rolling deploy, and reopens the issue as a regression only when a strictly newer release fires it.

## Honest repro scaffolds and proof-carrying resolution

`coroner repro <id>` emits a `blood test` scaffold wired with the captured clock, flags, locale, user role, and `specimens.tray()` hints inferred from zero-row queries. Because a crash can depend on database state or POST payloads that were never stored for privacy, the scaffold always lists what was `captured`, what is `missing`, and what it `assumed` rather than pretending every generated test reproduces the crash out of the box.

To close the loop, run `coroner verify <id> --test "<test name>" --json` or `coroner resolve <id> --test "<test name>"`:

1. When the issue's release is a git commit SHA, `coroner` runs the candidate test in a temporary detached worktree at that commit and checks that it fails with the issue's **exact fingerprint** (catching empty-DB 404s or unrelated 500s).
2. It runs the same test on the current working tree and checks that it passes.
3. It reports one verdict: `fixed`, `reproduced`, `different_failure`, `not_reproduced`, or `inconclusive`. `coroner resolve --test` only marks the issue resolved when the verdict is `fixed` (use `--unproven --note "..."` for races or third-party outages).

`--test` names exactly one test, by its whole name (`blood test --exact`): a name that picks no test, or several, is `inconclusive`, so another test's failure can never be credited to yours. Keep the test in a `*_tests.blood` file. `coroner` copies that file into the old commit's worktree, and refuses (`inconclusive`) when the file can't be found or copied, or when it isn't a test file, since copying source code would carry the fix back into the commit that crashed. When the working tree has uncommitted changes, the resolution's `fix_commit` ends in `-dirty`, because the fix isn't in that commit yet.

## Export to Sentry, GlitchTip, or Bugsink

Provide `djugular.coroner.Sentry` to forward scrubbed `Coroner` reports as standard Sentry Envelope payloads over `http.Client`:

```blood
fn sentry_dsn(raw: djugular.env.Secret) -> djugular.coroner.SentryOptions {
    djugular.coroner.SentryOptions {
        dsn: raw.clone()
        release: "v1.0"
        environment: "production"
    }
}
```

Provide `Sentry` inside the `provide` that holds `Sqlite`, `IdentityScrubber`, and `Capture` (or over just `djugular.coroner.Disabled` and `IdentityScrubber`, to keep nothing locally), so it can wrap them:

```blood
fn serve_with_sentry(dsn: djugular.env.Secret) needs { djugular.Host, std.tasks.Tasks, http.Client } fails { djugular.Error, sql.Error } {
    provide {
        djugular.Config(settings())
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        djugular.templatelet.Dir("templates")
        djugular.coroner.Sqlite("coroner.db", .{ release: "v1.0" })
        djugular.coroner.IdentityScrubber
        djugular.coroner.Capture
    } {
        provide { djugular.coroner.Sentry(sentry_dsn(dsn)), visitors.Server } {
            if djugular.coroner.manage()? { return }
            djugular.manage()?
        }
    }
}
```

Reports go to Sentry first. Ones Sentry can't take (a network failure, a bad DSN) are handed, scrubbed, to the `Coroner` inside it, so they aren't lost. Set `forward: true` in `SentryOptions` to hand every report on, so issues are both sent to Sentry and kept for `repro`, `verify`, and `show --json`; those need `Sqlite` or `Memory` underneath. Requests keep breadcrumbs while `Capture` watches them; jobs always do.

## Testing

Provide `djugular.coroner.Memory`, `djugular.coroner.IdentityScrubber`, and `djugular.coroner.Capture` in tests for synchronous, zero-disk capture:

```blood
test "coroner groups dynamic ids and scrubs secrets" {
    provide { djugular.Host, djugular.coroner.IdentityScrubber } {
        provide {
            djugular.Config(settings())
            djugular.coroner.Memory(.{ release: "v1.0" })
            djugular.coroner.Capture
        } {
            djugular.Coroner.failed(.{ method: "GET", path: "/incidents/42/", route: .Some("/incidents/{id}/"), error: "row id=42" })
            djugular.Coroner.failed(.{ method: "GET", path: "/incidents/99/", route: .Some("/incidents/{id}/"), error: "row id=99" })
            let issues = djugular.coroner.issues()?
            assert issues.len() == 1
            assert issues[0].count == 2
        }
    }
}
```
