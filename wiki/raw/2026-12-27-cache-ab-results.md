# Blind 2x2 A/B evaluation: djugular.cache

Conducted on 2026-12-27 after Josh flagged `djugular.cache.Redis` as locking into a single vendor name (noting Valkey, Memcached, and Cloudflare KV).

## Setup

Four isolated agents (no access to `docs/cache.md` or `wiki/`) were asked to build caching for `camp` (an incident card cache, an incident list cache with tag invalidation, a daily sighting counter, a `{% cache %}` fragment, a cached public stats page, and multi-backend wiring for Memory, Database, RESP, Memcached, and Cloudflare KV) against one of two proposals, then critique security, ergonomics, and Blood fit.

- **Proposal A:** String-key-first (`get`/`set`/`get_or_set` with string keys) + protocol-named backend layers (`Memory`, `Database`, `Resp`, `Memcached`, `CloudflareKv`, `Disabled`).
- **Proposal B:** Typed `@derive(djugular.cache.Key)`-first (`fetch`/`get_key`/`put`/`evict`/`invalidate_tags`) + string helpers below + protocol-named backend layers.

## Scoreboard

| Model | Proposal A (String-Key-First) | Proposal B (Typed Key-First) |
|---|---:|---:|
| Opus (`claude-opus-5-6`) | 24 / 40 | **25 / 40** |
| Astra (`gpt-6.3-astra`) | 28 / 40 | **29 / 40** |
| **Average** | 26.0 / 40 | **27.0 / 40** |

Proposal B won on both models (higher safety and Blood fit, with string helpers preserved for one-offs).

## Unanimous findings (4/4)

1. **Typed `@derive(djugular.cache.Key)` as primary API, string helpers underneath.** Declaring key template, TTL, version, and tags on one struct eliminates typo/drift bugs and lets the compiler verify every `{field}` placeholder at compile time.
2. **Explicit capability-minimal layers over a single `Open(url)` factory.** Each backend declares only the capabilities it actually needs (`Memory` needs `Clock`, `Database` needs `hemorm.Db`, `CloudflareKv` needs `http.Client`), keeping tests and services clean.
3. **Split atomic `Counters` (`add`, `incr`) into a separate Blood service.** `Memory`, `Database`, `RespStore`, and `Memcached` provide both `Cache` and `Counters`; eventually-consistent `CloudflareKv` and no-op `Disabled` provide only `Cache`, so atomic locks/counters fail at compile time on unsupported backends.
4. **Generation-safe tag invalidation + singleflight stampede coalescing.** Read tag generations *before* running the loader, initialize tag counters from a non-zero nonce (never reset to 0 after eviction/restart), include tag generations in the singleflight key, and never scan with `KEYS *`.
5. **Corrupt/stale JSON decode → cache miss.** Schema changes across deploys should recompute instead of throwing 500s, with `fail_open: true` option when the cache backend is unreachable.
6. **Safe wire keys.** Reject/hash keys containing control characters or whitespace (preventing Memcached command injection) and bound key length cleanly.
7. **Memory bounded by both `max_entries` AND `max_bytes`,** with a dedicated non-evicting tag generation table so LRU eviction never resets tag counters.
8. **Hardened HTTP `page()` caching.** Bypass non-GET/HEAD, `Authorization` headers, session cookies, `Set-Cookie` responses, non-200 responses, and CSRF-tainted requests; never let `HEAD` overwrite a cached `GET` body; return `304 Not Modified` with empty body and preserved `ETag`.
9. **Template `{% cache %}` safety.** Support `tags=[...]` alongside vary expressions and refuse `csrf_input` / `csrf_token` inside cached blocks so per-visitor tokens are never shared.
