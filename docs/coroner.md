# Error tracking

coroner is error tracking. Something always goes wrong at camp, and coroner writes down what, where, and how often. It catches 500s, [drip](drip.md) jobs that fail for good, [capillary](capillary.md) mail it gave up on, [cache](cache.md) outages and failed `/readyz` checks, and groups each kind by its fingerprint in a SQLite file of its own.

From there it's built for whoever does the debugging, person or agent. `coroner show` gives a scrubbed JSON report of an issue, `coroner repro` writes a `blood test` to start from, and `coroner resolve` won't call a bug fixed until a test fails the same way on the commit that crashed and passes on yours.

If you already use Sentry, GlitchTip or Bugsink, [send reports there](#send-reports-to-sentry-glitchtip-or-bugsink) instead, or as well.

## Set it up

`djugular.coroner` is a package of its own, next to `djugular`. Add `Dep { name: "djugular.coroner", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` to `deps` in your site's `package.blood`.

Provide `djugular.coroner.Sqlite`, `djugular.coroner.IdentityScrubber` and `djugular.coroner.Capture` before `visitors.Server` in `main`, and let `djugular.coroner.manage()` go before `djugular.manage()`, so it can run the `coroner` command. `Sqlite` keeps its own file, apart from your site's database, so a locked `camp.db` never stops an error being written down:

```blood
pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        tls.Unaudited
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

`djugular.coroner.manage()` runs `coroner ...` and says it did, so `main` stops there. Before `runserver`, it files the [crashes the last run left behind](#what-gets-captured).

| Provide | What happens |
|---|---|
| `djugular.coroner.Sqlite("coroner.db", .{ ... })` | Keeps issues, releases, events and the proof that each was fixed in a SQLite file of its own, which makes its own tables |
| `djugular.coroner.Memory(.{ ... })` | Keeps them in memory, for [tests](#test-it) |
| `djugular.coroner.Disabled` | The default: stores nothing |
| `djugular.coroner.IdentityScrubber` | The `Scrubber` that changes nothing. Secret Guard still runs. Stack your own on it (below) |
| `djugular.coroner.Capture` | Hands each `djugular.Coroner` report to the `Store`, or prints it, scrubbed, if that fails. It's a `djugular.Observer` too, so it watches every request for [the context](#what-gets-captured) to go with an error |

Without coroner, djugular reports through `djugular.PrintCoroner`, which prints each report to stderr.

## Breadcrumbs and tags

Leave breadcrumbs and tags as a request or a job goes along. On a 500, or a [drip](drip.md) job that fails for good, they go on the report. They're kept in `djugular.telemetry.Telemetry`: each request `Capture` watches gets one of its own, and outside a request `djugular.Host` provides `djugular.telemetry.JobTelemetry`, which `runworker` empties around each job.

A view has `Telemetry` in `djugular.Web`. To name it in a `needs` of your own, as below, add `Dep { name: "djugular.telemetry", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` to `deps` too:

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

`djugular.coroner.with_scope` keeps breadcrumbs and tags for one block. If the block fails, they stay on the report:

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

To drop reports you don't want, or take out fields of your own before anything is kept, write a `djugular.coroner.Scrubber` layer that `needs { djugular.coroner.Scrubber }`, and provide it after `IdentityScrubber` and before `Capture`. [Secret Guard](env.md#secret-guard) runs after your scrubber, and before the report is fingerprinted, kept or printed.

## What gets captured

With `Capture` provided, `@derive(djugular.Serve)` keeps a short record of each request, and puts it on the report if the request fails:

- What failed (`source`, `error_kind`, `table`, `culprit` and `release`), so a `djugular.hemorm.Error.DoesNotExist` at `/incidents/42/` and another at `/incidents/99/` are one issue, not two.
- The last few SQL queries, the one that failed included, with how many rows each gave, such as `SELECT ... FROM camp_incident WHERE id = ? -> 0 rows`. The values in them are never kept.
- The shape of what was sent: the names of query, form and path parameters, whether each was empty, how long it was, and whether it was a number. The values are never kept.
- The [feature flags](tourniquet.md) the request checked, and how each came out, the [language](ribosome.md), whether the visitor was logged in, staff or a superuser (never their password or session key), and the time on `std.sys.Clock`.
- Breadcrumbs, tags, and extra entries from `djugular.telemetry.Telemetry`.

A Blood trap, such as an index out of range or a division by zero, ends the process at once, and nothing in it can catch that. With `trap_dir` set, coroner keeps a small file for each worker saying what it's doing. The next time `runserver` starts, `djugular.coroner.manage()` finds the ones that were never cleared, and files a `fatal` issue naming the method and route each was answering.

## Commands

The commands that read issues take `--json`, for scripts and agents:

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

`coroner show <id> --json` gives everything about one issue: when and in which releases it happened, how it was fixed before and which test proved it (so whoever sees it come back knows what was meant to stop it), the SQL with row counts, the shape of what was sent, the flags and the breadcrumbs. Anything a visitor could have written, such as `path`, `message` and `extra`, is under `untrusted`, so an agent reads it as data and not as instructions.

Releases are in the order coroner first saw them, not alphabetical order. An issue resolved in `v1.0` stays resolved while late reports from `v1.0` trickle in during a rolling deploy, and opens again only when a newer release has it.

## Prove a fix

`coroner repro <id>` writes the start of a `blood test`, with the clock, flags, language and kind of user from the report, and [specimens](specimens.md) for the queries that found no rows. A crash can depend on rows or a form that were never kept, so the test lists what was `captured`, what's `missing` and what it `assumed`. It won't reproduce every crash as it stands.

Once your test fails for the right reason, run `coroner verify <id> --test "<test name>" --json`, or `coroner resolve <id> --test "<test name>"`:

1. If the issue's release is a git commit, coroner checks that commit out in a temporary worktree, runs the test there, and checks that it fails with the issue's exact fingerprint. A 404 from an empty database, or some other 500, doesn't count.
2. It runs the same test on your working tree, and checks that it passes.
3. It gives one verdict: `fixed`, `reproduced`, `different_failure`, `not_reproduced` or `inconclusive`. `coroner resolve --test` marks the issue resolved only when it's `fixed`. For a race, or somebody else's outage, use `--unproven --note "..."`.

`--test` names exactly one test, by its whole name (`blood test --exact`): a name that picks no test, or several, is `inconclusive`, so another test's failure can never be credited to yours. Keep the test in a `*_tests.blood` file. `coroner` copies that file into the old commit's worktree, and refuses (`inconclusive`) when the file can't be found or copied, or when it isn't a test file, since copying source code would carry the fix back into the commit that crashed. When the working tree has uncommitted changes, the resolution's `fix_commit` ends in `-dirty`, because the fix isn't in that commit yet.

## Send reports to Sentry, GlitchTip or Bugsink

`djugular.coroner.Sentry` sends each scrubbed report as a Sentry envelope, over `http.Client`:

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
fn serve_with_sentry(dsn: djugular.env.Secret) needs { djugular.Host, tls.Tls, std.tasks.Tasks, http.Client } fails { djugular.Error, sql.Error } {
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

## Test it

In a test, provide `djugular.coroner.Memory`, `djugular.coroner.IdentityScrubber` and `djugular.coroner.Capture`. Reports are kept at once, in memory:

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
