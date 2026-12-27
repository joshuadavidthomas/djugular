# APIs

Format-agnostic HTTP APIs, streaming (SSE and NDJSON), WebSockets, OpenAPI 3.1, Scalar docs, and generated Blood and TypeScript clients. The docs are [APIs](../../docs/api.md).

Pass 1 is built in [src/intake/](../../src/intake/) and [src/djugular/api/](../../src/djugular/api/). Pass 2 streaming and WebSocket stubs stay in [src/stubs/djugular/djugular.blood](../../src/stubs/djugular/djugular.blood).

## In the framework today

- **Format-agnostic schemas (`src/intake/wire.blood`, `schema.blood`, `schema_derive.blood`):** `@derive(intake.Schema)` generates single-pass multi-error decoding and encoding over a format-agnostic `intake.Wire` IR (JSON, MessagePack, CBOR, NDJSON, and query-string coercion), `impl std.Json for {T}` so `http.Api` and `Service.Client` work without double-deriving, and a transitive `SchemaSpec` IR. Supports `rename`, `rename_all` (`.Camel`/`.Snake`/`.Kebab`), `tag` (internally and externally tagged enums), `forbid_unknown` (true by default), `ts_type: .String` (round-tripping stringified 64-bit ints on both encode and decode), `kind` (`.Email`/`.Url`/`.Slug`/`.Uuid`), `pattern`, `min_length`/`max_length`/`min`/`max`, and opt-in `@intake.Schema(check: true)` with `impl intake.Check`. Refuses `hemorm.ForeignKey`/`ManyToMany` fields so models aren't derived directly.
- **`derive_views` schema registry & codecs (`src/djugular/views.blood`, `src/djugular/api/codecs.blood`):** `derive_views` swaps `body_json`, `query_struct`, and `url_query_struct` onto `djugular.api.decode_body`, `decode_query`, and `write_query` (so `@http.query_struct` works with `@derive(intake.Schema)` alone, without `http.Query`), and emits `impl djugular.SchemaTable for {T}.Routes` to collect compile-time `SchemaSpec`s across arbitrarily nested mounts onto `djugular.Urls`. Output `Accept` negotiation (`JSON` / `MessagePack` / `CBOR` with RFC 9110 `q`-weights, `Vary: Accept`, `406`) runs in `djugular.complete`, keeping view `needs` untouched.
- **RFC 9457 Problem Details, tokens, pagination, CORS & rate limiting (`src/djugular/api/`):** `djugular.Error.Unauthorized` (401 + `WWW-Authenticate: Bearer`) and `djugular.Error.Validation` (422 with `errors: [{ field, code, message }]`), `djugular.api.check`, `ApiToken` model + migration + `morgue` admin (`create_token`, `revoke_token`, `djugular.auth.user()` Bearer lookup, CSRF skip on Bearer), `Page<T>` / `CursorPage<T>` (`paginate`, `cursor_paginate`), `djugular.Cors` (backed by Blood's `http.cors_preflight` / `http.apply_cors`), `djugular.RateLimit` layer, and per-action `djugular.api.rate_limit`.
- **OpenAPI 3.1, Scalar & TypeScript (`src/djugular/api/openapi.blood`, `typescript.blood`):** `djugular.api.app()` serves `/openapi.json` (3.1.0 with expanded query-struct params, `components.schemas`, multi-format media types, and `ProblemDetails`) and `/docs/` (Scalar UI in debug); `blood run -- typescript [path]` writes interfaces, discriminated unions, `ApiError`, and a typed `createApiClient`.

Not built yet (Pass 2): `http.SseHub` `Topic<T>` SSE, NDJSON `StreamWriter<T>`, and `@derive(djugular.Socket)` WebSockets.

## Direction

Josh asked to look past JSON-only REST and consider `msgspec`, `django-bolt`, and `django-ninja` ([source](../sources/2026-12-27-josh-apis.md)):

- **Format-agnostic:** one schema derive (`@derive(intake.Schema)`) drives JSON, MessagePack, CBOR, NDJSON, query structs, OpenAPI 3.1, and TypeScript types.
- **Full scope:** REST content negotiation, Bearer + Session auth, cursor/offset pagination, CORS, rate limiting, SSE/NDJSON streaming, WebSockets, OpenAPI 3.1 + Scalar UI, and `blood run -- typescript`.
- **Agent-first ergonomics:** validated by a blind 2x2 A/B test (GPT 6.3 Astra and Claude Opus 5.6 on two competing specs) plus a Blood 0.0.21 feasibility review ([raw results](../raw/2026-12-27-api-ab-results.md)).

## What the blind A/B test and Blood review settled

Proposal A ("Unified & Explicit") outscored Proposal B ("Declarative & Battery-Baked") on both models (Opus: 6.0 vs 5.0; Astra: 7.5 vs 7.0), while the feasibility review caught hard Blood 0.0.21 walls in both ([results](../raw/2026-12-27-api-ab-results.md)):

- **One schema derive in `intake`:** `@derive(intake.Schema)` replaces pairing `std.Json` + `intake.Data` by emitting `impl std.Json for {T}` alongside `impl intake.Schema for {T}`. `derive_views` also swaps `http.internal.query_struct` and `url_query_struct` onto `djugular.api.decode_query` and `write_query`, so query structs only need `@derive(intake.Schema)` as well. It adopts `msgspec`-style wire controls (`rename`, `rename_all`, `tag`, `forbid_unknown: true` by default on inputs) and refuses derivation on a `hemorm.Model`.
- **Two-tier validation:** pure cross-field invariants live on the type via opt-in `@intake.Schema(check: true)` + `impl intake.Check` (`fn check(value: Self, mut errors: intake.Errors)`, mirroring `hemorm`'s `hooks: true`, since Blood has no trait specialization) and run in the same pass as field checks. Database-aware checks run in views via `@inline djugular.api.check(|mut errors| { ... })?` (keeping `intake` free of any dependency on `djugular`). Both forms and schemas share `intake.Errors` (`errors.add(field, message)` and `errors.add_code(field, code, message)`).
- **Manual model mapping:** `@intake.project(Model)` is impossible in Blood (`std.meta.Schema` only reaches types referenced by the target struct, and attributes cannot hold types) and breaks on relations or computed fields. Handwritten `fn shown(row: Incident) -> IncidentOut` compiles cleanly, never leaks new columns, and composes directly with `cursor_paginate(..., { i => shown(i) })`.
- **Explicit filtering and sorting:** `@http.query_struct(q)` validates query parameters; views apply typed `hemorm` filters (`if q.min_screams is .Some(n)`) and whitelisted `match q.sort` with a unique tie-breaker (no closure vectors, which Blood forbids, and no stringly-typed column filters).
- **Keep `@derive(djugular.Views)` for request/response:** preserves delegation to `http.derive_api(s)` (routing, `Url`, `Client`, `http.Call.Loopback`). `derive_views` swaps `body_json` -> `intake.Schema` decode and emits a compile-time `{T}.schemas()` registry onto `djugular.Urls`, solving Blood's lack of runtime reflection for OpenAPI 3.1 and TypeScript generation.
- **RFC 9457 Problem Details superset:** `{ type, title, status, detail, errors?: [{ field, code, message }] }` satisfies RFC 9457 while giving agents compact, machine-readable error `code`s and dotted field paths.
- **CORS and rate limiting as `Website` layers:** placing `djugular.RateLimit` and `djugular.Cors` in `main` after `visitors.Server` lets `OPTIONS` preflights bypass `djugular.intercept`'s 405 check and ensures `429` responses carry CORS headers. Bearer requests bypass CSRF in `csrf.blood`.
- **Streaming and WebSockets stay off the 8-worker pool:** Blood closures cannot be stored or returned (ruling out closure-based `EventStream`), and holding worker slots in [server.blood](../../src/djugular/server.blood) would let 8 open tabs stall the site. Instead, wire Blood's built-in `http.SseHub` (typed pub/sub `Topic<T>`, `Last-Event-ID`, keepalives) and `http.PipeLane` (finite `StreamWriter<T>` for NDJSON + a separate `@derive(djugular.Socket)` lifecycle service `on_connect`/`on_message`/`on_close` with typed `Conn<ServerMsg>`, pre-upgrade auth + `Origin` checks, and DB calls offloaded to workers).

## Two-pass build plan

1. **Pass 1 (Request/Response, Codecs, OpenAPI & TypeScript):** `intake.Schema` (JSON, MessagePack, CBOR, NDJSON codecs, single-pass multi-error validation, `SchemaGraph` IR), `derive_views` schema registry + `Content-Type`/`Accept` negotiation, RFC 9457 errors, Bearer tokens + CSRF exemption, cursor & offset pagination, `djugular.Cors` + `djugular.RateLimit`, `/openapi.json` (3.1) + `/docs/` (Scalar), and `blood run -- typescript`.
2. **Pass 2 (Streaming & WebSockets):** upgrade [server.blood](../../src/djugular/server.blood) to route streaming/socket paths around `AllOfThem` and wire `http.SseHub` (`Topic<T>` SSE with `Last-Event-ID` & keepalives) and `http.PipeLane` (NDJSON `StreamWriter<T>` and `@derive(djugular.Socket)` WebSockets), plus SSE/WS codegen in `blood run -- typescript`.

## Open

- **Pre-decode route auth attributes:** all four blind A/B runs flagged that imperative `login_required()` runs after body decoding (leaking schema via 422 before 401) and leaves forgotten auth silent. Check whether `derive_views` can strip `@djugular.api.auth` / `@djugular.api.public` before calling `http.derive_api(s)`, or whether mount-level auth in `Urls` / `visitors` is the right boundary.
- **`i64` in generated TypeScript:** currently `number` by default with opt-in `@intake.Schema(ts_type: .String)` for values above `2^53 - 1`. Confirm whether that stays the default or if `i64` should emit `string` / `bigint` everywhere.
