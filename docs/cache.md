# Caching

Keep the answer to something slow. Typed keys check their placeholders at compile time, concurrent misses share one loader call, tags invalidate by generation, and backends swap as Blood layers.

## Set it up

`djugular.cache` is a package of its own, next to `djugular`. Add `Dep { name: "djugular.cache", caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio] }` to `deps` in your site's `package.blood`.

Provide a [backend](#backends) in `main`, and `djugular.cache.Fragments` after your templates if they use [`{% cache %}`](#cache-parts-of-a-template). `djugular.Web` doesn't include the cache, so a view that uses it lists `djugular.cache.Cache` in `needs`, and so does the function with `@derive(djugular.Serve)`. Provide `djugular.cache.WatchCache` inside that function, so [vitals](#observability-in-vitals) sees each request's cache operations:

```blood
@derive(djugular.Serve)
fn visitors(mut req: http.Request) -> http.Response needs { djugular.Web, djugular.cache.Cache, std.sys.Clock } {
    provide { djugular.cache.WatchCache, Urls, Site.App } { http.App.handle(mut req) }
}

pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        djugular.Config(settings())
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        djugular.templatelet.Dir("templates")
        djugular.cache.Fragments
        djugular.cache.Memory(.{})
        visitors.Server
    } {
        djugular.manage()?
    }
}
```

## Typed cache keys

Declare a cache entry as a struct with `@derive(djugular.cache.Key)`. Its format, TTL, version, and invalidation tags live in one place, and the compiler verifies every `{field}` placeholder against the struct:

```blood
@derive(std.Json, djugular.templatelet.Context)
pub struct IncidentCard {
    pub id: i64
    pub title: str
}

@derive(djugular.cache.Key)
@djugular.cache.Key(
    template: "camp:incident:{id}"
    ttl: 300
    version: 1
    tags: "incident:{id}"
)
pub struct IncidentCardKey {
    pub id: i64
}

fn load_incident_card(id: i64) -> IncidentCard needs { djugular.hemorm.Db } fails { djugular.hemorm.Error } {
    let row = Incident.objects().filter { i => i.id.eq(id) }.get()?
    IncidentCard { id: row.id, title: row.title.clone() }
}

fn cached_card(id: i64) -> IncidentCard needs { djugular.hemorm.Db, djugular.cache.Cache } fails { djugular.Error, djugular.hemorm.Error } {
    djugular.cache.fetch(IncidentCardKey { id }, || { load_incident_card(id)? })?
}
```

Concurrent misses for the same key and tag generation coalesce in process, so the loader runs once and every waiting request shares the result. Tag generations are read before the loader runs and seeded with a non-zero nonce so an eviction or restart cannot resurrect stale data. If cached JSON fails to decode after a deploy, `fetch` treats it as a miss and recomputes instead of throwing a 500.

After a write commits, call `djugular.cache.invalidate_tags(IncidentCardKey { id })?` or `djugular.cache.invalidate_tag("incidents")?`. Invalidation bumps a generation counter in O(1) and never scans keys.

| Typed operation | What it does |
|---|---|
| `djugular.cache.fetch(key, \|\| { ... })?` | Read, or coalesce concurrent misses and store using `key`'s TTL, version, and tags |
| `djugular.cache.get_key<K, V>(key)?` | Read `Option<V>` using `key`'s version and tags |
| `djugular.cache.put(key, value)?` | Store `value` using `key`'s TTL, version, and tags |
| `djugular.cache.evict(key)?` | Delete `key`'s entry |
| `djugular.cache.invalidate_tags(key)?` | Bump every tag declared on `key` |
| `djugular.cache.invalidate_tag("incidents")?` | Bump one tag's generation counter |

## String keys for one-offs

For quick lookups or dynamic keys, the string-key helpers work on anything that derives `std.Json`:

```blood
fn count_inactive_users() -> u64 needs { djugular.hemorm.Db } fails { djugular.hemorm.Error } {
    User.objects().filter { u => u.is_active.eq(false) }.count()?
}

fn body_count() -> u64 needs { djugular.hemorm.Db, djugular.cache.Cache } fails { djugular.Error, djugular.hemorm.Error } {
    djugular.cache.get_or_set("body_count", 300, || { count_inactive_users()? })?
}
```

There's also `get`, `set`, `delete`, `get_many`, `set_many`, and tagged variants (`get_tagged`, `set_tagged`, `get_or_set_tagged`):

```blood
fn forget() needs { djugular.cache.Cache } fails { djugular.Error } {
    djugular.cache.set("weather", "Fog on the lake", 60)?
    let found: Option<str> = djugular.cache.get("weather")?
    if found is .Some(_) { djugular.cache.delete("weather")? }
}
```

## Atomic counters and locks (`Counters`)

Atomic `add` (set-if-absent) and `incr` live on a separate service, `djugular.cache.Counters`. Backends that guarantee atomicity (`Memory`, `Database`, `RespStore`, `Memcached`) provide both `Cache` and `Counters`. Eventually-consistent or no-op backends (`CloudflareKv`, `Disabled`) provide only `Cache`, so trying to use an atomic lock or counter on them fails to compile:

```blood
@derive(djugular.cache.Key)
@djugular.cache.Key(template: "camp:sightings:{day}", ttl: 86400, version: 1)
pub struct SightingsKey { pub day: str }

fn record_sighting(day: str) -> i64 needs { djugular.cache.Cache, djugular.cache.Counters } fails { djugular.Error } {
    djugular.cache.incr_key(SightingsKey { day: day.clone() }, 1)?
}
```

String helpers `djugular.cache.add(key, value, ttl_secs)` and `djugular.cache.incr(key, delta, ttl_secs)` are available whenever `Counters` is provided.

## Cache parts of a template

Keep an expensive HTML fragment with `{% cache %}`. Pass a name, how many seconds to keep it, optional vary-on expressions, and optional `tags=[...]`:

```html
{% cache "noticeboard", 300, user.id, tags=["incidents"] %} ... {% endcache %}
```

The tag keeps fragments in your `djugular.cache.Cache` through `djugular.cache.Fragments`, which goes after the templates in `main`. Without `Fragments`, or with `Disabled`, the block renders every time. On a site with [more than one language](ribosome.md), each fragment is kept per language. Referencing `{{ csrf_input }}` or `{{ csrf_token }}` inside `{% cache %}` fails with a template error so per-visitor tokens are never cached and shared across visitors.

## Cache whole HTTP responses

Wrap a public read-only view with `djugular.cache.page`:

```blood
fn stats_page() -> http.Response needs { djugular.Web, djugular.cache.Cache } fails { djugular.Error } {
    djugular.cache.page(60, .{ tags: ["stats"], vary: ["Accept-Language"], etag: true }, || {
        http.Response.text(200, "All quiet at Camp Redwater.")
    })?
}
```

`page` bypasses the cache for:

- non-`GET`/`HEAD` requests
- requests carrying an `Authorization` header or a `sessionid` or `session` cookie
- [Inertia](inertia.md) requests (`X-Inertia`, `X-Inertia-Partial-Data`, `X-Inertia-Partial-Component`), so their JSON is never cached and never served to a browser loading the page, nor HTML to Inertia
- responses that set a `Set-Cookie` header, return a status other than `200`, generated a CSRF token (`Request.csrf`), carry `X-Inertia`, or say `Cache-Control: private`, `no-store` or `no-cache` (in the response, or in `cache_control`)

htmx requests (`HX-Request`, `HX-Boosted`, `HX-Target`, `HX-History-Restore-Request`) are cached apart from full page loads. A cached response comes back with its exact bytes and every header it was sent with, such as `Content-Security-Policy`.

`HEAD` requests never overwrite a cached `GET` body. When `etag: true` (the default), matching `If-None-Match` requests answer `304 Not Modified` with the preserved `ETag` header.

On a site with [more than one language](ribosome.md), each language gets its own copy.

A page that uses a [CSP nonce](middleware.md) (`{{ csp_nonce }}`, or `vite_head` with a `'nonce'` in `Settings.csp`) can still be cached. Each answer from the cache gets the visitor's own fresh nonce, in its `<script nonce>` and in the `Content-Security-Policy` header alike. Such a page differs every time, so it has no `ETag` and never answers `304`.

## Backends

Every backend is a Blood layer, named by protocol or storage rather than locked to one vendor:

| Provide | Backed by | Provides | `needs` |
|---|---|---|---|
| `djugular.cache.Memory(.{})` | Bounded in-process LRU (`max_entries: 10_000`, `max_bytes: 64 MB`), TTL, and non-evicting tag table | `Cache`, `Counters` | `Clock` |
| `djugular.cache.Database(.{})` | Your `djugular.hemorm.Db` (add `djugular.cache.app()` to `Settings.apps` for migrations and `morgue` admin) | `Cache`, `Counters` | `djugular.hemorm.Db`, `Clock`, `Coroner` |
| `djugular.cache.RespStore("valkey://localhost:6379", .{})` | RESP2/3 over TCP/TLS (`valkey://`, `valkeys://`, `redis://`, `rediss://`; works with Valkey, Redis, Dragonfly, KeyDB, Garnet). Also `RespStore.Secret(env.cache_url, .{})` | `Cache`, `Counters` | `Net`, `Dns`, `Poll`, `Clock`, `Random`, `TlsRoots`, `Coroner` |
| `djugular.cache.Memcached("memcached://localhost:11211", .{})` | Memcached ASCII protocol over TCP with safe key sanitization | `Cache`, `Counters` | `Net`, `Dns`, `Poll`, `Clock`, `Coroner` |
| `djugular.cache.CloudflareKv(.{ account_id, namespace_id, api_token })` | Cloudflare Workers KV REST API (`api_token` is a `djugular.env.Secret`). Workers KV has no bulk delete, so `Cache.clear()` fails with `djugular.Error.Broken`; invalidate by tag or `key_prefix` instead | `Cache` only | `http.Client`, `Clock`, `Coroner` |
| `djugular.cache.Disabled` | No-op layer (`get` misses, `set` does nothing), and the default for a `main` that needs `Cache` without providing one | `Cache` only | none |

Network and database backends support `fail_open: true` (the default on `fetch`), reporting backend outages through `Coroner` and falling back to recomputing instead of returning a 500. Each outage is a `warning` from source `cache` (`djugular.cache.Outage`, grouped by backend and operation), with the key but never the value. `Host` provides `Coroner` (`djugular.PrintCoroner`); in a test without `Host`, provide `djugular.PrintCoroner`.

## Observability in `vitals`

`djugular.cache.WatchCache` records every cache operation (`get` hit or miss, `set`, `delete`, `invalidate_tag`, `page`) into the request's `djugular.Telemetry`. When [vitals](vitals.md) is active (`Monitor`, or `Profiler` in a test), they show up in `Profile.cache_ops` alongside SQL queries and templates. Each request gets its own telemetry, so `WatchCache` goes inside the function with `@derive(djugular.Serve)`, as in [Set it up](#set-it-up). In a test, provide it beside `djugular.vitals.Profiler`.
