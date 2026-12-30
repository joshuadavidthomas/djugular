# Debug toolbar and profiler

vitals is a debug toolbar, a list of recent requests, and a query profiler for tests. Check a page's vitals while it's still alive, look back at JSON answers and redirects at `/__vitals/`, and read the same panels on [the autopsy](views.md#stop-early) when a view fails. It measures your server, not the browser's Core Web Vitals.

> [!CAUTION]
> vitals shows SQL queries, headers, and session keys. It runs only when `debug` is on **and** the visitor's peer address is in `internal_ips` (`["127.0.0.1", "::1"]` by default). Never turn on `debug` for a site other people can reach.

## Set it up

`djugular.vitals` is a package of its own, next to `djugular`. Add `Dep { name: "djugular.vitals", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` to `deps` in your site's `package.blood`.

Provide `djugular.vitals.Monitor(...)` before `visitors.Server` in `main`. It's a `djugular.Observer`, which the server asks about each request, so the server has to see it:

```blood
pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        tls.Unaudited
        djugular.Config(settings())
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        djugular.templatelet.Dir("templates")
        djugular.vitals.Monitor(.{
            history: 50
            slow_query_ms: 20
            explain_slow: true
            also_redact: ["secret_note"]
        })
        visitors.Server
    } {
        djugular.manage()?
    }
}
```

It works with [coroner](coroner.md)'s `Capture`, in either order. `djugular.vitals.Monitor(.{})` has the defaults: `history: 50`, `slow_query_ms: 50`, `explain_slow: false` and `capture_params: false`. Setting `explain_slow: true` automatically attaches read-only `EXPLAIN` plans to slow `SELECT` queries, and `GET /__vitals/{id}/explain/{idx}` computes a plan on demand for any recorded read-only `SELECT` (strictly refusing writes, CTEs, and stacked statements; never `EXPLAIN ANALYZE`). On PostgreSQL it runs `EXPLAIN (GENERIC_PLAN, FORMAT TEXT)` (keeping `$n` parameters intact); on Cloudflare D1 and Turso it runs `EXPLAIN QUERY PLAN`; on local `bsqlite` (which doesn't implement `EXPLAIN`), it returns a labeled read-only `sqlite_master` index estimate. `also_redact` adds fields to hide. Passwords, tokens, cookies, `Authorization` headers and `@djugular.hemorm.Model(secret: true)` fields are always hidden. The values in queries are hidden too, unless you set `capture_params: true`. Finding duplicate and N+1 queries works either way, from a hash of the values.

When `debug` is off or the visitor is outside `internal_ips`, vitals does nothing. No trace is allocated, no wrapper runs, no diagnostic header or HTML is added, and `/__vitals/` answers `404`.

The visitor's address is worked out the same way as for [login lockouts](auth.md), and when it isn't known, the visitor isn't internal. Blood's server doesn't tell djugular a socket's address, so:

- `runserver`, or any server with `debug` on listening on `127.0.0.1`, hears only this machine, so a visitor whose request has no `X-Forwarded-For`, `X-Real-IP`, or `Forwarded` header is `127.0.0.1`.
- A visitor sent by a proxy is known only with `trust_proxy_headers: true` in your [settings](project.md#settings). Then the first address in `X-Forwarded-For` is used, or else `X-Real-IP`. Without it, those headers are ignored, so nobody gets in by sending `X-Forwarded-For: 127.0.0.1`, and a proxy on the same machine doesn't make every visitor look local.
- With `debug` off, the address is known only from a trusted proxy.

In tests, say where a visit comes from with `djugular.testing.client().from_ip("127.0.0.1")`. A test client without an address isn't internal.

## Read it

| Panel | What it shows |
|---|---|
| Pulse | Total duration, database time, template time, and custom span waterfall |
| Queries | Parameterized SQL, duration, row count, duplicate and N+1 groups, `select_related` hints, and active span tags |
| Templates | Each template loaded during the request and how long it took |
| Jobs | Background [jobs](drip.md) queued during the request |
| Request | Matched route, method, path, status, scrubbed headers, query and POST keys, and session keys |
| History | Ring buffer of the last `history` requests, including JSON APIs, Inertia XHRs, redirects, and 500/404 autopsies |

Monitored responses carry `Server-Timing` and `X-Vitals-Id` headers. Full HTML responses get a collapsible side toolbar injected before `</body>`; HTMX partials and non-HTML responses are left alone and can be inspected at `/__vitals/` (which does not record its own requests).

## Find N+1 queries and add spans

The usual cause of a slow page is a loop that follows a foreign key, one query per row:

```blood
fn bylines_slow() -> Vec<str> needs { djugular.hemorm.Db, djugular.telemetry.Telemetry } fails { djugular.hemorm.Error } {
    djugular.vitals.span("load_bylines", || {
        let names: Vec<str> = []
        for incident in Incident.objects().all()? {
            names.push(incident.reporter.get()?.username.clone())
        }
        names
    })?
}
```

Even without a span, vitals points out the same table looked up by id again and again (`auth_user queried by id 4 times, consider .select_related(...)`). `djugular.vitals.span("name", || { ... })` and `djugular.vitals.note("cache", "miss")` label queries, and add to the Pulse panel's waterfall. Both do nothing when no trace is kept. They need `djugular.telemetry.Telemetry`, which a view has in `djugular.Web`. To name it in a `needs` of your own, as below, add `Dep { name: "djugular.telemetry", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` to `deps`.

Load the rows together with [`select_related`](hemorm.md#follow-a-foreign-key) so one query answers the loop:

```blood
fn bylines() -> Vec<str> needs { djugular.hemorm.Db, djugular.telemetry.Telemetry } fails { djugular.hemorm.Error } {
    djugular.vitals.span("load_bylines", || {
        let names: Vec<str> = []
        let rows = Incident.objects().select_related { i => i.reporter }.all()?
        for incident in rows {
            names.push(incident.reporter.get()?.username.clone())
        }
        names
    })?
}
```

## Assert query budgets in tests

To make sure an N+1 query doesn't come back, provide `djugular.vitals.Profiler` in a test, beside `djugular.hemorm.Memory` and `djugular.templatelet.Memory`. It's `djugular.telemetry.Recording`, which keeps a trace of everything, with `djugular.telemetry.WatchDb` and `djugular.telemetry.WatchTemplates` writing to it:

```blood
fn check_bylines() needs { djugular.hemorm.Db, djugular.templatelet.Templates, std.sys.Clock } fails { djugular.Error, djugular.hemorm.Error } {
    provide { djugular.vitals.Profiler } {
        let (_, prof) = djugular.vitals.capture(|| { bylines()? })?
        prof.assert_budget(.{
            max_queries: 1
            max_duplicates: 0
            max_similar: 0
            max_n_plus_one: 0
        })?
    }
}
```

| Helper | What it does |
|---|---|
| `djugular.vitals.capture(\|\| { ... })?` | Runs the block and returns `(value, Profile)` of what it did. Fails if `Profiler` wasn't provided, so a test can't pass by counting nothing |
| `djugular.vitals.profile(\|\| { try { ... } })?` | Runs a block that can't fail and returns `(value, Profile)`, so the profile is kept even if a call inside fails |
| `prof.over_budget(budget)` | Returns `Option<BudgetViolation>` without failing, for a test that expects one |
| `djugular.vitals.assert_queries(max, \|\| { ... })?` | Fails if the block runs more than `max` queries |
| `djugular.vitals.assert_no_n_plus_one(\|\| { ... })?` | Fails if any query ran more than once, with the same or different values |
| `djugular.vitals.history()` and `djugular.vitals.find(id)` | Read the requests `Monitor` kept, found by the `X-Vitals-Id` header, without reading the toolbar's HTML. They need `djugular.vitals.History`, which `Monitor` provides |
| `djugular.vitals.explain_query(sql)` and `explain_profile(prof)` | Run read-only `EXPLAIN` (never `EXPLAIN ANALYZE`) on a `SELECT` query or every slow `SELECT` in a `Profile`, returning `None` for writes, CTEs, or stacked statements |

Both the toolbar and test budgets count queries the same way:

| Metric | Meaning |
|---|---|
| Duplicate queries | Extra runs of the exact same SQL fingerprint and param hash (3 identical runs = 2 duplicates) |
| Similar queries | Extra runs of the same SQL fingerprint with different params |
| N+1 groups | Any SQL fingerprint executed 2 or more times in one trace, with identical or differing params |
