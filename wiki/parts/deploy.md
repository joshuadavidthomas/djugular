# Deployment

Deployment is **#1 on the v2 horizon** ([source](../sources/2026-12-28-josh-deploy-horizon.md)). Josh wants to solve one of Django's biggest real-world pain points by combining a [`django-simple-deploy`](https://django-simple-deploy.readthedocs.io/)-style plugin architecture with first-class support across traditional servers, containers, native serverless, and Cloudflare-style edge platforms.

## In the framework today

**All three passes of `djugular.deploy` (Tiers 1–4) are built** ([docs/deploy.md](../../docs/deploy.md), [A/B test synthesis](../sources/2026-12-28-josh-deploy-ab.md)):

- **Pre-boot `djugular.deploy` engine:** `Manifest` (plain Blood data with `location`, `DbTopology`, `AssetMode`, `env_schema`, `options`), `djugular.deploy.manage(manifest)` running before `read_env()` and before opening a database (`deploy list`, `doctor`, `init`, `diff`, `env push`, `up`, `verify`, `embed`), `check_manifest(manifest)` drift checker, 3-way SHA-256 managed-file reconciliation (`.djugular/deploy.state.json`) with path-traversal protection and `--overwrite-modified`, stdin-only secret delivery via `std.sys.spawn_stdin` (`SecretStdin.RawValue` / `.KeyValue`), redacted `.djugular/deploy.log`, and pure in-memory testing (`dry_run`, `reconcile_files`, `run_plan_in_memory`).
- **Stacked `djugular.deploy.Platforms` plugin service (`default Builtins` on `djugular.Host`):** pure `probe -> plan` contract where third-party plugins are Blood layers wrapping `Platforms` with typed config arguments. Ships with **eight** built-in adapters across all four tiers: **`vps`**, **`docker`**, **`fly`**, **`kamal`**, **`cloudflare-containers`**, **`lambda`**, **`cloud-run`**, and **`cloudflare-workers`** (Tier `EdgeWasm`, **verified live on Cloudflare Workers** via `cf deploy --prebuilt`: generates `worker/worker.config.json` Build Output v0 config with D1/KV/R2/secret bindings, full JSPI `worker/index.mjs` shim, and `deploy/build-wasm.sh` staging `.cloudflare/output/v0/`; refuses native SQLite, raw TCP Postgres, in-process `drip`, and disk assets; warns on Workers Free Argon2id CPU budgets and D1 non-interactive transactions).
- **AWS Lambda custom runtime (`djugular.lambda`):** `djugular.lambda.serve()` (`AWS_LAMBDA_RUNTIME_API` loop reusing a compiled `http.Router` across warm invocations), offline `djugular.lambda.handle_event(json)` (API Gateway HTTP API v2 and Function URLs, stage prefix stripping, repeated query parameters, incoming `cookies` array, outgoing multi-value `Set-Cookie` array, lossless `isBase64Encoded` binary bodies, `HEAD` empty bodies), and `djugular.lambda.load_ssm_env()` + `SsmEnv` (fetching `<NAME>_SSM_PARAMETER` decrypted values via the local AWS Parameters and Secrets Lambda Extension at `127.0.0.1:2773` with automatic SigV4 AWS SSM `GetParameters` fallback chunked by 10, failing closed on `InvalidParameters`).
- **Cloudflare Workers Wasm runtime (`djugular.edge`) — verified live on Cloudflare Workers:** swappable `Bindings` service + offline `MemoryBindings` + live `WasmHost` / `WasmBindings` (zero `std.Unsafe`, safe two-step length+read slice ABI), zero-POSIX runtime layers (`Clock`, `Random`, `Console`, `Env` paired with `std.sys.MemFs()`), `D1(binding)` (`sql.Db` `Dialect.Sqlite` + `hemorm.Sql`, real `meta.changes` counts, lossless `BLOB` round-trip, failing closed on interactive transactions), `Kv(binding)` (`djugular.cache.Cache` without atomic `Counters`), `R2(binding)` / `R2Public` (`djugular.storage.ObjectStore`), and `dispatch_wasm(req)` / `handle_fetch(req_json)`. Verified end to end on production `workerd` (`compatibilityDate: "2026-12-01"`, 812 KiB gzipped full-stack Wasm, 9 ms Worker startup, 0 POSIX/WASI/SQLite imports, live D1/KV/R2/secrets/templates/`/readyz`/concurrent requests via JSPI `WebAssembly.Suspending` + `WebAssembly.promising`). Uses a small sibling Wasm export package for `ld_flags: ["--allow-undefined", "--export-memory"]` so native `blood run`/`blood test` keep working.
- **Build-time asset embedding (`deploy embed`) & runtime static serving:** `djugular.deploy.render_embedded_module` and `blood run -- deploy embed` emit deterministic, Blood-escaped modules bundling templates, static file bytes, and `.po` catalogs; `Settings.embedded_static` serves bundled static files directly from memory via `static.blood` (hashing, CSS URL rewriting, gzip/zstd, `ETag`/`304`, `HEAD`, zero disk files).
- **Serverless HTTP SQL drivers (`djugular.hemorm`):** `djugular.hemorm.Turso(url, auth_token)` (libSQL Hrana HTTP v2 `/v2/pipeline` with interactive baton transactions) and `djugular.hemorm.NeonHttp(conn_url)` / `NeonHttpAt(endpoint, conn_url)` (Neon serverless Postgres `/sql` with SQLSTATE error mapping and fail-closed interactive transactions), tested offline against scripted HTTP stubs.
- **Hardened runtime primitives:** exact-match `/healthz` and `/readyz` (`Settings.health: HealthOptions`) backed by composable `djugular.health.Readiness` (`default Healthy`, caching, `SIGTERM` drain `503`, generic public bodies), pre-open fail-closed `djugular.bloodbank.restore_if_missing` & `transfusion --if-missing`, and supervised single-binary `runserver --with-worker`.
- **Supporting production pieces already in place:** single-binary compilation, `blood run -- check --deploy`, `@derive(djugular.Env)` + Secret Guard ([Environment and secrets](env.md)), `collectstatic` + Vite manifests ([Inertia](inertia.md)), `djugular.storage` S3/R2 ([Uploaded files and storage](files.md)), `djugular.cache.CloudflareKv` / `RespStore` ([Caching](cache.md)), and `bloodbank` ([bloodbank](bloodbank.md)).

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

- **Password hashing on edge Wasm isolates (Pass 3):** WebCrypto PBKDF2 fallback / host-delegated hashing vs requiring passkeys/magic-links/OAuth or Cloudflare Containers for Argon2id password auth.
