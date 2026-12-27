# Blind 2x2 API Ergonomics A/B Test and Blood 0.0.21 Feasibility Review (2026-12-27)

Conducted to evaluate agent-first API ergonomics before updating `docs/api.md`. Four blind coding agents (GPT 6.3 Astra and Claude Opus 5.6, each running once on Proposal A and once on Proposal B, blind to the other proposal and to `docs/api.md` / `wiki/`) implemented a four-endpoint Camp Redwater API (`GET /incidents/` filtered + cursor-paginated + JSON/MsgPack, `POST /incidents/` authenticated + nested validation + cross-field rule, `GET /incidents/stream/` SSE, `GET /incidents/live/` WebSocket, plus wiring). A fifth agent (Gemini 4 Neon) reviewed both proposals against `wiki/blood.md` and the live derivers in `src/`.

## Proposals Tested

- **Proposal A ("Unified & Explicit"):** Single format-agnostic `@derive(intake.Schema)` (JSON, MsgPack, CBOR, NDJSON, query/form), `@intake.project(Model)` safe field projection, `data.check_with(|mut errors| ...)?` in views, unified `@derive(djugular.Views)` for REST + `@http.sse`/`@http.ndjson`/`@http.ws`, explicit view auth + CORS/RateLimit layers, RFC 9457 Problem Details, OpenAPI 3.1 + Scalar + TS client.
- **Proposal B ("Declarative & Battery-Baked"):** Separate `msgspec`-inspired `@derive(djugular.codec.Struct)` with `impl Validate` pure hook, manual `to_out(row)` mapping, dedicated `@derive(djugular.Api)` with `@api.formats`/`@api.auth`/`@api.perm`/`@api.rate_limit`/`@api.cors`/`@api.paginate`/`@api.filter`, closure-based `EventStream<T>` + `@derive(djugular.ApiSocket)` lifecycle service, compact Ninja/Bolt error format, OpenAPI 3.1 + Scalar + TS client.

## Scores

| Agent | Proposal | Guessability | Safety | Expressiveness | Blood Fit | Avg |
|---|---|---:|---:|---:|---:|---:|
| Claude Opus 5.6 | A | 7 | 5 | 6 | 6 | 6.0 |
| Claude Opus 5.6 | B | 5 | 4 | 7 | 4 | 5.0 |
| GPT 6.3 Astra | A | 7 | 8 | 9 | 6 | 7.5 |
| GPT 6.3 Astra | B | 6 | 7 | 9 | 6 | 7.0 |

## Key Findings from Blind Runs

### Opus 5.6 on Proposal A

- Auth runs after body parsing (anonymous callers get 422 describing schema before 401) and forgotten auth is invisible.
- WebSocket auth is unsafe if 101 runs before auth, browsers can't send `Authorization` on `EventSource`/`WebSocket`, and session sockets need `Origin` checks.
- `@intake.project` breaks as soon as an output struct needs relations or computed fields; `@derive(intake.Schema)` should be refused on `hemorm.Model`.
- `strict` / `forbid_unknown` should be on by default on inputs so misspelled keys (`scream: 9`) don't silently use defaults.
- Pure cross-field rules should attach to the schema type so they run in the same single pass as field checks; `check_with` should stay for DB checks.
- SSE and WebSockets need a typed pub/sub (`Topic<T>`), `Last-Event-ID`, keepalives, and a guarantee that idle streams hold no worker or DB reader.

### Opus 5.6 on Proposal B

- The `djugular.codec` section (wire options, `forbid_unknown`, `tag`, pure `Validate`) was the strongest part.
- `event_stream(|mut emit| ...)` conflicts with Blood's rule against storing closures in structs and outlives the handler's `provide` scope.
- Forgetting `@api.auth` makes an endpoint public; `djugular.api.user()` isn't enforced at compile time; session auth needs CSRF/Origin rules.
- String field names in `@api.filter(field: "title")` bypass `hemorm`'s typed fields; returning a `QuerySet` directly from `@api.paginate` risks leaking models.
- `omit_defaults` on output drops real values like `screams: 0`; `i64` loses precision above `2^53` in TypeScript.
- Needs typed connections (`Conn<ServerMsg>`) and pub/sub broadcast for SSE and WebSockets.

### Astra 6.3 on Proposal A

- Strong application-facing vocabulary: unified schema derive, explicit view services, and typed channels scored high (7.5/10).
- Recommended composing pagination explicitly with output mapping (`page.map(to_out)` or `cursor_paginate(..., to_out)`), typed error accumulators, and route-level authentication before decode or WebSocket upgrade.

### Astra 6.3 on Proposal B

- Liked the dedicated codec package, explicit `to_out(row)` mapping, and compact error format with machine-readable `code` strings (7.0/10).
- Flagged ambient authentication (`user()`), implicit pagination state, and deferred stream closures obscuring Blood effects and lifetimes.
- Recommended explicit `page.fetch(qs, to_out)` composition and typed outbound socket connections (`Conn<ServerMsg>`).

## Blood 0.0.21 Feasibility Review (Gemini 4 Neon)

Reviewed against `wiki/blood.md`, `src/djugular/views.blood`, `src/djugular/server.blood`, `src/djugular/middleware.blood`, `src/intake/derive.blood`, and `src/hemorm/derive.blood`:

- **Proposal B showstoppers:**
  1. `event_stream(|mut emit| ...)` is impossible: Blood closures are second-class (cannot be stored/returned), function pointers cannot use `needs { hemorm.Db }`, and traits are strictly pure.
  2. Implicit `impl Validate` is impossible without opt-in: Blood has no trait specialization and `std.meta` cannot detect trait impls (same reason `hemorm` requires `@hemorm.Model(hooks: true)`).
  3. `@derive(djugular.Api)` with `@api.*` attrs breaks delegation to `http.derive_api(s)`: `@api.cors` misses `OPTIONS` preflight (blocked earlier in `djugular.intercept`), `@api.auth` collides with `intercept`'s CSRF gate unless Bearer bypasses CSRF in `csrf.blood`, `@api.paginate` cannot rewrite service return types, and `@api.filter` cannot inspect a `Model` that the filter struct doesn't reference.
- **Proposal A showstoppers:**
  1. `@intake.project(Model)` is impossible as written: derives only see their own attributes, attribute fields cannot hold types, and `std.meta.Schema` only reaches types referenced by the target struct.
  2. Putting `@http.sse`/`@http.ndjson`/`@http.ws` inside `@derive(djugular.Views)` breaks `http.derive_api(s)` and would hold workers in `server.blood`'s 8-worker pool (`AllOfThem`), letting 8 open tabs stall the site.
  3. `http.internal.response_json(val)` does not receive `req: http.Request`, so negotiating `Accept` on output inside `derive_views` requires passing `req` via AST rewrite or reading `djugular.Request`.
- **Shared OpenAPI/TS wall:** `http.ApiContract` only stores type names as strings (no runtime reflection). `derive_views` must emit a compile-time `{T}.schemas()` registry calling `intake.schema_of<T>()` for every structured body/query/response type and attach it to `djugular.Urls`.
- **Server streaming path:** `src/djugular/server.blood` currently passes `http.SseHub.None` and `http.PipeLane.None`. Wiring Blood's real `http.SseHub` (pub/sub SSE, zero held workers, zero closures) and `http.PipeLane` (finite NDJSON streams + separate `@derive(djugular.Socket)` lifecycle service offloading DB work to workers) compiles cleanly under Blood 0.0.21.
