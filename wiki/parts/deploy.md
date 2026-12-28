# Deployment

Deployment is **#1 on the v2 horizon** ([source](../sources/2026-12-28-josh-deploy-horizon.md)). Josh wants to solve one of Django's biggest real-world pain points by combining a [`django-simple-deploy`](https://django-simple-deploy.readthedocs.io/)-style plugin architecture with first-class support across traditional servers, containers, native serverless, and Cloudflare-style edge platforms.

## In the framework today

Several pieces that production deployment relies on are already built:

- **Single-binary compilation:** Blood compiles a djugular project to one native binary (no virtualenv, no Python runtime, no WSGI/ASGI server mismatch, and `djugular.Workers` handles concurrent requests in-process).
- **Pre-flight & security checks:** `blood run -- check --deploy` audits `debug`, `secret_key`, `allowed_hosts`, `https`, `ssl_redirect`, `hsts_seconds`, `csp`, `djugular.auth.check()`, `djugular.drip.check()`, `djugular.tourniquet.check()`, and `djugular.ribosome.check()`.
- **Typed environment & secrets:** `@derive(djugular.Env)`, Varlock `@env-spec` `.env.schema`, `djugular.Secret`, and runtime Secret Guard ([Environment and secrets](env.md)).
- **Static assets, storage, backups, and workers:** `collectstatic` with hashed filenames + Vite manifests ([Inertia](inertia.md)), shared `djugular.storage` S3/R2/local buckets ([Uploaded files and storage](files.md)), `djugular.cache.CloudflareKv` / `RespStore` / `Memcached` ([Caching](cache.md)), Litestream-compatible SQLite backups ([bloodbank](bloodbank.md)), and `runworker` ([drip](drip.md)).
- **Algebraic I/O boundaries:** Every side effect (`hemorm.Db`, `djugular.cache.Cache`, `djugular.storage.ObjectStore`, `templatelet.Templates`, `djugular.ribosome.Catalog`, `djugular.drip.Queue`, `djugular.Website`) is already a swappable Blood service, which makes targeting serverless and edge runtimes structurally feasible rather than a bolt-on hack.

## Direction

From [Josh's remarks](../sources/2026-12-28-josh-deploy-horizon.md):

- **Follow `django-simple-deploy`'s plugin model:** Eric Matthes's `django-simple-deploy` pivoted from monolithic platform scripts into a core inspection/automation CLI plus clean platform plugins (`dsd-*`). djugular should adopt the same separation from day one: a core `djugular.deploy` engine that understands the project, paired with small, testable platform plugins.
- **Close Django's serverless and edge gap:** Django runs poorly on Cloudflare-style edge platforms (Python cold starts, WSGI impedance, filesystem/thread assumptions, external DB connection pools). Because djugular compiles to native binaries and `wasm32`, and isolates every I/O surface behind services, it can target both boring Linux boxes and edge platforms cleanly.

## Shared runtime primitives (proposed)

Before or alongside the deployment CLI, four framework-level primitives benefit every target tier:

1. **Built-in `/healthz` and `/readyz`:** Liveness and readiness probes (readiness pings `hemorm.Db` and optional cache/queue health) that bypass `allowed_hosts`, `ssl_redirect`, auth, and CSRF so load balancers, Fly.io, Cloud Run, Kamal, and Caddy work with zero boilerplate.
2. **All-in-one process mode (`runserver --with-worker`):** Runs the HTTP server, `drip` worker, and `bloodbank` continuous backup stream in one supervised binary with graceful `SIGTERM` drain — ideal for single-box VPS and single-container deploys without needing a separate Procfile or supervisor daemon.
3. **Zero-downtime SQLite restore (`bloodbank transfusion --if-missing`):** Restores the latest snapshot + WAL from S3/R2 on cold boot only when the local SQLite file is absent, making ephemeral-disk or replacement-VM deploys automatic.
4. **Embedded assets & HTTP/host DB drivers:**
   - Optional build-time embedding of templates, hashed static manifests, and compiled `.mo` catalogs so serverless/edge bundles need no runtime filesystem.
   - HTTP/host-bridged `hemorm.Db` layers for serverless databases (Cloudflare D1, Turso/libSQL HTTP, Neon serverless HTTP) alongside native SQLite and PostgreSQL.
   - A minimal `djugular.EdgeHost` bundle providing only `Clock` and `Random` (no `std.sys.Fs`, `Net`, or `Process`).

## Plugin architecture (proposed)

Modeled on `django-simple-deploy`'s plugin pivot:

- **Core engine (`djugular.deploy`):**
  - **Project inspection:** Reads `Settings`, `@derive(djugular.Env)` / `.env.schema` (to know every required secret and public var), configured apps (`drip`, `bloodbank`, `ribosome`, `vite`, `storage`, `cache`), and `hemorm` backend.
  - **Safety gates:** Verifies clean git working tree (or `--allow-dirty`), runs `blood run -- check --deploy`, supports `--dry-run` (showing exact file diffs and commands before touching anything), and writes idempotent, re-runnable config files plus a deploy log.
  - **Two modes (as in `django-simple-deploy`):** Config-only (generate files and print exact next steps so the user stays in control) vs `--automate-all` (create app/volumes/secrets via the provider's CLI and deploy).
- **`Platform` plugin contract:** Each target implements a small Blood service/struct contract (`name`, `tier`, `validate(project)`, `plan(project) -> DeployPlan`, `apply(plan)`, `verify(project)`), allowing first-party plugins in the repo and third-party community plugins without touching core.

## Four deployment tiers (proposed)

| Tier | Targets | Artifact & runtime | Fit for djugular |
|---|---|---|---|
| **1. Single-box VPS** | Ubuntu/Debian, Hetzner, DigitalOcean, Linode | Cross-compiled Linux binary + `systemd` unit + `Caddyfile` (auto-HTTPS) + SQLite + `bloodbank` + `--with-worker` | Dead simple, sub-second restarts, zero container overhead. |
| **2. Containers & Micro-VMs** | Docker/OCI, Fly.io, Kamal, Railway, Render, **Cloudflare Containers** | Minimal scratch/distroless multi-stage image + `fly.toml` / `config/deploy.yml` / `wrangler.jsonc` | Full Linux runtime: native SQLite/Postgres, WebSockets (`pulse`), SSE, `drip`, and `bloodbank` all work out of the box. Cloudflare Containers gives Cloudflare edge routing with zero Wasm restrictions. |
| **3. Native Serverless** | AWS Lambda (custom runtime `bootstrap`), Google Cloud Run | Native Linux binary (Lambda custom runtime adapter translating API Gateway / Function URL JSON events into `http.Request`) | Millisecond cold starts (no Python/JVM), scale-to-zero, native Postgres/HTTP DB, S3/R2 storage, full Argon2id CPU support. |
| **4. Edge Wasm Isolates** | **Cloudflare Workers**, Fastly Compute | `wasm32-unknown-unknown` cdylib + generated thin JS shim + `wrangler.jsonc` bridging `fetch`/`scheduled`/`queue` to D1, Workers KV, R2, Queues, and Static Assets | Sub-millisecond cold starts globally; requires host-bridged `EdgeHost`, embedded assets, and an async binding strategy (see probe below). |

## Blood 0.0.21 `wasm32` feasibility probe

To verify Tier 4 empirically before designing around it, we ran three `--target wasm32-unknown-unknown --emit ir` builds against Blood 0.0.21 and analyzed the generated LLVM IR call graphs ([source](../sources/2026-12-28-josh-deploy-horizon.md#empirical-blood-0021-wasm32-unknown-unknown-probe)):

- **Every package compiles cleanly to `wasm32-unknown-unknown`:** `templatelet`, `hemorm`, `intake`, `bloodline`, `djugular`, and Blood's `http` all lower to `wasm32-unknown-unknown` LLVM IR (`-O3 -msimd128 -mbulk-memory -ffunction-sections -fdata-sections`) with zero Blood compiler errors and zero C `native-src` dependencies.
- **`templatelet` is 100% self-contained Wasm:** Compiling `templatelet.render` to `wasm32-unknown-unknown` produces **zero** unresolved external imports (`unresolved: []`, 1,144 reachable functions).
- **Swapping `hemorm.Db` strips SQLite completely:** Replacing `hemorm.Memory` with a custom `EdgeDb` layer cuts reachable functions by **64%** (11,356 → 4,063) and drops `sqlite` references from 4,296 → **0**.
- **Only `djugular.Host` pulls in POSIX FS:** The 6 POSIX syscalls (`open`, `close`, `fstat`, `fstatat`, `lstat`, `pread`) reachable in `dj_edge` come solely from `djugular.Host` bundling `std.sys.Fs`. A dedicated `djugular.EdgeHost` only needs host-provided `Clock` (JS `Date.now()`) and `Random` (JS `crypto.getRandomValues()`).
- **Two real Tier 4 constraints to design around:**
  1. **Sync Blood FFI vs async JS bindings:** Cloudflare Workers' `D1`, `KV`, `R2`, and `fetch` return JS Promises, whereas Blood's `extern service` imports are synchronous C-ABI calls. Bridging them in Wasm requires either **JSPI** (WebAssembly JavaScript Promise Integration), **Asyncify**, or an explicit **request/effect trampoline** between the `.wasm` module and the JS shim. (Tier 2 **Cloudflare Containers** avoids this completely while still deploying via `wrangler`.)
  2. **Workers CPU budget vs Argon2id:** Cloudflare Workers Free (10 ms CPU) and Paid (up to 30 s, typically budgeted tight) make heavy Argon2id password hashing expensive inside an isolate — making djugular's built-in **passkeys (WebAuthn)**, **social OAuth/OIDC**, and **email magic links/OTP** a natural fit for edge Workers, with PBKDF2/WebCrypto or Cloudflare Containers for password-heavy apps.
  3. **Linker prerequisite:** Producing a linked `.wasm` cdylib (`--emit cdylib`) requires `wasm-ld` (`brew install lld` or `BLOOD_WASM_LD`).

## Open

- **Package name:** keep plain `djugular.deploy` (matching security/clarity conventions), or adopt a themed name.
- **First-party plugin lineup:** which targets ship in the first pass of `djugular.deploy` (proposed: VPS `systemd`+Caddy, Docker/Fly.io/Kamal, Cloudflare Containers, and AWS Lambda/Cloud Run first, with Cloudflare Workers Wasm right behind once the async bridge is prototyped).
- **Cloudflare Workers async binding bridge:** JSPI (once supported in `workerd`) vs Binaryen Asyncify vs a pure-Blood request/effect trampoline for `D1`/`KV`/`R2`/`fetch`.
- **Password hashing on edge Wasm isolates:** WebCrypto PBKDF2 fallback / host-delegated hashing vs requiring passkeys/magic-links/OAuth or Cloudflare Containers for Argon2id password auth.
