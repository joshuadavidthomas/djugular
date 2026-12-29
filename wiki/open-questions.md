# Open questions

Everything unanswered across the project, and every contradiction, by area, with the pages it touches. Strike an item off by deleting it in the commit that answers it.

## The port

- **The API in the drafted docs:** Josh [agreed to the main choices](sources/2026-12-23-josh-whole-framework.md#what-josh-decided) and hasn't reviewed the rest. → [Roadmap](roadmap.md)
- **Another bloodline:** another Blood project has the name. Proposed: keep ours. → [What djugular is](what-djugular-is.md#open)
- **The user model:** fixed, or one a project can replace. Proposed in the docs: fixed. → [What djugular is](what-djugular-is.md#open)
- **Unaudited cryptography:** ship logins with a warning, or wait. Built with a warning, in the docs and the README. → [What djugular is](what-djugular-is.md#open)
- **What the first version holds,** and whether that's the admin too. → [Roadmap](roadmap.md#open)
- **Which Django:** the version to follow. Proposed: 6.1.4 now, 6.2 LTS in April 2027. → [What djugular is](what-djugular-is.md#open)
- **Why Blood:** what made it the choice. → [What djugular is](what-djugular-is.md#open)
- **How often to move to a new version of Blood.** → [Blood](blood.md#open)

## Packages

- **The order of [the packages](packages.md#first),** and which the first version has. Proposed: `.env` files, static files and CORS in the first. → [Packages](packages.md#open)
- **In the box, or beside it.** Proposed: in the box, except the CMS and payments. → [Packages](packages.md#open)

## APIs

- **Pre-decode route auth attributes:** whether `derive_views` can strip `@djugular.api.auth` / `@djugular.api.public` before calling `http.derive_api(s)`, or whether mount-level auth in `Urls` / `visitors` is the right boundary. → [APIs](parts/api.md#open)
- **`i64` in generated TypeScript:** `number` by default with opt-in `@intake.Schema(ts_type: .String)` vs `string` / `bigint` everywhere. → [APIs](parts/api.md#open)

## templatelet

- **`None` in the page:** print it, or nothing. → [templatelet](parts/templatelet.md#open)
- **Time zones:** whether dates can show in anything but UTC. → [templatelet](parts/templatelet.md#open)
- **When templates compile:** only while running, or also into the program. → [templatelet](parts/templatelet.md#open)
- **Extending the template you replace,** as people do to the admin's. Proposed: let a loader look past the templates already in use. → [templatelet](parts/templatelet.md#open)
- **An unloaded relation:** how a template value says it isn't loaded. → [templatelet](parts/templatelet.md#open)

## hemorm

- **`m2m_changed`:** how a layer could tell which rows a many-to-many change was about. → [hemorm](parts/hemorm.md#open)
- **A forgotten rule:** an app mounted without its row layer shows everything. → [hemorm](parts/hemorm.md#open)
- **What row layers cost** on a busy page. → [hemorm](parts/hemorm.md#open)
- **Asking Blood to make its SQLite pool public,** as its PostgreSQL one is. → [hemorm](parts/hemorm.md#open)
- **The compiler bug around blocks:** whether to report it to Blood. → [hemorm](parts/hemorm.md#open)
- **Lookup style:** typed columns, or closer to `title__contains`. Proposed: typed columns with Django's names. → [hemorm](parts/hemorm.md#open)
- **Lazy relations:** an error, or a query. Proposed: a query you ask for. → [hemorm](parts/hemorm.md#open)
- **Where the shared value type lives:** in templatelet, or a package of its own. → [hemorm](parts/hemorm.md#open)

## bloodbank

- **A full copy at every start,** or a way to tell that nothing changed. → [bloodbank](parts/bloodbank.md#open)
- **Amazon's own S3 and Cloudflare R2,** which nobody has tried it with. → [bloodbank](parts/bloodbank.md#open)
- **Which time zone `restore --at` should read,** once there's a `time_zone` setting. → [bloodbank](parts/bloodbank.md#open)

## bloodline

- **Reversing:** both ways, or only forward. Built both ways. → [bloodline](parts/bloodline.md#open)
- **What a migration file is:** Blood, SQL or data. Built as Blood. → [bloodline](parts/bloodline.md#open)
- **Listing the models:** by hand, or by a tool. Built by hand. → [bloodline](parts/bloodline.md#open)

## Mail

- **Letters outside ASCII before the `@`.** Proposed: wait until somebody asks. → [Mail](parts/mail.md#open)
- **Bounces:** whether djugular hears about them. Proposed: leave it to a package. → [Mail](parts/mail.md#open)
- **Pictures inside a message.** Proposed: wait until somebody asks. → [Mail](parts/mail.md#open)
- **Guessing who has an account by signing up.** → [Mail](parts/mail.md#open)

## The other parts

- **Expanding external bundles in `@derive(djugular.Serve)`:** `@derive(djugular.Serve)` currently expands only `djugular.Web` and `djugular.Workers`, so `visitors` functions mounting `djugular.auth` or `djugular.inertia` spell out their service lists individually. → [Views](parts/views.md#open)
- **Two sites in one program:** nothing notices if the settings and `visitors` disagree about which one it is. → [Views](parts/views.md#open)
- **Asking Blood for a default error status,** which could replace part of `djugular.Views`. → [Views](parts/views.md#open)
- **A form field its model doesn't have:** whether `check` reports it. → [intake](parts/intake.md#open)
- **Login pages as components.** Proposed: templates, and a guide to replacing them. → [Inertia](parts/inertia.md#open)
- **Every message for a field, through Inertia.** Proposed: only the first, until somebody needs more. → [Inertia](parts/inertia.md#open)
- **Formset errors through Inertia:** dj-inertiajs's names, once intake has formsets. → [Inertia](parts/inertia.md#open)
- **Uploads through Inertia,** which wait for multipart in Blood's `http`. → [Inertia](parts/inertia.md#open)
- **Names in TypeScript.** Proposed: the same as in Blood. → [Inertia](parts/inertia.md#open)
- **Formsets:** only for the admin, or for everyone. → [intake](parts/intake.md#open)
- **Many-to-many fields in a form:** the docs have no widget for one. → [intake](parts/intake.md#open)
- **An admin without functions:** whether it's enough, now that a rule can limit rows by who is asking. → [morgue](parts/morgue.md#open)
- **Global admin template self-extension:** `admin/base_site.html` and per-model overrides extend built-ins today; self-extending the same filename waits on templatelet. → [morgue](parts/morgue.md#open)
- **Daylight saving time for IANA time zones in drip:** `Settings.time_zone` uses fixed offsets today rather than full tzdb DST rules. → [drip](parts/drip.md#open)
- **Read-only `EXPLAIN` execution in `/__vitals/{id}`:** wiring on-demand read-only `EXPLAIN` (never `EXPLAIN ANALYZE`) for slow/N+1 queries (the unused `Options.explain_slow` field was removed until implemented). → [vitals](parts/vitals.md#open)
- **Streaming response scanning in Secret Guard:** whether SSE/NDJSON/WebSocket streams should stay opt-in (with chunk-overlap buffering and connection abort) or share the default guard. → [Environment and secrets](parts/env.md#open)
- **Connection pooling for `RespStore` and `Memcached`:** whether to add a bounded idle connection pool (and optional Sentinel/Cluster routing for `RespStore`) for high-throughput workloads. → [Caching](parts/cache.md#open)
- **Scheduled orphan/pending sweeper:** whether to ship a built-in `drip` sweep job for abandoned `pending/` direct uploads and crash-orphaned objects. → [Uploaded files and storage](parts/files.md#open)
- **Typed `File<P>` model column and `intake.Form` file fields:** whether to add a `hemorm.Column`-backed `djugular.files.File<P>` type and declarative `intake.Form` file fields alongside `check<P>`/`stage()`. → [Uploaded files and storage](parts/files.md#open)
- **Audit log and scheduled rollouts in tourniquet:** recording who toggled a flag and optional start/expiry timestamps on `FlagRule`. → [tourniquet](parts/tourniquet.md#open)
- **Explicit deny lists in tourniquet:** per-user or per-entity exclusions alongside allowlists. → [tourniquet](parts/tourniquet.md#open)
- **A command that fills a site with specimens.** → [specimens](parts/specimens.md#open)
- **OAuth token refresh and provider-side revocation:** automatic refresh and calling provider revocation endpoints on disconnect for `store_tokens(true)` accounts. → [Auth, social login and two-factor auth](parts/auth.md#open)
- **WebAuthn attestation statement verification:** verifying enterprise hardware attestation statements beyond `"none"` / self-attestation. → [Auth, social login and two-factor auth](parts/auth.md#open)
- **Raw TCP peer IP on `http.Request`:** Blood 0.0.21's `http.Request` does not expose peer socket addresses yet, so per-IP flood caps apply behind trusted proxies (`trust_proxy_headers: true`) or `Client.from_ip`. → [Auth, social login and two-factor auth](parts/auth.md#open)
- **Identity Provider & enterprise SSO (Pack #3, deferred):** OAuth2/OIDC Provider and SAML 2.0 SP are left open for later. → [Auth, social login and two-factor auth](parts/auth.md#open)
- **CLDR locale formatting in ribosome:** locale-aware number, currency, percentage, and timezone-aware date/time formatting tables (deferred from v1). → [ribosome](parts/ribosome.md#open)
- **URL-prefix routing and `hreflang` in ribosome:** optional `/es/...` language-prefixed routes alongside cookie + `Accept-Language` negotiation. → [ribosome](parts/ribosome.md#open)

## Deployment

- **Cloudflare Workers async binding bridge (Pass 3):** JSPI in a deployed `workerd` Worker vs per-request isolate locking and D1 transaction semantics. → [Deployment](parts/deploy.md#open)
- **Password hashing on edge Wasm isolates (Pass 3):** WebCrypto PBKDF2 fallback / host-delegated hashing vs requiring passkeys/magic-links/OAuth or Cloudflare Containers for Argon2id password auth. → [Deployment](parts/deploy.md#open)

## Un-adopted placeholder names

- **`seance`**, **`quarantine`**, **`oracle`** (or `djugular.ai`), and **`bloodstream`**: brainstormed placeholder names for deterministic replay/simulation testing, compile-time tenant isolation, structured LLM primitives, and LTX SQLite read replicas; none adopted yet. → [Roadmap](roadmap.md#pie-in-the-sky--agent-first)
