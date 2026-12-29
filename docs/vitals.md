# Debug toolbar and profiler

vitals is a server-side debug toolbar, request inspector, and test query profiler. Check it while a page is alive, browse past JSON and redirect responses at `/__vitals/`, and read the same panels on [the autopsy](views.md#stop-early) when a view fails. It measures your server, not browser Core Web Vitals.

> [!CAUTION]
> vitals shows SQL queries, headers, and session keys. It runs only when `debug` is on **and** the visitor's peer address is in `internal_ips` (`["127.0.0.1", "::1"]` by default). Never turn on `debug` for a site other people can reach.

## Turn it on

`djugular.vitals` is a package of its own, next to `djugular`. Add `Dep { name: "djugular.vitals", caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio] }` to `deps` in your site's `package.blood`.

Provide `djugular.vitals.Monitor(...)` before `visitors.Server` in `main`. It's a `djugular.Observer`, which the server asks about each request, so the server has to see it:

```blood
pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        djugular.Config(settings())
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        djugular.templatelet.Dir("templates")
        djugular.vitals.Monitor(.{
            history: 50
            slow_query_ms: 20
            also_redact: ["secret_note"]
        })
        visitors.Server
    } {
        djugular.manage()?
    }
}
```

It goes with [coroner](coroner.md)'s `Capture`, in either order. Pass `djugular.vitals.Monitor(.{})` for the defaults (`history: 50`, `slow_query_ms: 50`, `capture_params: false`). `also_redact` only adds fields; built-in redaction for passwords, tokens, cookies, authorization headers, and `@djugular.hemorm.Model(secret: true)` fields stays on. Query parameter values stay hidden unless you set `capture_params: true`, while duplicate and N+1 grouping work from hashed params either way.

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

Even without a span, vitals flags repeated primary-key lookups by table (`auth_user queried by id 4 times, consider .select_related(...)`). Call `djugular.vitals.span("name", || { ... })` or `djugular.vitals.note("cache", "miss")` to label queries and add entries to the Pulse waterfall. Both need `djugular.telemetry.Telemetry`, which every view has in `djugular.Web` (name it with the [`djugular.telemetry` dep](coroner.md#breadcrumbs-tags-and-manual-capture)), and do nothing when no trace is kept.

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

Provide `djugular.vitals.Profiler` in a test alongside `djugular.hemorm.Memory` and `djugular.templatelet.Memory` to catch N+1 regressions. It's `djugular.telemetry.Recording`, which keeps a trace of everything, with `djugular.telemetry.WatchDb` and `djugular.telemetry.WatchTemplates` recording into it:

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
| `djugular.vitals.capture(\|\| { ... })?` | Runs the block and returns `(value, Profile)` of what it did. Fails if `Profiler` wasn't provided, preventing false-zero passes. |
| `djugular.vitals.profile(\|\| { try { ... } })?` | Runs an infallible block and returns `(value, Profile)`, keeping the profile even if an inner call fails. |
| `prof.over_budget(budget)` | Returns `Option<BudgetViolation>` without failing, for negative tests. |
| `djugular.vitals.assert_queries(max, \|\| { ... })?` | Asserts the block runs at most `max` queries. |
| `djugular.vitals.assert_no_n_plus_one(\|\| { ... })?` | Asserts no SQL fingerprint ran two or more times. |
| `djugular.vitals.history()` and `djugular.vitals.find(id)` | Reads the requests `Monitor` kept (matched by the `X-Vitals-Id` header) without scraping HTML. They need `djugular.vitals.History`, which `Monitor` provides. |

Both the toolbar and test budgets count queries the same way:

| Metric | Meaning |
|---|---|
| Duplicate queries | Extra runs of the exact same SQL fingerprint and param hash (3 identical runs = 2 duplicates) |
| Similar queries | Extra runs of the same SQL fingerprint with different params |
| N+1 groups | Any SQL fingerprint executed 2 or more times in one trace, with identical or differing params |
