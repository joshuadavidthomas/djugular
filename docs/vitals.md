# Debug toolbar and profiler

vitals is a server-side debug toolbar, standalone request inspector, and test query profiler (your site's live health on the server, not browser Core Web Vitals). Check it while a page is alive, browse JSON/redirect history at `/__vitals/`, and inspect the same captured panels on [the autopsy](views.md#stop-early) when a view fails.

> [!CAUTION]
> vitals shows SQL queries, headers, and session keys. It runs only when `debug` is on **and** the visitor's peer address is in `internal_ips` (`["127.0.0.1", "::1"]` by default). Never turn on `debug` for a site other people can reach.

## Turn it on

Provide `djugular.vitals.Monitor(...)` after `visitors.Server` in `main`:

```blood
pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        djugular.Config(settings())
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        hemorm.Sql
        templatelet.Dir("templates")
        visitors.Server
        djugular.vitals.Monitor(.{
            history: 50
            slow_query_ms: 20
            also_redact: ["secret_note"]
        })
    } {
        djugular.manage()?
    }
}
```

Use `djugular.vitals.Monitor(.{})` for the defaults (`history: 50`, `slow_query_ms: 50`, `capture_params: false`). `also_redact` is strictly additive — built-in redaction for passwords, tokens, cookies, authorization headers, and `@hemorm.Model(secret: true)` fields is always on. Query parameter values stay hidden unless you opt in with `capture_params: true`; duplicate and N+1 grouping work from hashed params either way.

When `debug` is off or the visitor is not in `internal_ips`, vitals does nothing: no per-request trace allocation, no wrapper layers, no diagnostic headers, no HTML injection, and `/__vitals/` answers `404`.

## Read it

| Panel | What it shows |
|---|---|
| Pulse | Total duration, database time, template time, and custom span waterfall |
| Queries | Parameterized SQL, duration, row count, duplicate and N+1 groups, automatic `select_related` hints, and active span tags |
| Templates | Each template loaded during the request and how long it took |
| Drip | Background [jobs](drip.md) queued during the request |
| Request | Matched route, method, path, status, scrubbed headers, query/POST keys, and session keys |
| History | Ring buffer of the last `history` requests, including JSON APIs, Inertia XHRs, redirects, and 500/404 autopsies |

Every monitored response carries `Server-Timing` and `X-Vitals-Id` headers. Full HTML responses get the collapsible side toolbar injected before `</body>` (skipping HTMX partials and non-HTML responses). Redirects, JSON APIs, and XHRs are inspectable at `/__vitals/` (which never records its own requests).

## Find N+1 queries and add spans

The usual cause of a slow page is a loop that follows a foreign key, one query per row:

```blood
fn bylines_slow() -> Vec<str> needs { hemorm.Db, djugular.vitals.Trace } fails { hemorm.Error } {
    djugular.vitals.span("load_bylines", || {
        let names: Vec<str> = []
        for incident in Incident.objects().all()? {
            names.push(incident.reporter.get()?.username.clone())
        }
        names
    })?
}
```

Even without a span, vitals automatically flags repeated primary-key lookups by table (e.g. `auth_user queried by id 4 times — consider .select_related(...)`). Adding `djugular.vitals.span("name", || { ... })` or `djugular.vitals.note("cache", "miss")` labels queries and adds entries to the Pulse waterfall.

Load the rows together with [`select_related`](hemorm.md#follow-a-foreign-key) so one query answers the loop:

```blood
fn bylines() -> Vec<str> needs { hemorm.Db, djugular.vitals.Trace } fails { hemorm.Error } {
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

Provide `djugular.vitals.Profiler` in a test alongside `hemorm.Memory` / `templatelet.Memory` to catch N+1 regressions automatically:

```blood
fn check_bylines() needs { hemorm.Db, templatelet.Templates, std.sys.Clock } fails { djugular.Error, hemorm.Error } {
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

- `djugular.vitals.capture(|| { ... })?` — runs the block with a fresh trace slot and returns `(value, Profile)` (fails loudly if `Profiler` wasn't provided, preventing false-0 passes).
- `djugular.vitals.profile(|| { try { ... } })?` — runs an infallible block and returns `(value, Profile)`, keeping the `Profile` even when an inner operation fails.
- `prof.over_budget(budget)` — returns `Option<BudgetViolation>` without failing, for negative tests.
- `djugular.vitals.assert_queries(max, || { ... })?` and `djugular.vitals.assert_no_n_plus_one(|| { ... })?` — concise shorthands.
- `djugular.vitals.history()` and `djugular.vitals.find(id)` — inspect recorded HTTP requests (correlating with the `X-Vitals-Id` response header) directly in tests without scraping HTML.

Definitions used by both the toolbar and test budgets:

- **Duplicate queries:** extra runs of the exact same SQL fingerprint and param hash (3 identical runs = 2 duplicates).
- **Similar queries:** extra runs of the same SQL fingerprint with different params.
- **N+1 groups:** any SQL fingerprint executed 2 or more times in one trace (whether params repeat or differ).
