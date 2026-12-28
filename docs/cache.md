# Caching

> [!NOTE]
> Everything on this page is built: `@derive(djugular.cache.Key)`, typed `fetch` / `get_key` / `put` / `evict`, string-key `get` / `set` / `delete` / `get_or_set` / `get_many` / `set_many`, generation-safe tag invalidation (`invalidate_tag`, `invalidate_tags`), in-process singleflight stampede protection, separate atomic `Counters` (`add`, `incr`), six vendor-neutral backends (`Memory`, `Database`, `RespStore`, `Memcached`, `CloudflareKv`, `Disabled`), `{% cache %}` template fragment caching, HTTP `page()` caching, and `djugular.vitals` cache profiling.

Keep the answer to something slow — with compile-time checked keys, stampede protection, generation-safe tag invalidation, and vendor-neutral backends.

## Typed cache keys

Declare each cache entry as a struct with `@derive(djugular.cache.Key)`. Key format, TTL, version, and invalidation tags live in one place, and every `{field}` placeholder is verified against the struct's fields at compile time:

```blood
@derive(std.Json, templatelet.Context)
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

fn load_incident_card(id: i64) -> IncidentCard needs { hemorm.Db } fails { hemorm.Error } {
    let row = Incident.objects().filter { i => i.id.eq(id) }.get()?
    IncidentCard { id: row.id, title: row.title.clone() }
}

fn cached_card(id: i64) -> IncidentCard needs { hemorm.Db, djugular.cache.Cache } fails { djugular.Error, hemorm.Error } {
    djugular.cache.fetch(IncidentCardKey { id }, || { load_incident_card(id)? })?
}
```

- **Singleflight stampede protection:** concurrent in-process misses for the same key + tag generation coalesce so the loader runs once and every waiting request shares the result.
- **Generation-safe tags:** tag generations are read *before* the loader runs, included in the singleflight key, and initialized from a non-zero nonce so an eviction or restart can never resurrect stale entries.
- **Schema-change safe:** if cached JSON fails to decode after a deploy, `fetch` treats it as a cache miss and recomputes cleanly instead of returning a 500.
- **Invalidate by tag or key:** call `djugular.cache.invalidate_tags(IncidentCardKey { id })?` or `djugular.cache.invalidate_tag("incidents")?` after a write commits (O(1) generation bump — never `KEYS *`).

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
fn count_inactive_users() -> u64 needs { hemorm.Db } fails { hemorm.Error } {
    User.objects().filter { u => u.is_active.eq(false) }.count()?
}

fn body_count() -> u64 needs { hemorm.Db, djugular.cache.Cache } fails { djugular.Error, hemorm.Error } {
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

Atomic `add` (set-if-absent) and `incr` live on a separate service, `djugular.cache.Counters`. Backends that guarantee atomicity (`Memory`, `Database`, `RespStore`, `Memcached`) provide **both** `Cache` and `Counters`. Eventually-consistent or no-op backends (`CloudflareKv`, `Disabled`) provide only `Cache`, so trying to use an atomic lock or counter on them fails to compile:

```blood
@derive(djugular.cache.Key)
@djugular.cache.Key(template: "camp:sightings:{day}", ttl: 86400, version: 1)
pub struct SightingsKey { pub day: str }

fn record_sighting(day: str) -> i64 needs { djugular.cache.Counters } fails { djugular.Error } {
    djugular.cache.incr_key(SightingsKey { day: day.clone() }, 1)?
}
```

String helpers `djugular.cache.add(key, value, ttl_secs)` and `djugular.cache.incr(key, delta, ttl_secs)` are also available when `Counters` is provided.

## Cache parts of a template

In a template, keep an expensive HTML fragment with `{% cache %}`. Give it a name, how many seconds to keep it, optional vary-on expressions, and optional `tags=[...]`:

```html
{% cache "noticeboard", 300, user.id, tags=["incidents"] %} ... {% endcache %}
```

- Automatically uses your active `djugular.cache.Cache` (and renders uncached when `Disabled`).
- **CSRF protection:** referencing `{{ csrf_input }}` or `{{ csrf_token }}` inside `{% cache %}` fails loudly with a template error so per-visitor tokens are never cached and shared across visitors.

## Cache whole HTTP responses

Wrap a public read-only view with `djugular.cache.page`:

```blood
fn stats_page() -> http.Response needs { djugular.Web, djugular.cache.Cache } fails { djugular.Error } {
    djugular.cache.page(60, .{ tags: ["stats"], vary: ["Accept-Language"], etag: true }, || {
        http.Response.text(200, "All quiet at Camp Redwater.")
    })?
}
```

`page` automatically bypasses the cache for:

- non-`GET`/`HEAD` requests
- requests carrying an `Authorization` header or a `sessionid`/`session` cookie (logged-in visitors)
- responses that set a `Set-Cookie` header, return a status other than `200`, or generated a CSRF token (`Request.csrf`)
- `HEAD` requests never overwrite a cached `GET` body

When `etag: true` (the default), matching `If-None-Match` requests answer `304 Not Modified` with the preserved `ETag` header.

## Backends

Every backend is a Blood layer, named by protocol/storage rather than locked to a single vendor:

| Provide | Backed by | Provides | `needs` |
|---|---|---|---|
| `djugular.cache.Memory(.{})` | Bounded in-process LRU (`max_entries: 10_000`, `max_bytes: 64 MB`) + TTL + non-evicting tag table | `Cache`, `Counters` | `Clock` |
| `djugular.cache.Database(.{})` | Your `hemorm.Db` (add `djugular.cache.app()` to `Settings.apps` for migrations & `morgue` admin) | `Cache`, `Counters` | `hemorm.Db`, `Clock` |
| `djugular.cache.RespStore("valkey://localhost:6379", .{})` | RESP2/3 over TCP/TLS (`valkey://`, `valkeys://`, `redis://`, `rediss://` — works with Valkey, Redis, Dragonfly, KeyDB, Garnet). Also `RespStore.Secret(env.cache_url, .{})` | `Cache`, `Counters` | `Net`, `Dns`, `Poll`, `Clock`, `Random`, `TlsRoots` |
| `djugular.cache.Memcached("memcached://localhost:11211", .{})` | Memcached ASCII protocol over TCP with safe key sanitization | `Cache`, `Counters` | `Net`, `Dns`, `Poll`, `Clock` |
| `djugular.cache.CloudflareKv(.{ account_id, namespace_id, api_token })` | Cloudflare Workers KV REST API (`api_token` is a `djugular.Secret`) | `Cache` only | `http.Client`, `Clock` |
| `djugular.cache.Disabled` | Default no-op layer (`get` misses, `set` is a no-op) | `Cache` only | none |

All network and database backends also support `fail_open: true` (default `true` on `fetch`), logging backend outages via `Reports` and falling back to recomputing cleanly rather than returning a 500.

## Observability in `vitals`

When [vitals](vitals.md) is active (`Monitor` or `Profiler`), every cache operation (`get` hit/miss, `set`, `delete`, `invalidate_tag`, `page`) is recorded in `Profile.cache_ops` alongside SQL queries and templates.
