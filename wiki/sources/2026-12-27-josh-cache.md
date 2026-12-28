# Josh on caching

From Josh's feedback and decisions on 2026-12-27 to avoid vendor lock-in in the cache backend names, run a [blind 2x2 A/B test](../raw/2026-12-27-cache-ab-results.md), and build the synthesized design.

## What Josh decided

- Replace `djugular.cache.Redis` with a vendor-neutral RESP2/3 layer name so Valkey, Redis, Dragonfly, KeyDB, and Garnet are first-class peers, and also support Memcached and Cloudflare KV alongside Memory, Database, and Disabled.
- Choose **`djugular.cache.RespStore`** as the RESP2/3 layer name (accepting `valkey://`, `valkeys://`, `redis://`, and `rediss://`, plus `RespStore.Secret` for `djugular.Secret` URLs).
- Adopt the blind 2x2 A/B winner: Proposal B (typed `@derive(djugular.cache.Key)` primary API + string helpers below), separate atomic `djugular.cache.Counters` service, all six backends, generation-safe tag invalidation, in-process singleflight, `{% cache %}` with `tags=[...]` and CSRF refusal, hardened `djugular.cache.page()`, and `djugular.vitals` cache profiling.

## Pages updated

- [Caching](../parts/cache.md)
- [Parts](README.md)
- [Packages](../packages.md)
- [Roadmap](../roadmap.md)
- [Open questions](../open-questions.md)
