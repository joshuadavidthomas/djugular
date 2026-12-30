# Roadmap

What to build next. Update it in the same commit as the code.

## Now: the review's seven steps

[Three models reviewed djugular](sources/2026-12-23-outside-review.md), and Josh [agreed to this order](sources/2026-12-23-josh-review-and-plan.md#what-josh-decided). For steps 3 to 6, Josh sees the docs before the code.

- [x] 1. Move to Blood 0.0.21.
- [x] 2. Fix the bugs they found, each with a test.
- [x] 3. Move [both databases to Blood's `sql`](parts/hemorm.md#moving-to-bloods-sql), still answering one request at a time. It fixed the PostgreSQL bug that lost data.
- [x] 4. Handle each request [in one place](parts/views.md#around-the-views), with a function, `visitors`, in place of a list of middleware. It fixed a 404 in JSON that became HTML, and a form's body that was read twice.
- [x] 5. Answer [several requests at once](parts/views.md#several-requests-at-once), 8 unless you say. Template filters became layers for it.
- [x] Then [bloodbank](parts/bloodbank.md), backups, which Josh [added](sources/2026-12-23-josh-backups.md): what Litestream does, in Blood.
- [x] 6. Make [fields keep their types](parts/hemorm.md#in-the-framework-today), and put `create` [on the model](parts/hemorm.md#what-goes-where). A required field can't be emptied, and a query can't create a row and ignore its filter.
- [x] 7. [Mail](parts/mail.md) and [the admin](parts/morgue.md).

## Next: APIs

Josh picked format-agnostic APIs, streaming, WebSockets, and TypeScript client generation next, after [a blind A/B test](sources/2026-12-27-josh-apis.md). Design in [APIs](parts/api.md) and [docs/api.md](../docs/api.md).

- [x] Design and document format-agnostic `intake.Schema`, REST content negotiation, RFC 9457 errors, CORS/rate limiting, SSE/NDJSON/WebSockets, OpenAPI 3.1 + Scalar, and `blood run -- typescript`.
- [x] **Pass 1:** `intake.Schema` (JSON, MessagePack, CBOR, NDJSON codecs, single-pass multi-error validation, `impl intake.Check`, `SchemaGraph` IR).
- [x] **Pass 1:** `derive_views` schema registry + `Content-Type`/`Accept` negotiation, RFC 9457 Problem Details, Bearer tokens + CSRF exemption, cursor & offset pagination, `djugular.Cors`, and `djugular.RateLimit`.
- [x] **Pass 1:** `/openapi.json` (OpenAPI 3.1), `/docs/` (Scalar UI in debug), and `blood run -- typescript` (types + typed fetch client).
- [x] **Pass 2:** Upgrade `server.blood` to wire Blood's `http.SseHub` / `Outcome.Sse` (`Topic<T>` SSE with `Last-Event-ID` & keepalives), `Outcome.Pull` (chunked NDJSON `StreamWriter<T>`), and `Outcome.Upgrade` / `http.Duplex` (`@derive(djugular.pulse.Socket)` WebSockets with pre-upgrade auth/`Origin` checks) under `djugular.pulse` ([docs/pulse.md](../docs/pulse.md)), plus SSE/WS codegen in `blood run -- typescript`.

## Next: Inertia and Vite

Josh picked Inertia + hybrid managed Vite next, after [a blind A/B test](sources/2026-12-27-josh-inertia-vite.md). Design in [Inertia](parts/inertia.md), [docs/inertia.md](../docs/inertia.md), and [docs/project.md](../docs/project.md#build-scripts-and-styles-with-vite).

- [x] Design and document schema-unified Inertia + hybrid managed Vite (`djugular.vite.Assets`, single `/__vite/` dev proxy, `vite_head`, `validate<T>()`, `blood run -- build`, unified `frontend/djugular.ts` with typed `routes.*`).
- [x] **Pass 1:** `djugular.vite.Assets` (`manifest.json`, `Fake`, `vite_head`/`vite_asset`/`vite_asset_url`/`vite_react_refresh`, no double-hashing in `static.blood`), `@derive(djugular.inertia.Page)`, full Inertia protocol (`Prop`, `Scroll`, `Shared`, `validate`/`check`/`set_errors`, `Request.inertia()`, `error_component`, `encrypt_history` + logout clear, `djugular.testing.inertia`), and unified `frontend/djugular.ts` (`export type` page props, `SharedProps`, Wayfinder `routes.*`, `--check`).
- [x] **Pass 2:** Managed Vite process supervision (`std.sys.spawn_io`), `.djugular/vite.json` + scaffolded `djugular()` plugin, `/__vite/*` HTTP (`http.PipeLane.Live`) & HMR WebSocket (`http.Outcome.Upgrade` / `http.Duplex`) proxy in `server.blood`, dev/prod SSR with CSR fallback, and `blood run -- build`.

## Next: drip

Josh picked `drip` (background tasks and cron scheduling) next, and asked for [a blind 2x2 A/B test](sources/2026-12-27-josh-drip.md) to redesign the API before finalizing it. Design and notes in [drip](parts/drip.md) and [docs/drip.md](../docs/drip.md).

- [x] Blind 2x2 A/B test comparing Service-First (`@derive(djugular.drip.Tasks)`) vs Job-Struct-First (`@derive(djugular.drip.Job)` + `@derive(djugular.drip.Jobs)`), synthesizing Proposal B + all 7 unanimous fixes into [docs/drip.md](../docs/drip.md).
- [x] `@derive(djugular.drip.Job)` (stable `kind`, `aliases`, queue, priority, retries, backoff, uniqueness, compile-time checked `lock_key` templates) and `@derive(djugular.drip.Jobs)` (`try_decode` + `specs`).
- [x] `JobRecord`, `BatchRecord`, and `ScheduleState` models, `bloodline` initial migration, and `djugular.drip.app()` registering `morgue` admin panels ("Retry failed jobs", "Cancel waiting jobs", and "Run now" actions).
- [x] `Queue` (`Database` transactional with `hemorm.atomic`, `Immediate` synchronous), `Worker` (`NoWorker` default on `Host`), `Outcome` (`.Done`, `.Snooze`, `.Discard`, `.Cancelled`, rolling-deploy-safe `.None`), `Ctx` (`heartbeat`, `progress`, `is_cancelled`, `scheduled_for`, `snoozes`, `Ctx.fake`), `enqueue`/`job`, composable `chain`/`batch` (`.then(...)` with `.Stop`/`.Continue`), and test helpers (`enqueued_of`, `inspect`, `drain`, `advance_secs`, `cancel`).
- [x] Pure-Blood 5-field cron parser (`*`, steps, ranges, lists, Sunday 0/7, aliases, Vixie day/weekday rules, `Settings.time_zone` offsets) and parameterized `App.schedules` (`Missed.RunOnce`/`.Skip`/`.RunAll`), plus `djugular.drip.check()`, `prune_completed()`, and `blood run -- runworker [--queues a,b] [--concurrency N] [--once] [--shutdown-timeout 30]`.
- [x] Removed `djugular.drip` stubs so [docs/drip.md](../docs/drip.md) and [docs/hemorm.md](../docs/hemorm.md) type-check against the real package.

## Next: vitals

Josh picked `vitals` (debug toolbar, request profiler, and test query budgets) next, after [a blind 2x2 A/B test](sources/2026-12-27-josh-vitals.md). Design and notes in [vitals](parts/vitals.md) and [docs/vitals.md](../docs/vitals.md).

- [x] Blind 2x2 A/B test comparing Zero-Wiring Ambient Observer (`Monitor`) vs Explicit Composable Instrumentation (`Store` + `watch` + `Dashboard` + `Profile.assert_budget`), synthesizing Proposal B's unified `Profile`/budgets with Proposal A's one-line `Monitor(.{ ... })` setup and all unanimous fixes into [docs/vitals.md](../docs/vitals.md).
- [x] `hemorm.Query.describe()` (parameterized SQL, normalized structural fingerprint, FNV-1a param hash, automatic PK-lookup detection) and `Answer.row_count()`.
- [x] Per-request fiber-isolated tracing in `@derive(djugular.Serve)` (`ObserveDb`, `ObserveTemplates`, `ObserveQueue` when `drip.Queue` is used), zero allocations when disabled, gated on `debug && internal_ips` with `also_redact` additive scrubbing and `capture_params: false` by default.
- [x] Floating collapsible side toolbar injected before `</body>`, `Server-Timing` and `X-Vitals-Id` headers on all monitored responses (HTML, JSON, redirects), standalone `/__vitals/` + `/__vitals/{id}` dashboard (self-excluded from History), and shared panels embedded in 500/404 autopsy pages.
- [x] `djugular.vitals.Profiler` bundle + `capture`, `profile`, `assert_queries`, `assert_no_n_plus_one`, `Profile.over_budget`/`assert_budget`, `span`, `note`, `history()`, `find(id)`, and `djugular.testing.Client.from_ip(...)`.
- [x] Removed `djugular.vitals` stub so [docs/vitals.md](../docs/vitals.md) type-checks against the real package.

## Next: Environment and secrets

Josh picked `.env` / secret management next and asked to explore Varlock and run [a blind 2x2 A/B test](sources/2026-12-27-josh-env.md). Design and notes in [Environment and secrets](parts/env.md) and [docs/env.md](../docs/env.md).

- [x] Blind 2x2 A/B test comparing Proposal A (Blood-struct-first + Varlock `.env.schema`, `djugular.Secret`, always-on Secret Guard) vs Proposal B (`.env.schema`-first codegen, plain `str` + metadata, opt-in `EnvGuard`), synthesizing Proposal A + real upstream Varlock `@env-spec` syntax and all unanimous fixes into [docs/env.md](../docs/env.md) and [docs/project.md](../docs/project.md).
- [x] `djugular.Secret` opaque wrapper (`Show`, `std.Json`, and `templatelet.Context` always emit `"[REDACTED]"`; constant-time `Eq`; explicit `.expose()`).
- [x] `@derive(djugular.Env)` with `Secret`, `Option<Secret>`, `str`, `bool`, `i64`, `u64`, `f64`, `Vec<str>`, `Option<T>`, unit enums, `kind: .Url/.Email/.Port/.Host`, `min_length`/`max_length`/`min`/`max`, `public: true`, `dev_default`, `required_in`, and `{T}.schema()` / `{T}.secrets()`.
- [x] Layered `.env` / Varlock `@env-spec` loader (`read_env`, `read_env_with`, `read_env_opts`, `read_env_from`, `EnvSources`) with strict precedence (`.env.schema` < `.env` < `.env.<env>` < `.env.local` [skipped in `production`/`test`/`CI` or `# @disable=forEnv(...)`] < OS env), lazy winning-layer resolvers (`file(...)`, `if(forEnv(...), ...)`, `${VAR}` with cycle & taint checks, capability-gated `exec(...)`), and seamless upstream `varlock run -- ...` interop.
- [x] Always-on runtime Secret Guard (`Settings.env_secrets`, `Settings.secret_guard`) scanning buffered text responses and outgoing headers (with embedded URL password extraction, URL/JSON/HTML-escaped variants, `min_secret_len: 12`, binary skip, and `exempt_paths`), plus automatic scrubbing of 500 `Coroner` reports, debug autopsy pages, and `djugular.vitals` traces.
- [x] Pre-startup `djugular.manage_env<T>()` CLI (`env schema [--check] [--ts <path>]`, `env check`, `env scan`) and removal of the `@derive(djugular.Env)` / `read_env` stub.

## Next: Caching

Josh flagged `Redis` as vendor lock-in, ran [a blind 2x2 A/B test](sources/2026-12-27-josh-cache.md), and chose `RespStore` alongside five other vendor-neutral backends. Design and notes in [Caching](parts/cache.md) and [docs/cache.md](../docs/cache.md).

- [x] Blind 2x2 A/B test comparing Proposal A (String-Key-First + protocol layers) vs Proposal B (Typed `@derive(djugular.cache.Key)`-First + protocol layers), synthesizing Proposal B + vendor-neutral `RespStore` and all unanimous fixes into [docs/cache.md](../docs/cache.md), [docs/project.md](../docs/project.md), [docs/testing.md](../docs/testing.md), and [docs/templatelet.md](../docs/templatelet.md).
- [x] `@derive(djugular.cache.Key)` compile-time placeholder validation (`template`, `ttl`, `version`, `tags`), typed operations (`fetch`, `get_key`, `put`, `evict`, `invalidate_tags`, `invalidate_tag`), string-key helpers (`get`, `set`, `delete`, `get_many`, `set_many`, `get_or_set`, tagged variants), generation-safe tag invalidation, schema-change corrupt JSON recovery, and in-process singleflight stampede coalescing.
- [x] Split atomic `djugular.cache.Counters` (`add_key`, `incr_key`, `add`, `incr`) from `djugular.cache.Cache` (`default Disabled` on `djugular.Host` and `djugular.Web`) so eventually-consistent (`CloudflareKv`) and no-op (`Disabled`) backends fail at compile time on atomic locks/counters.
- [x] All six vendor-neutral backends: `Memory` (bounded by `max_entries` + `max_bytes` LRU with non-evicting tag table), `Database` (`CacheEntry`/`CacheTag` models, `bloodline` initial migration, `djugular.cache.app()`, `prune_expired()`), `RespStore` & `RespStore.Secret` (RESP2/3 TCP/TLS over `valkey://`, `valkeys://`, `redis://`, `rediss://`), `Memcached` (ASCII TCP with SHA-256 key safety), `CloudflareKv` (Workers KV REST API with `djugular.Secret` bearer token), and `Disabled`.
- [x] `{% cache name, ttl [, vary...] [, tags=[...]] %} ... {% endcache %}` in `templatelet` (wired through `ProjectTemplates` and refusing `csrf_input`/`csrf_token` inside cached blocks), hardened `djugular.cache.page()` (ETag/304, `Vary`, bypass on `Authorization`/`sessionid`/`session`/`Set-Cookie`/CSRF/non-200/non-GET-HEAD), `djugular.vitals.ObserveCache` profiling, and removal of the `djugular.cache` stub.

## Next: Uploaded files and object storage

Josh requested a clean shared object-storage service abstraction (rather than coupling `files` into `bloodbank`), ran [a blind 2x2 A/B test](sources/2026-12-27-josh-files.md), and adopted the synthesized `djugular.storage` + `@derive(djugular.files.Policy)` design. Design and notes in [Uploaded files and storage](parts/files.md) and [docs/files.md](../docs/files.md).

- [x] Blind 2x2 A/B test comparing Proposal A (`ObjectStore` + `files.Storage`) vs Proposal B (Unified `Store` + declarative upload policies), synthesizing shared `djugular.storage` + `@derive(djugular.files.Policy)` + all 7 unanimous fixes into [docs/files.md](../docs/files.md), [docs/bloodbank.md](../docs/bloodbank.md), [docs/testing.md](../docs/testing.md), and [docs/project.md](../docs/project.md).
- [x] Extracted shared `djugular.storage` (`ObjectStore`, `Bucket` with `djugular.Secret` + `public_url`, `Local`/`LocalWith`, `S3` SigV4 header & query presigning + conditional PUT + range GET + copy + ListObjectsV2 + multipart, `Memory`, fail-closed `Disabled`) and refactored `djugular.bloodbank` onto it (deleting duplicated `bloodbank/s3.blood` while keeping backup buckets isolated from app media).
- [x] Byte-safe RFC 7578 `multipart/form-data` parser wired into `djugular.Request` (`Settings.max_upload_bytes` / `max_upload_files`, runs before CSRF so multipart forms work with `csrfmiddlewaretoken`), strict magic-byte MIME sniffer (JPEG/PNG/WebP/GIF/AVIF/PDF/MP4 brand check/WebM DocType check; catches SVG/HTML spoofing), and `Request.file()`/`Request.files()`.
- [x] `@derive(djugular.files.Policy)` compile-time validated upload policies, typed `djugular.files.Error`, validate-before-write (`check`/`check_opt`), transactional `Stage` (`defer s.cleanup()`, `s.save`, `s.commit`), one-step `receive`/`receive_opt`, two-step verified direct uploads (`begin_upload` → `finish_upload` with `head` + `get_range` sniffing and `pending/` promotion), named multi-store `Stores` (refusing `.Private` on public stores), `Dir`/`DirWith`/`S3`/`Memory`/`FromStore`/fail-closed `Disabled`, safe `/media/*` + HMAC-signed `/__files/signed/*` & `PUT /__files/upload/*`, `file_url(...)` template helper, `morgue` file upload inputs, and removal of the `djugular.files` stub.

## Next: tourniquet (feature flags)

Josh picked feature flags (`tourniquet`) next, after [a blind 2x2 A/B test](sources/2026-12-28-josh-tourniquet.md). Design and notes in [tourniquet](parts/tourniquet.md) and [docs/tourniquet.md](../docs/tourniquet.md).

- [x] Blind 2x2 A/B test comparing Proposal A (Typed Enum-First) vs Proposal B (Per-Flag Structs + Multivariate + Explicit `Context`), synthesizing Proposal A's unit enum + Proposal B's unified `Context`/`Decision` + all unanimous safety/Blood 0.0.21 fixes into [docs/tourniquet.md](../docs/tourniquet.md).
- [x] `@derive(djugular.tourniquet.Flags)` unit enum derive (`key`, `description`/doc fallback, `default_on`, `expose`, duplicate-key validation), `FlagRule` model + `bloodline` initial migration + `morgue` admin with bulk Kill/Unkill actions, and `djugular.tourniquet.app(specs)`.
- [x] Fail-closed `Disabled` default on `djugular.Host`/`djugular.Web` (refused at startup via `djugular.tourniquet.check()` when `tourniquet.app(...)` is installed without `Database`/`DatabaseWith`), `mode` (`default`/`on`/`off`/`targeted`) separated from independent emergency `killed` cut-off, SHA-256 monotonic per-flag-salt percentage bucketing (immune to `secret_key` rotation), active-only `active_exposed<F>()`, `vitals` `ObserveSwitches` notes, deterministic in-memory `Rules(rules()...)` test layer, `blood run -- tourniquet` CLI (`status`, `sync`, `kill`, `unkill`, `on`, `off`, `default`, `percent`, `staff`), and removal of the `djugular.tourniquet` stub.

## Next: specimens (sample rows)

Josh picked `specimens` (test factories / sample rows) next, after [a blind 2x2 A/B test](sources/2026-12-28-josh-specimens.md). Design and notes in [specimens](parts/specimens.md) and [docs/specimens.md](../docs/specimens.md).

- [x] Blind 2x2 A/B test comparing Proposal A (Model-First + Ambient `Lab`) vs Proposal B (Explicit `Tray` + `Recipe`), synthesizing `M.specimen(n)` + explicit local `Tray` + pure recursive `SpecimenNode` parent trees + all Blood 0.0.21 and safety fixes into [docs/specimens.md](../docs/specimens.md).
- [x] Upgraded `@derive(hemorm.Model)` (`sample_str` with `max_length` truncation and `.Email`/`.Url`/`.Slug` kinds, `n`-varying `unique` and `unique_together` fields even when defaulted, pure `specimen_row`/`specimen_node`/`set_fk_id` trait methods with active-path cycle detection).
- [x] Built `djugular.specimens` (`Tray`, `tray`, `tray_from`, `next`, `limit`, `created`, `build`, `share`, `share_column`, `unshare`, atomic `create`/`create_one`/`create_many`/`create_many_with`, `attach`, auth helpers `user`/`staff`/`superuser`/`user_with_password`, and one-shot `create` starting at `1001`) and removed the `djugular.specimens` stub.

## Next: Social login (OAuth2 / OIDC)

Josh picked social login next (ahead of 2FA), after [a blind 2x2 A/B test](sources/2026-12-28-josh-social-login.md). Design and notes in [Social login and auth](parts/auth.md) and [docs/auth.md](../docs/auth.md#log-in-with-another-site).

- [x] Blind 2x2 A/B test comparing Proposal A (Settings-First + `hemorm.Db` hook) vs Proposal B (Service-First + Policy + `SocialHook`), synthesizing Proposal B + all security/Blood 0.0.21 fixes into [docs/auth.md](../docs/auth.md#log-in-with-another-site).
- [x] Added `SocialAccount` model (`provider`, `issuer`, `provider_uid`, `encrypted_tokens`) + `0003_social_account` migration + `morgue` admin + `User.has_usable_password()`, and removed the social login stubs.
- [x] Built `djugular.auth.Social` (`default NoSocial` on `Host`/`Web`), `SocialProviders` (GitHub `/user/emails` primary+verified, Google, GitLab, Microsoft explicit tenant, Apple ES256 client JWT + `POST -> 303 -> GET` `form_post` handoff, generic OIDC lazy discovery + JWKS caching + RS256/RS384/RS512/PS256/ES256/ES384/EdDSA signature verification), per-provider policy (`allow_signup`, `allowed_domains`, `trust_unverified_email`, `link_verified_email`, opt-in AES-256-GCM + HKDF `store_tokens`), transactional `SocialHook` (`on_signup`, `on_connect`, `on_login`), passwordless `SetPasswordForm` on `/accounts/password_change/`, atomic disconnect lockout guard, and offline `FakeSocial` + `http.Client.Stub` protocol tests.

## Next: Two-factor auth (TOTP, passkeys, recovery codes)

Josh picked two-factor auth next, after [a blind 2x2 A/B test](sources/2026-12-28-josh-two-factor.md). Design and notes in [Auth, social login and two-factor auth](parts/auth.md) and [docs/auth.md](../docs/auth.md#ask-for-a-second-step).

- [x] Blind 2x2 A/B test comparing Proposal A (Minimal TOTP + Passkeys + `second_step_required`) vs Proposal B (`TwoFactorOptions` + Step-Up Freshness + Rate Limits + Discoverable Passkeys + `FakeAuthenticator`), synthesizing Proposal B + all 6 unanimous/critical fixes into [docs/auth.md](../docs/auth.md#ask-for-a-second-step).
- [x] Added `TotpDevice`, `Passkey`, and `RecoveryCode` models + `0004_two_factor` migration + read-only `morgue` registrations + `User.has_second_step()` + `TwoFactorOptions` / `Settings.admin_second_step` / `Settings.secret_key_fallbacks`, and deleted the remaining `djugular.auth` stubs.
- [x] Built RFC 6238 TOTP (`totp_code_at`, atomic `last_step` replay prevention, HKDF + AES-256-GCM secret encryption with `secret_key_fallbacks` rotation), pure-Blood ISO/IEC 18004 QR Code SVG generator (Versions 2–10), 80-bit Crockford Base32 single-use recovery codes, strict RFC 8949 CBOR + WebAuthn L2 (`ES256`/`EdDSA`/`RS256`, purpose-bound single-use challenges, `sign_count` clone detection with synced `0/0` support, discoverable login, CSP-safe `/static/auth/passkeys.js`), unified `begin_login` across password/social/admin logins, `second_step_required()` / `fresh_auth_required()` / `auth_required(AuthPolicy)` (Bearer `403` fail-closed), `admin_second_step`, `reset2fa` CLI, `Client.login_2fa`, and offline `FakeAuthenticator`.

## Next: Account security, passkey-first UX & passwordless (Auth Pack #1)

Josh committed to making `djugular.auth` a complete modern auth system (Pack #1: user-facing security & passwordless, followed by Pack #2: staff impersonation & scoped Personal Access Tokens; leaving Identity Provider / SAML open for later), starting with [a blind 2x2 A/B test](sources/2026-12-28-josh-auth-pack1.md). Design and notes in [Auth, social login and two-factor auth](parts/auth.md) and [docs/auth.md](../docs/auth.md#let-people-sign-up).

- [x] Blind 2x2 A/B test comparing Proposal A (Settings-First, Batteries-Included Defaults) vs Proposal B (Composable Services & Typed Policy), synthesizing `Settings.account` (`AccountOptions`, `SignupMode`, `EmailLoginMode`, `LockoutOptions`) + zero-`needs` `AccountHook` + all 8 security and Blood 0.0.21 fixes into [docs/auth.md](../docs/auth.md).
- [x] Added `Session` device columns (`user_id`, `ip_address`, `user_agent`, `created_at`, throttled `last_seen_at`), `Passkey.user_handle`, `EmailChallenge`, and `AuthLockout` models + `0005_account_security` migration + superuser-only `morgue` `AuthLockout` admin with bulk "Unlock selected" action.
- [x] Built passkey-first signup (random 16-byte `user_handle`, zero orphan users on cancel, automatic 10 recovery codes), stateless HMAC-signed Conditional UI (`autocomplete="username webauthn"`, `?mode=conditional`, zero anonymous DB session writes, multi-tab safe) on `/accounts/login/` and `/admin/login/`, passkey rename & synced/last-used display, anti-scanner magic links & browser-bound keyed-HMAC 6-digit email OTP (preserving 2FA + email reauth for passwordless users), progressive brute-force lockout (passkey-immune, optional IP flood cap, `unlock_user`/`unlock_ip` + `blood run -- unlock`), projected `SessionInfo` active sessions UI, post-commit non-fatal security alert emails, verified `/accounts/email/change/`, fresh-auth `/accounts/delete/` (protecting last active superuser), and `djugular.auth.check()`.

## Next: Staff impersonation & Personal Access Tokens (Auth Pack #2)

Josh approved Auth Pack #2 after [a blind 2x2 A/B test](sources/2026-12-28-josh-auth-pack2.md). Design and notes in [Auth, social login and two-factor auth](parts/auth.md), [APIs](parts/api.md), [docs/auth.md](../docs/auth.md#view-the-site-as-another-user), and [docs/api.md](../docs/api.md#scoped-personal-access-tokens).

- [x] Blind 2x2 A/B test comparing Proposal A (String Scopes + Writable-Default Impersonation) vs Proposal B (Typed `@derive(djugular.api.Scopes)` + Read-Only-Default Impersonation + Hook), synthesizing Proposal B + all 7 critical security fixes into [docs/auth.md](../docs/auth.md) and [docs/api.md](../docs/api.md).
- [x] `@derive(djugular.api.Scopes)` unit-enum derive (`ScopeSpec`, compile-time key/duplicate validation), `ApiToken` migration `0002_scoped_tokens` (`is_scoped`, `scopes`, `expires_at`, `last_used_ip`, `created_ip`), read-only `morgue` `ApiToken` admin with bulk "Revoke selected", `create_pat`/`create_pat_keys`, atomic conditional `rotate_token` preserving remaining expiry, `user_tokens`/`revoke_user_token`/`revoke_all_tokens`/`prune_expired_tokens`, fail-closed `djugular.api.login_required()` on scoped PATs, `require_scope`/`require_all_scopes`/`require_token_scope`/`has_scope`, strict Bearer `403` refusal on `/admin/*` and `/accounts/*`, and fresh-auth self-service `/accounts/tokens/` UI with security alert emails.
- [x] Staff impersonation (`ImpersonationOptions`, `ImpersonationLog` migration `0006_impersonation`, `auth.impersonate_user` permission, non-superuser permission-superset guard, `AccountHook.before_impersonate` default method, `ModelAdmin.superuser_only`, read-only default with opt-in `allow_writes`, actor-owned session isolation with fresh 2FA preservation, central `impersonation_intercept` auto-termination, CSP-safe `auto_banner` injection on full HTML responses, `{{ impersonation }}` template context, `morgue` "View site as user" card + `/accounts/impersonate/stop/`, and `djugular.auth.check()` validation).

## Next: ribosome (translation)

Josh picked translation (`ribosome`) next, after [a blind 2x2 A/B test](sources/2026-12-28-josh-ribosome.md). Design and notes in [ribosome](parts/ribosome.md) and [docs/ribosome.md](../docs/ribosome.md).

- [x] Blind 2x2 A/B test comparing Proposal A (String Gettext + Ambient `Language`) vs Proposal B (`@derive(djugular.ribosome.Messages)` + Explicit `Locale` + `.po`/`.mo` interop), synthesizing Proposal B + all committee security/Blood 0.0.21 fixes into [docs/ribosome.md](../docs/ribosome.md) and [docs/project.md](../docs/project.md).
- [x] `@derive(djugular.ribosome.Messages)` (compile-time placeholder/field validation, `str`/`i64`/`u64`/`f64` field checks, literal `{{`/`}}` escapes, `count:` disambiguation, duplicate `(ctx, text)` rejection, doc comments exported to `.po`), explicit `Locale` (`code`, `name`, `is_rtl`, `dir`, `say`, `gettext`, `ngettext`, `pgettext`, `npgettext`), `Catalog` (`default Disabled`, `Compiled`, `Memory`), single-pass interpolation with Django `%(name)s` fallback, bounded GNU `Plural-Forms` evaluator, pure-Blood `.po` parser/merger/formatter and bounds-checked binary `.mo` compiler/reader.
- [x] `templatelet` `{% trans %}` / `{% pluralize %}` (stored out-of-line in `Template.trans_blocks` + `run_trans` to keep `run_node` stack frames lean), `_()`/`gettext`/`ngettext`/`pgettext`/`npgettext` with plain-text single-escape XSS defense, `{{ locale }}`/`{{ LANGUAGE_CODE }}`/`{{ LANGUAGE_BIDI }}`, automatic language isolation in `{% cache %}` and `djugular.cache.page()`, RFC 9110 `Accept-Language` negotiation, `Content-Language`/merged `Vary` (only when multi-language), `djugular.ribosome.I18n` (`POST /i18n/setlang/`), `templatelet.extract_messages` AST extractor, `makemessages` / `compilemessages` CLI (with `--check`), `djugular.ribosome.check()`, and removal of the `djugular.ribosome` stub.

## Next: Feeds and sitemaps

Josh picked feeds and sitemaps (`djugular.feeds`) next to complete the README's feature list. Documented in [docs/feeds.md](../docs/feeds.md).

- [x] Built `djugular.feeds` (`src/djugular/feeds/`): RSS 2.0 (`rss`, `rss_xml`), Atom 1.0 (`atom`, `atom_xml`), JSON Feed 1.1 (`json_feed`, `json_feed_str`), XML sitemaps (`sitemap`, `sitemap_xml` with `ChangeFreq`, clamped `priority`, `hreflang` `Alternate`, and 50,000-URL cap), sitemap indexes (`sitemap_index`, `sitemap_index_xml`), and `robots.txt` (`robots`, `robots_txt`), with XML 1.0 escaping + control-char stripping, URL scheme filtering, RFC 2822/3339 timestamps, deterministic `ETag` and `Last-Modified` headers, and removal of the `djugular.feeds` stub.
- [x] Finished security middleware (`ssl_redirect`, `hsts_seconds`, `csp`, `csp_report_only`, lazy per-request `csp_nonce`, and `blood run -- check [--deploy]`), deleted `src/stubs/djugular/project.blood`, and cleared all stale pre-build doc warnings.

## The docs

Josh wants the API right in the README and docs before any code ([source](sources/2026-12-23-josh-docs-first.md)).

- [x] Draft the [README](../README.md) and the docs for [templatelet](../docs/templatelet.md), [hemorm](../docs/hemorm.md) and [bloodline](../docs/bloodline.md), with every example type-checked.
- [x] Draft the rest: a [tutorial](../docs/tutorial.md), views, middleware, forms, users, the admin, projects, testing and the smaller parts. Josh [agreed to the main choices](sources/2026-12-23-josh-whole-framework.md#what-josh-decided).
- [x] Move the README and tutorial to [the summer camp](what-djugular-is.md#theme).
- [x] Move the other pages, and make all of them [darker](sources/2026-12-23-josh-dark-and-intake.md).
- [x] Draft [the first packages](packages.md#first): [JSON APIs](../docs/api.md), [tourniquet](../docs/tourniquet.md) (feature flags), `.env` files, CORS, static files, social login, cloud storage, schedules and htmx.
- [x] Draft [Inertia](../docs/inertia.md) and [Vite](../docs/project.md#build-scripts-and-styles-with-vite), which Josh [asked for](sources/2026-12-23-josh-inertia.md), and match [dj-inertiajs](parts/inertia.md#from-dj-inertiajs).
- [x] Name the admin [morgue](../docs/morgue.md) and background tasks [drip](../docs/drip.md), and draft [vitals](../docs/vitals.md) and [specimens](../docs/specimens.md).
- [ ] Josh reviews the API.

## Next: templatelet

Josh agreed to start here ([source](sources/2026-12-23-josh-port-shape.md)). The steps are an agent's proposal:

- [x] Settle where [Django's license](what-djugular-is.md#license) goes. The next steps copy templates out of Django's tests.
- [x] Set up the project so `blood test` runs.
- [x] Pin Blood's version. It's 0.0.21, in the lock file and the README.
- [x] Start the tests with [39 saved cases](testing-against-django.md#after-the-move-to-jinja). Josh [agreed to these](sources/2026-12-23-josh-no-python.md), and to no Python in the project.
- [x] Save cases [from Django's own template tests](testing-against-django.md#how-much-can-be-saved), by [running Django outside the project](testing-against-django.md#how-it-works).
- [x] As each real package is built, check the docs' examples against it and delete [its stub](../tools/doctest/README.md). All feature stubs and `src/stubs/djugular/project.blood` are deleted; all 29 doc pages compile directly against the real packages.
- [x] Lexer and parser: text, `{{ }}`, `{% %}`, `{# #}`, and syntax errors with a line number.
- [x] The [value type](parts/templatelet.md#what-blood-changes), variable lookups, autoescaping and the first few filters.
- [x] `if`, `for`, `with` and `comment`.
- [x] `include`, `extends` and `block`, with a file loader.
- [x] Move the docs, and the API for filters and functions, to [Jinja](parts/templatelet.md#direction).
- [x] Josh reviews [the choices in them](parts/templatelet.md#direction).
- [x] Save [MiniJinja's cases](testing-against-django.md#after-the-move-to-jinja), with its license.
- [x] Jinja's lexer and expressions: arithmetic, comparisons, calls, tests and whitespace control.
- [x] Its tags: `for` with `loop`, `set`, `macro`, `import`, `call`, `filter`, `raw`, and `super()` and `self` in blocks.
- [x] Its filters and tests, then the Django filters that stay.
- [x] Rendering one block by name.
- [x] Delete what only Django's language needs.
- [x] Keep parsed templates when `debug` is off.
- [x] `url` and `static`.
- [x] `csrf_input` and `csrf_token`.
- [x] `{% cache %}` (with vary expressions, `tags=[...]`, and CSRF refusal).
- [x] `{% trans %}` and `_()` / `gettext` / `ngettext` / `pgettext` / `npgettext`, wired to `djugular.ribosome`.

## Then: serve a page

Josh agreed to build enough HTTP for this before the ORM ([source](sources/2026-12-23-josh-http-next.md)):

- [x] `djugular.Views`, the request, `render`, and pages for errors.
- [x] `Settings`, `manage()` and `runserver`.
- [x] Django's standard middleware, as far as it goes without a database, and static files with `debug` on.
- [x] [An example site](../examples/camp) that runs.
- [x] CSRF.
- [x] `collectstatic`, and static files with `debug` off.

## Then: hemorm

Josh put it before Inertia ([source](sources/2026-12-23-josh-http-next.md)):

- [x] The derive: fields, options, included structs, choices and hooks.
- [x] Queries, relations, transactions and layers, on SQLite and in memory.
- [x] PostgreSQL.
- [x] `before_save` that can refuse, and `created` and `saved` for layers.
- [x] `get_object_or_404`, `paginate`, and models in templates.
- [x] Move [the example site](../examples/camp) onto a database.
- [x] `hemorm.Date`, `hemorm.Decimal`, `hemorm.Json`, and `hemorm.Uuid` columns (with SQLite/PostgreSQL DDL, `bloodline` autodetection, `intake` validation, `FromText`, `Sample`, and `templatelet.Context`).
- [x] Check it against [Django's own results](testing-against-django.md).

## Then: bloodline

Josh put it next ([source](sources/2026-12-23-josh-bloodline-next.md)):

- [x] The operations, what each does to the models, and what undoes it.
- [x] Their SQL, for SQLite and PostgreSQL.
- [x] `makemigrations`, with its questions, `--merge` and `--empty`.
- [x] `migrate`, forward and back, `showmigrations` and `sqlmigrate`.
- [x] [The example site](../examples/camp) has migrations, one of them for data.
- [x] Check its autodetector and SQLite migrations against [Django's own results](testing-against-django.md).
- [x] A lock, so two servers can't migrate at once (`pg_advisory_xact_lock` per migration on PostgreSQL, atomic `djugular_migration_lock` table on SQLite, plus `--force-unlock` for SQLite).

## Then: intake, with CSRF

Josh put it next ([source](sources/2026-12-23-josh-intake-next.md)):

- [x] The derive, the widgets, and Django's checks and wording.
- [x] Forms for a model, with `unique`, and menus of rows.
- [x] CSRF, and a test client that can send forms.
- [x] Compare it with [Django's own results](testing-against-django.md#in-the-framework-today).
- [x] [The example site](../examples/camp) has a form.
- [x] Format-agnostic [`intake.Schema`](../docs/api.md#formats) (shipped in Pass 1 under [Next: APIs](#next-apis)).

## Then: users and sessions

Josh put them next ([source](sources/2026-12-23-josh-users-next.md)):

- [x] Sessions and messages.
- [x] Users, groups and permissions, with their migration.
- [x] Pages to log in, log out and change a password.
- [x] `createsuperuser`, `changepassword` and `clearsessions`.
- [x] `as_user` and `client.login`, for tests.
- [x] [The example site](../examples/camp) has logins.
- [x] Resetting a password and confirming an address, with [mail](parts/mail.md).
- [x] Social login (OAuth2 / OIDC providers, account linking, `SocialHook`, and `FakeSocial`).
- [x] A second step (TOTP authenticator apps, passkeys, and recovery codes).

## Horizon (v2)

All README v1 features are built and every doc page compiles directly against the real packages. Josh moved **deployment** to #1 on the v2 horizon ([direction](sources/2026-12-28-josh-deploy-horizon.md), [blind A/B test](sources/2026-12-28-josh-deploy-ab.md)):

- [x] **1a. [Deployment](parts/deploy.md) Pass 1 (`djugular.deploy` + runtime primitives — experimental scaffolding, not yet verified on live cloud providers):** pre-boot `Manifest` & `djugular.deploy.manage(manifest)` (`list`, `doctor`, `init`, `diff`, `env push`, `up`, `verify`), stacked `Platforms` service (`default Builtins`) with pure `probe -> plan`, 3-way SHA-256 reconciliation (`.djugular/deploy.state.json`), stdin-only secret delivery + redaction, exact-match `/healthz`/`/readyz` + `djugular.health.Readiness`, pre-open fail-closed `bloodbank.restore_if_missing` & `transfusion --if-missing`, supervised `runserver --with-worker`, and experimental starter plugins for **`vps`**, **`docker`**, **`fly`**, **`kamal`**, and **`cloudflare-containers`** ([docs/deploy.md](../docs/deploy.md)).
- [x] **1b. Deployment Pass 2 (Tier 3 Native Serverless — offline-tested):** `djugular.lambda.serve()`, offline `handle_event()`, and `load_ssm_env()` + `SsmEnv` (AWS Parameters & Secrets Extension + SigV4 SSM `GetParameters` fallback), build-time `deploy embed` with `Settings.embedded_static` memory static serving, `djugular.hemorm.Turso` + `NeonHttp` HTTP SQL drivers, and **`lambda`** + **`cloud-run`** plugins.
- [x] **1c. Deployment Pass 3 (Tier 4 Edge Wasm — Verified Live on Cloudflare Workers):** `djugular.edge` (`Bindings`, `MemoryBindings`, zero-`Unsafe` `WasmHost` + `WasmBindings`, zero-POSIX `Clock`/`Random`/`Console`/`Env` + `std.sys.MemFs()`, `D1` `sql.Db` + `hemorm.Sql` with real `meta.changes` and `BLOB` round-trip, `Kv` `Cache`, `R2`/`R2Public` `ObjectStore`, and `dispatch_wasm` / `handle_fetch` verified at 812 KiB gzipped, 9 ms startup, and 0 POSIX/WASI/SQLite imports on live Cloudflare Workers), plus the **`cloudflare-workers`** plugin emitting `cf deploy --prebuilt` Build Output v0 (`worker/worker.config.json`, full JSPI `worker/index.mjs` shim, `deploy/build-wasm.sh`).
- [x] **2. Human & agent docs + machine-readable CLI:** restored voice across `README.md` and `docs/`, added installable `skills/djugular/` skill + root `llms.txt` + README one-liner, built `blood run -- inspect [--json]`, multi-pass `blood run -- check [--deploy] [--json]` with `fix` hints, and `--json` output for `env check`, `tourniquet status`, `deploy list`, and `deploy doctor`.
- [x] **3. [Agent-first error tracking (`djugular.coroner`)](parts/coroner.md):** fixed `Configuration.now()` (`Clock.wall()`), added value-free `hemorm.Query.describe_safe()`, fixed `vitals` `ObserveDb`/`ObserveCache` to record failed ops, added structured `Report` + `X-Djugular-Error-Kind`, built isolated WAL SQLite `coroner.Sqlite` + `Memory` + `Capture` + `Scope`/`with_scope`/`ObserveDb`/`ObserveSwitches` + Secret Guard scrubbing + release-ordered regressions + `exit 101` trap-slot recovery + quarantined `Dossier` + honest `ReproScaffold` + proof-carrying `verify`/`resolve --test` + `Sentry` envelope exporter + `blood run -- coroner` CLI ([docs/coroner.md](../docs/coroner.md)).
- [x] **4. Post-sprint hardening (Rounds 1 & 2, [2026-12-28 audit](sources/2026-12-28-peanut-gallery-audit.md)):** eliminated UTF-8 byte-slicing/offset traps across the entire framework (including unauthenticated `Authorization: €€€`, `Accept-Language: es;q=0.12é`, NDJSON >4096B, `İ` ASCII lowercasing, `.po`, TypeScript, and Vite chunked SSR); hardened auth & IP boundaries (exact `X-Djugular-Peer` stripping on Server/Lambda/Edge, `Bucket` redacted `Show`, scoped PAT refusal, passkey-signup `link_verified_email` takeover guard, last-passkey lockout guard, recovery-code acknowledgment, social refresh-token preservation, transactional last-superuser delete); fixed local/S3 storage data-loss & conditional-write bugs, multipart parser, `files` `HEAD`/ETag promotion, and `cache.page()` (`X-Inertia`, `private`/`no-store`, raw bytes/headers) + atomic SQL DB cache; wired real 300ms `SIGTERM` `/readyz == 503` drain window, `drip` lock-key SQL exclusion + lease tokens + atomic terminal propagation, `coroner verify --exact` + unique non-destructive trap slots, `tourniquet` column-specific updates, and `ribosome` `.po` read safety; fixed Dockerfile stage order (`export` before `runtime`), `/root/.blood/bin` PATH, VPS step order, loopback `verify` retries, `specimens.attach`, JSON Feed 1.1 / sitemap limits, `vite` manifest retry & CSS links, `inspect`/`check` live service & migration status, `SKILL.md`/`llms.txt` bootstrap, and isolated hostile-probe `scripts/smoke.sh`.
- [x] **5. Round 3 & 4 correctness + claim-vs-reality hardening:** fixed nested SQLite migration cascade-delete guard, SQLite `Decimal` `TEXT` precision, plain `makemigrations` across all built-in apps (`drip` `0002`/`0003`, `cache` `0002` `BIGINT`), `bloodbank` fail-on-gap/unique staging/exclusive multipart/`--at --if-missing` + strict S3 XML, pool-safe `pg_advisory_xact_lock`, and `hemorm.test_postgres()` with `HEMORM_REQUIRE_POSTGRES=1`; fixed `serve_on` `UseUninit` WebSocket build regression, Inertia v3 `<script data-page="app">` + SSR `/render` + `rescue: true`, real keyset `cursor_paginate`, compile-time `@derive(hemorm.Model, intake.Schema)` refusal, `cache.Database.clear()` + CSP nonce rewriting, unified fail-closed `djugular.client_ip`, and WebSocket auth/`401` + fragmented frames; fixed `morgue` >500 M2M safe reconciliation, real admin file uploads, and self-delete FK safety; fixed `drip` `.RunAll` cursor batching, bounded heartbeats, `claims` counter stale-lease guard, `JobScope` Coroner breadcrumbs, `--shutdown-timeout`, and cron UTF-8; fixed `auth` `select_for_update` lockout guards, 2FA failure counter, and password-reset `max_email_requests_per_hour`; wired cache outages to Coroner, `Sentry` forwarding, honest `coroner` store errors, `files` transient pending preservation + strict multipart closing delimiter; fixed VPS literal env loader + asset uploads, Cloud Run probes, Lambda stdin secrets + SSM parameter names, Compose `/data/app.db`, Vite Node builder stage, `Settings.media_url`, `Manifest.entry`, `ToolAvailable.hint`, removed dead `explain_slow`, made KV `clear()` fail loudly, added DB-backed WebSocket to `src/camp` + `scripts/smoke.sh`, and added `.github/workflows/ci.yml` with PostgreSQL 16 + sequential package tests.
- [x] **6. Uniform 30-package `djugular.*` domain architecture (Pattern 2 — lean opt-in core, strict 1 package = 1 namespace):** moved `src/camp` → `examples/camp` and `src/stubs` → `tools/doctest`; renamed `templatelet`, `hemorm`, `bloodline`, and `intake` under `src/djugular.*`; extracted all feature subsystems out of `src/djugular/` into 29 uniform opt-in sibling packages (`src/djugular` + 29 `src/djugular.<domain>` packages, including `djugular.telemetry`, `djugular.auth`, `djugular.auth.social`, and `djugular.auth.mfa`). Enforced strict 1-package = 1-namespace (zero cross-package namespace squatting: `djugular.Error` back in `src/djugular/error.blood`, `djugular.env` owning `namespace djugular.env`, `djugular.morgue` owning `ModelAdmin` via `Registered([...])`, `djugular.auth`/`djugular.api`/`djugular.auth.mfa` owning their own `Configured(...)` options off core `Settings`), shrunk `src/djugular/` to a flat 6.1k LOC core with zero subdirectories, and removed `bsqlite`, `lz4`, and `tls` from `src/djugular/package.blood` (and `tls` from core `djugular.auth`).
- [x] **7. Historical-revisionism remediation (zero scope cuts):** restored Django-compatible `dumpdata`, `loaddata`, and `flush` (`src/djugular/fixtures.blood`, topological FK sort, M2M sync, PK preservation, Postgres sequence reset); built real read-only `vitals` `EXPLAIN` (`Options.explain_slow`, `explain_query`/`explain_profile`, on-demand `GET /__vitals/{id}/explain/{idx}`, strict SELECT-only guard, native DB `EXPLAIN` + `sqlite_master` index fallback on `bsqlite`); completed all three deploy gaps (`Settings.embedded_static` memory static serving in `static.blood`, `djugular.lambda.load_ssm_env()` + `SsmEnv` via Parameters Extension + SigV4 SSM `GetParameters`, and `djugular.hemorm.Turso` + `NeonHttp` HTTP SQL drivers); and extended `djugular.Extras` with `checks(deploy)` across `morgue`, `pulse`, `inertia`, `drip`, `tourniquet`, `ribosome`, `coroner`, `vitals`, `cache`, `capillary`, `auth`, and `api` so `inspect --json` and `check --json` aggregate every wired package's resources and structured findings in one pass.
- [ ] **Architecture cleanup & live cloud verification:** split `Configuration`, teach `@derive(djugular.Serve)` to expand external package bundles (avoiding the four-service `djugular.auth.*` `needs` list on `visitors`), run CI green on GitHub with real PostgreSQL, and build/deploy one real Linux container image end-to-end.
- [ ] **Runnable Markdown doctests (and potential standalone Blood package):** upgrade `tools/doctest/check.blood` beyond `blood check` with Rust-style fence modifiers (`blood,run`, `blood,build` to catch BIR `UseUninit` regressions, and `blood,compile_fail` to verify negative claims like `intake.Schema` refusing models), with the option to spin out a reusable Blood Markdown doctest package once proven on djugular's docs (unless Blood adds native `blood test --doc` first).
- [ ] **Dogfood `examples/camp` & `startproject`:** exercise the full built stack (morgue, drip, vitals, cache, files, tourniquet, auth/passkeys, ribosome, feeds, deploy) in Camp Redwater and add a project generator.
- [ ] **History (`forensics`) & Search (`bloodhound`):** row revision history/audit trail and unified SQLite FTS5 / PostgreSQL full-text search (building blocks toward a CMS).
- [ ] **Remaining [Next packages](packages.md#next) & [a CMS](packages.md#a-cms):** image thumbnails, tags/trees, `pulse` live partials, payments, and eventually a Wagtail-style CMS.

### Pie-in-the-sky & agent-first

Captured from [2026-12-28 brainstorming](sources/2026-12-28-josh-pie-in-the-sky.md) — features that lean into Blood's effect system, single binaries, and the agent-first experiment:

- [ ] **Deterministic simulation & chaos testing** (placeholder name: `seance`): FoundationDB-style deterministic chaos testing across concurrent requests, `drip` workers, and `bloodbank` WAL checkpoints (the crash-capture, repro-scaffold, and proof-carrying verification loop shipped in [`djugular.coroner`](parts/coroner.md)).
- [ ] **Zero-config full-site smoke crawler (`blood run -- smoke`):** walk every mounted route from `Site.urls()`, seed rows via `specimens`, and assert zero 500s, zero N+1s (`vitals`), zero Secret Guard triggers, and valid HTML/OpenAPI output in one command.
- [ ] **Compile-time tenant isolation** (placeholder name: `quarantine`): `@hemorm.Model(tenant: "...")` + a `ScopedDb` layer so querying a tenant-scoped model without an active tenant scope (or explicit `SystemWide` opt-in) fails to compile.
- [ ] **Built-in MCP server for every app (`blood run -- mcp`):** expose `inspect`, `check`, `vitals` traces, pending migrations, dev `tourniquet` flags, `drip` queues, and `coroner` error reports over stdio without raw SQL or log scraping.
- [ ] **First-class structured LLM primitives** (placeholder name: `oracle` / `djugular.ai`): `ask<T>(prompt)` built on `intake.Schema` JSON Schema + validation-feedback retries, streaming over `pulse`, token/cost tracking in `vitals`, and an offline `FakeLlm` test layer.
- [ ] **Live agent benchmark ("dogfood the one-liner"):** hand fresh agents the README one-liner with real app briefs, measure first-shot compile + test pass rates, and feed every failure back into `skills/djugular/`, compiler diagnostics, and `check --json`.
- [x] **Agent-first self-hosted error tracking (`djugular.coroner`):** isolated WAL SQLite store, structured fingerprint grouping, safe SQL/flag/input-shape capture, quarantined JSON dossiers, honest repro scaffolds, proof-carrying `verify`/`resolve`, trap-slot recovery, and `Sentry` envelope export.
- [ ] **Zero-JS reactive HTML partials (`pulse` v2):** wire `hemorm.Db` write layers, `templatelet` single-block rendering, and `pulse` SSE so views subscribe a template block to a query/topic and push HTML diffs on commit.
- [ ] **Offline browser-tab mode (`djugular.edge` + Service Worker):** run the existing zero-POSIX `wasm32-unknown-unknown` build inside a browser Service Worker backed by OPFS/IndexedDB.
- [ ] **Multi-node SQLite read replicas** (placeholder name: `bloodstream`): read nodes tailing `bloodbank` LTX frames over HTTP/SSE from the primary and proxying writes back.

## Later

After Django's own parts, [the packages everybody installs](packages.md#first), then [the next ones](packages.md#next), and eventually [a CMS](packages.md#a-cms).

[The admin](parts/morgue.md) was to come after the first version, and shipped as the last of the seven steps. Josh hasn't said what the first tagged release holds.

## Open

- **What the first version holds,** and whether that's the admin too, now that it's one of the seven steps.
