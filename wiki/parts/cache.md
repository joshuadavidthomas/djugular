# Caching

Vendor-neutral caching with compile-time checked keys, generation-safe tag invalidation, in-process singleflight stampede protection, separate atomic counters, template fragment caching, hardened HTTP response caching, and `vitals` observability. Adopted after Josh flagged `djugular.cache.Redis` as vendor lock-in and ran [a blind 2x2 A/B test](../sources/2026-12-27-josh-cache.md) comparing string-key-first against typed `@derive(djugular.cache.Key)`-first ([raw results](../raw/2026-12-27-cache-ab-results.md)).

## Design choices

- **Typed `@derive(djugular.cache.Key)` primary API, string helpers underneath.** Declaring `template`, `ttl`, `version`, and `tags` on a struct validates every `{field}` placeholder at compile time and keeps TTLs, versions, and invalidation tags in one place (`fetch`, `get_key`, `put`, `evict`, `invalidate_tags`). String helpers (`get`, `set`, `delete`, `get_many`, `set_many`, `get_or_set`, and tagged variants) stay available for one-offs.
- **Separate atomic `Counters` service.** `djugular.cache.Cache` (defaulting to `Disabled` on `djugular.Host` and `djugular.Web`) covers portable key-value reads, writes, tags, and singleflight. Atomic `add` (set-if-absent) and `incr` live on `djugular.cache.Counters` with no default. `Memory`, `Database`, `RespStore`, and `Memcached` provide both `Cache` and `Counters`; eventually-consistent `CloudflareKv` and no-op `Disabled` provide only `Cache`, so atomic locks and counters fail at compile time on unsupported backends.
- **Vendor-neutral backend layers:**
  - `Memory` — in-process LRU bounded by both `max_entries` (default `10_000`) and `max_bytes` (default 64 MB), with a dedicated non-evicting tag table.
  - `Database` — SQL-backed `CacheEntry` and `CacheTag` models with a `bloodline` migration, `djugular.cache.app()`, and `prune_expired()`.
  - `RespStore` and `RespStore.Secret` — pure-Blood RESP2/3 over TCP/TLS accepting `valkey://`, `valkeys://`, `redis://`, and `rediss://` (Valkey, Redis, Dragonfly, KeyDB, Garnet).
  - `Memcached` — pure-Blood ASCII protocol over TCP with SHA-256 key hashing to eliminate whitespace/control-character injection and respect the 250-byte key limit.
  - `CloudflareKv` — Workers KV REST API via `http.Client` and `djugular.Secret` bearer token (`Cache` only).
  - `Disabled` — zero-cost no-op default.
- **Generation-safe tags + singleflight + corrupt-JSON recovery.** Tag generations are read *before* running the loader and folded into the effective wire key and singleflight key so concurrent invalidations never get overwritten by stale refills, and non-zero nonce initialization prevents tag resurrection after eviction or restart. Corrupt/stale JSON after schema changes is treated as a cache miss and recomputed cleanly.
- **Template `{% cache %}` and HTTP `page()` safety.** `templatelet` parses `{% cache name, ttl [, vary...] [, tags=[...]] %} ... {% endcache %}`, wires through `ProjectTemplates`, and refuses `csrf_input`/`csrf_token` inside cached blocks. `djugular.cache.page()` automatically bypasses non-`GET`/`HEAD` requests, `Authorization` headers, `sessionid`/`session` cookies, `Set-Cookie` responses, non-200 statuses, and CSRF-tainted requests; never lets `HEAD` overwrite a cached `GET` body; and answers matching `If-None-Match` with `304 Not Modified` (empty body + preserved `ETag`).

## In the framework today

Built in `src/djugular/cache/` (`types.blood`, `derive.blood`, `ops.blood`, `memory.blood`, `database.blood`, `network.blood`, `cache_tests.blood`), `src/templatelet/` (`{% cache %}` + CSRF refusal), `src/djugular/response.blood` (`ProjectTemplates`), `src/djugular/project.blood` (`Host` / `Web`), and `src/djugular/vitals/` (`ObserveCache` + `Profile.cache_ops`). Documented in [docs/cache.md](../../docs/cache.md), [docs/project.md](../../docs/project.md), [docs/testing.md](../../docs/testing.md), and [docs/templatelet.md](../../docs/templatelet.md). The `djugular.cache` stub has been removed.

## Open

- **Connection pooling for `RespStore` and `Memcached`:** today each RESP or Memcached operation opens a fresh TCP/TLS connection with `timeout_ms`; adding a bounded idle connection pool (and optional Sentinel/Cluster routing for `RespStore`) for high-throughput workloads.
