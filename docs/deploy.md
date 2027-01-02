# Deployment

Camp Redwater runs on one computer in the office, and the office floods. `djugular.deploy` writes the configuration to run your site somewhere else, and runs the commands that put it there.

It works like [`django-simple-deploy`](https://django-simple-deploy.readthedocs.io/)'s plugins. Each target (`vps`, `docker`, `fly`, `kamal`, `cloudflare-containers`, `lambda`, `cloud-run`, `cloudflare-workers`, or a layer of your own) looks at your project without changing anything, and returns a `DeployPlan`. One engine carries out every plan: it checks git, writes files without overwriting your edits, sends secrets on stdin, keeps them out of the log, and checks that the site came up.

> [!WARNING]
> **Cloudflare Workers (`cloudflare-workers`) and Docker (`docker`) are verified end to end** — Cloudflare Workers on live Cloudflare (D1, KV, R2, secrets, templates, and `/readyz`), and Docker on real Linux containers (`debian:trixie-slim` build, `migrate`, `runserver`, `/healthz`, `/readyz`, Docker `HEALTHCHECK`, static assets, and graceful `SIGTERM` shutdown). The other six built-in targets write configuration and run their provider's command-line tools, and their plans are tested offline, but have not been tried end to end in a live cloud yet. Read what `deploy init` writes, and what `deploy up --dry-run` would do, before you point them at production. See [current limitations](#current-limitations).

`djugular.deploy`, [`djugular.lambda`](#aws-lambda-djugularlambda), [`djugular.edge`](#cloudflare-workers-djugularedge) and [`djugular.bloodbank`](bloodbank.md) are packages of their own, next to `djugular`. Add the ones your site uses to `deps` in its `package.blood`, such as `Dep { name: "djugular.deploy", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }`.

## Describe your deployment

A `djugular.deploy.Manifest` says how your site runs, as plain Blood data. `djugular.deploy.manage(manifest)` goes in `main`, next to `djugular.env.manage<E>()`:

```blood
@derive(djugular.env.Env)
pub struct CampEnv {
    @djugular.env.Env(min_length: 32)
    pub secret_key: djugular.env.Secret
    @djugular.env.Env(kind: .Host)
    pub domain: str = "camp.example.com"
}

pub fn camp_manifest() -> djugular.deploy.Manifest {
    djugular.deploy.Manifest {
        app: "camp-redwater"
        domain: .Some("camp.example.com")
        location: .Some("iad")
        db: .Sqlite { path: "/data/camp.db", backups: true }
        with_worker: true
        env_schema: .Some(CampEnv.schema())
    }
}
```

Call both before you read production secrets or open SQLite, so `deploy list`, `doctor`, `init` and `diff` work on a laptop without production credentials. Once `Config` is provided, `djugular.deploy.check_manifest(manifest)` checks that the `Manifest` and your `Settings` agree. List `djugular.deploy.Platforms` in `main`'s `needs`. Unless you provide [your own](#write-a-platform-plugin), it's `djugular.deploy.Builtins`, the targets below:

```blood
pub fn deploy_main() needs { djugular.Host, djugular.Workers, djugular.deploy.Platforms, tls.Tls } fails { djugular.Error, djugular.env.Error } {
    let manifest = camp_manifest()
    if djugular.env.manage<CampEnv>()? { return }
    if djugular.deploy.manage(manifest)? { return }
}
```

### What a manifest has

| Field | Default | Meaning |
|---|---|---|
| `app` | required | Short slug for containers, systemd units, and provider apps (e.g. `"camp-redwater"`). |
| `package_dir` | `"."` | The Blood package's folder, if the site is one package in a workspace, such as `"src/camp"`. |
| `entry` | `"main"` | What `blood build` compiles: `"main"` builds `package_dir`'s `main`; set a qualified function such as `"camp.lambda_main"` (or a `.blood` file) to build another entry. A bare name like `"lambda_main"` is refused, since the namespace is unknown. |
| `domain` | `.None` | Public hostname (overridable via `--domain`). |
| `location` | `.None` | Provider region or datacenter code, e.g. `"iad"`, `"ord"`, `"nbg1"` (overridable via `--location`). |
| `port` | `8080` | Internal HTTP port the binary listens on in production. |
| `db` | `.Sqlite { path: "/data/app.db", backups: true }` | Database topology: `.Sqlite { path, backups }`, `.Postgres`, `.D1 { binding }`, `.Turso` (`djugular.hemorm.Turso`), or `.NeonHttp` (`djugular.hemorm.NeonHttp`). Container targets keep SQLite on a `/data` volume and refuse a relative path; open the same path in `main`. |
| `assets` | `.Disk` | Static/template delivery: `.Disk`, `.Embedded`, or `.Cdn`. |
| `with_worker` | `false` | Run the `drip` background worker (via `runserver --with-worker` or a separate worker process). |
| `with_vite` | `false` | Build Vite/Inertia frontend assets with `npx vite build` in a Node stage of the `Dockerfile` and copy the output (`--set vite_out_dir=...`, default `static/build`) into the image. Commit what `blood run -- typescript` generates; the image doesn't regenerate it. |
| `with_ribosome` | `false` | Run the built binary's `compilemessages` while building the image (`main` has to call [`djugular.ribosome.manage()`](ribosome.md#set-it-up)). |
| `health_live_path` | `"/healthz"` | Exact liveness probe path. |
| `health_ready_path` | `"/readyz"` | Exact readiness probe path. |
| `env_schema` | `.None` | `.Some(MyEnv.schema())`, so targets know every secret and public variable the site needs without reading their values. |
| `options` | `[]` | Plugin-specific `(key, value)` pairs (also settable on the CLI via `--set key=value`), such as `vite_out_dir`, `upload_dirs` (`vps`), `ssh_user`, `registry_user`, `gcp_project`, or `arch` (`lambda`). |

## Commands

```sh
blood run -- deploy list
blood run -- deploy doctor fly
blood run -- deploy init fly --dry-run
blood run -- deploy init fly
blood run -- deploy diff fly
blood run -- deploy env push fly --env-file .env.prod
blood run -- deploy up fly --dry-run
blood run -- deploy up fly
blood run -- deploy verify fly
blood run -- deploy embed --templates templates --out embedded_assets.blood
```

| Command | What it does |
|---|---|
| `deploy list [--json]` | Lists every registered platform (built-ins plus custom layers) with its tier and summary. |
| `deploy doctor <target> [--json]` | Runs read-only probes (git state, local CLIs such as `docker`/`flyctl`/`cf`, `Manifest` compatibility) and reports pass/warn/fail checks without modifying anything. Each missing CLI gets an install hint (`[HINT]`, or `hints` in `--json`). |
| `deploy init <target>` | Writes or updates the target's config files (`Dockerfile`, `fly.toml`, systemd unit, `Caddyfile`, `worker/worker.config.json`) and prints `next_steps`. Makes no provider calls. |
| `deploy diff <target>` | Shows unified diffs between what `init` would write and what is on disk. |
| `deploy env push <target> [--env-file .env.prod]` | Pushes `required_secrets` straight to the target's secret store over stdin (never in CLI arguments and never logged). Targets without a remote store fail with what to do instead: `docker` reads `.env`, and `kamal` reads `.kamal/secrets`. It also fails when `env_schema` declares no secrets. |
| `deploy up <target>` | Runs `init`, executes build, secret push, migrate, and deploy steps in order, writes redacted output to `.djugular/deploy.log`, and verifies `/readyz`. |
| `deploy verify <target> [--url https://...]` | Checks the live readiness endpoint, retrying for up to 30 seconds while the service comes up. Plain `http://` is accepted only for loopback hosts (`127.0.0.1`, `localhost`, `[::1]`); anything else must be `https://`. |
| `deploy embed [--templates dir] [--static dir] [--locale dir] [--out path] [--namespace ns]` | Packs templates, static bytes, and `.po` catalogs into one Blood module for diskless images and serverless bundles. |

### Your edits are kept

`.djugular/deploy.state.json` keeps the SHA-256 of every file the engine writes. Nothing is added to the files themselves, so strict JSON and TOML work the same as anything else. On each later `init` or `up`, it compares what's on disk with what it would write and what it wrote last time:

1. Not on disk: it writes the file.
2. The same as what it would write: it leaves it alone.
3. The same as what it wrote last time: it updates it.
4. Different from both: it stops with a conflict, so your edits are never overwritten, unless you pass `--overwrite-modified`.

A path with `..` or a backslash, or one that starts at `/`, is refused. File modes are reconciled too: an executable such as `deploy/build-wasm.sh` is set back to `0755` on every run if its mode drifted, even when its content didn't change, and a failing `chmod` stops the deploy. Keep `.djugular/` in `.gitignore` so deploy logs and local state stay out of git.

## Built-in platforms

| Target | Tier | What `init` generates |
|---|---|---|
| `vps` | `Vps` | `deploy/<app>.service` (systemd unit with `runserver 127.0.0.1:<port> [--with-worker]` and `EnvironmentFile=-/etc/<app>.env`, so a VPS without secrets still starts), `deploy/Caddyfile` (auto-HTTPS reverse proxy), `deploy/Dockerfile.build`. `up` uploads the binary plus whichever of `templates/`, `static/`, `staticfiles/`, and `locale/` exist under `package_dir` (override with `--set upload_dirs=a,b`), pushes secrets to `/etc/<app>.env`, then runs `migrate` from `/srv/<app>` with that file read line by line like systemd does (never sourced as shell, so `$`, `;`, and `&` stay literal), restarts the service, and verifies |
| `docker` | `Container` | Multi-stage Linux `Dockerfile`, `.dockerignore`, `docker-compose.yml` (with `/readyz` healthcheck and persistent volume for SQLite). `up` runs `docker compose build`, migrates in a one-off container, starts the stack with `docker compose up -d`, and verifies `http://127.0.0.1:<port>/readyz` |
| `fly` | `Container` | `Dockerfile`, `.dockerignore`, `fly.toml` (`/readyz` HTTP check, `fly secrets import` stdin secret push). With PostgreSQL, `release_command` runs `migrate`. With SQLite, the volume is mounted and the `app` process runs `migrate` before `runserver`, because Fly's release Machine has no volumes |
| `kamal` | `Container` | `Dockerfile`, `.dockerignore`, `config/deploy.yml` (proxy `/readyz` healthcheck, persistent volume), `.kamal/secrets` template |
| `cloudflare-containers` | `Container` | `Dockerfile`, `.dockerignore`, `wrangler.jsonc`, `worker/index.ts` Container router (native Linux binary on Cloudflare's network with no Wasm limits). Worker secrets aren't visible inside the container, so the generated `AppContainer` forwards each `env_schema` secret through `envVars` |
| `lambda` | `Serverless` | `deploy/Dockerfile.lambda` (compiles `bootstrap` for `provided.al2023`, built with `--platform linux/arm64` or `linux/amd64` to match `--set arch=arm64\|x86_64`), `template.yaml` (AWS SAM Function URL / HTTP API v2), `aws ssm put-parameter --value file:///dev/stdin` secret push. See [Lambda secrets](#aws-lambda-djugularlambda) |
| `cloud-run` | `Serverless` | `Dockerfile`, `.dockerignore`, `service.yaml` (Knative/Cloud Run service with a `/readyz` startup probe and a `/healthz` liveness probe, so a database blip doesn't restart a running container), `gcloud secrets versions add --data-file=-` stdin secret push |
| `cloudflare-workers` | `EdgeWasm` | `worker/worker.config.json` (Cloudflare Build Output v0 config with D1/KV/R2/secret bindings), `worker/index.mjs` (complete JSPI shim bridging `env`, D1, KV, R2, and `fetch`), `deploy/build-wasm.sh` (`--target wasm32-unknown-unknown --emit cdylib` + `.cloudflare/output/v0/` staging), `cf deploy --prebuilt` deploy step, and `npx wrangler secret put` stdin secret push (or `cf deploy --prebuilt --secrets-file .env.prod`) |

The generated `Dockerfile` ends with the runnable `runtime` stage, so a plain `docker build .` (Docker, Compose, Fly, Kamal, Cloud Run, Cloudflare Containers) builds the container image; its `export` stage holds only the binary, for `docker build --target export` (as `vps` uses). The runtime image creates `/data` (and the SQLite directory) owned by the unprivileged `app` user, so a mounted volume is writable.

The image doesn't run `collectstatic`: djugular hashes and serves `static_dirs` itself at boot. With `with_ribosome`, the builder runs the built binary's `compilemessages`, giving every required `env_schema` variable without a default a placeholder that passes its checks (never a real secret, and never in the runtime image), so a `djugular.env.read` in `main` doesn't fail during `docker build`. If `main` connects to PostgreSQL before `manage()`, that build step needs a reachable database.

Targets reject incompatible topologies during `doctor` and `init`. For example, `vps` requires `--domain`, `lambda` refuses native `.Sqlite` and in-process `with_worker: true`, `cloudflare-workers` refuses `.Sqlite`, `with_worker: true`, and `assets: .Disk`, and `cloudflare-containers` and `cloud-run` warn when SQLite is configured without `bloodbank` backups.

## Current limitations

- **Only `cloudflare-workers` and `docker` have been verified live so far.** The other six targets (`vps`, `fly`, `kamal`, `cloudflare-containers`, `lambda`, `cloud-run`) are tested offline only; expect to adjust generated files on first deploy.
- **Fly with SQLite** migrates in the `app` process at boot, not in `release_command` (Fly's release Machine doesn't mount volumes).
- **Cloudflare Containers** only see Worker secrets that `worker/index.ts` forwards through `envVars`; secrets you add outside `env_schema` need adding there too.
- **Cloudflare Workers** run in a Wasm isolate with no interactive SQL transactions on D1 (`begin`/`commit`/`rollback` fail closed), no bulk `Cache.clear()` on Workers KV (and a 60-second minimum TTL), and tight CPU budgets for Argon2id password hashing on Workers Free.
- **Serverless HTTP SQL drivers:** `djugular.hemorm.Turso(url, auth_token)` speaks libSQL Hrana HTTP v2 (`/v2/pipeline`, including interactive baton transactions) and `djugular.hemorm.NeonHttp(conn_url)` speaks Neon's serverless Postgres `/sql` endpoint (interactive `begin`/`commit`/`rollback` fail closed with `sql.Error.Transaction` because `/sql` is single-request HTTP). Both are tested offline against scripted HTTP stubs.

## Health checks

`@derive(djugular.Serve)` answers `/healthz` (is it running?) and `/readyz` (can it take visitors?) before `allowed_hosts`, `ssl_redirect`, upload limits, CSRF and logins. Only the exact path counts, so `/healthz-extra` goes through everything as usual.

Configure paths and caching in `Settings.health`:

```blood
fn camp_health_options() -> djugular.HealthOptions {
    djugular.HealthOptions {
        enabled: true
        live_path: "/healthz"
        ready_path: "/readyz"
        check_db: true
        cache_ms: 2000
    }
}
```

`GET /healthz` runs no database queries and answers `200 OK` with `{"status":"ok"}` and `Cache-Control: no-store`.

`GET /readyz` answers `503 Service Unavailable` at once while the server is shutting down after a `SIGTERM`. Otherwise it asks the database (with `check_db: true`) and the `djugular.health.Readiness` service, and keeps the answer for `cache_ms` (2 seconds unless you say), so anybody calling it can't flood the database. The body is only ever `{"status":"ok"}` or `{"status":"unavailable"}`. What went wrong goes to `Coroner`, not to whoever asked.

To check more, such as how far behind [drip](drip.md) is, or whether the cache or storage answers, wrap `djugular.health.Readiness`. `djugular.Host` and `djugular.Web` come with `djugular.health.Healthy`, which has nothing to add:

```blood
pub layer CacheReadiness: djugular.health.Readiness needs { djugular.health.Readiness, djugular.cache.Cache } {
    fn check() -> Result<(), str> {
        djugular.health.Readiness.check()?
        let _ = djugular.cache.get<str>("__readyz__") catch { _ => return .Err("cache unavailable") }
        .Ok(())
    }
}
```

## Run everything in one process

On a VPS or in one container, `runserver --with-worker` serves the site, runs [drip](drip.md)'s jobs and sends [capillary](capillary.md)'s mail, along with whatever `main` gives it as a `djugular.Background`, such as [`djugular.bloodbank.Copying`](bloodbank.md) copying SQLite. The workers are [`djugular.drip.Alongside(djugular.drip.worker_options())`](drip.md#run-them), a `djugular.Background` too: put `Copying` before it in `main`, so it copies what the last jobs wrote.

```sh
blood run -- runserver 0.0.0.0:8080 --with-worker
blood run -- runserver 0.0.0.0:8080 --with-worker --queues default,mail --worker-concurrency 4
```

On `SIGINT` or `SIGTERM`, djugular shuts down in order:

1. Flips `/readyz` to `503` while still accepting connections for a short readiness window (300 ms), so a load balancer's probe sees the `503` instead of a refused connection. Then it stops accepting new HTTP connections and drains in-flight requests.
2. Signals `capillary` mail loops to stop, then `djugular.Background`: `Alongside` stops its `drip` workers and waits for active jobs to finish.
3. Then the `djugular.Background` beneath it stops, so `bloodbank` copies the final WAL changes written by draining jobs before the process exits.

## Restore SQLite before it opens

Restore before you open SQLite: `sql.sqlite.Open` makes an empty file before the `provide` body runs. Place `djugular.bloodbank.Backups(path, opts)` before `sql.sqlite.Open` (with `djugular.bloodbank.Copying` after it), or call `djugular.bloodbank.restore_if_missing(path, opts)` before `provide`:

```blood
pub fn restore_before_open(db_path: str, bucket: djugular.storage.Bucket) needs { djugular.Host, djugular.Workers, tls.Tls } fails { djugular.Error } {
    let _ = djugular.bloodbank.restore_if_missing(db_path, .{ to: .S3(bucket.clone()) })?
}
```

`restore_if_missing` restores into a temporary file of its own beside `db_path`, fsyncs, and links it into place, which never writes over a file that appeared meanwhile. If a copy in the middle of the backups is missing, it fails rather than restore the older part before the gap. It refuses to boot if `db_path` already exists as a blank database while real backups exist in the bucket (catching accidental `Open`-before-restore ordering), and it fails closed on network, auth, or corrupt-backup errors so a bucket outage can never boot an empty database and overwrite good backups.

For standalone CLI restores in entrypoint scripts, `transfusion` accepts `--if-missing`, which does nothing if the file is there already (also with `--at`):

```sh
blood run -- transfusion /data/camp.db --if-missing
```

## AWS Lambda (`djugular.lambda`)

For Lambda, build an entry point into a binary named `bootstrap`, and call `djugular.lambda.serve()` instead of `runserver`:

```blood
pub fn lambda_main() needs { djugular.Host, djugular.Workers, djugular.Website, tls.Tls } fails { djugular.Error } {
    djugular.lambda.serve()?
}
```

`djugular.lambda.serve()` reads `AWS_LAMBDA_RUNTIME_API`, polls `/2018-06-01/runtime/invocation/next`, translates each API Gateway HTTP API v2 or Lambda Function URL JSON event into a `djugular.Website` request, and posts the response to `/invocation/{id}/response` (or `/invocation/{id}/error` on failure).

It preserves `rawPath` and `rawQueryString` (including repeated query parameters), strips non-`$default` API Gateway stage prefixes, joins incoming `cookies` into `Cookie`, splits outgoing `Set-Cookie` headers back into the Lambda `cookies` array, and base64-decodes/encodes binary request and response bodies (`image/*`, `application/octet-stream`, `font/*`, `application/pdf`, `application/zip`, gzip, brotli). In tests, call `djugular.lambda.handle_event(event_json)` directly inside `provide { ... }` with no AWS credentials or network calls.

`lambda` refuses native SQLite and in-process `drip` workers. Use PostgreSQL and run migrations as a separate release step, never on cold start.

`deploy env push lambda` stores each secret as an SSM `SecureString` named `/<app>/<NAME>`, piping the value on stdin to `aws ssm put-parameter --value file:///dev/stdin` so it never appears in any process's arguments. CloudFormation can't resolve `ssm-secure` references in Lambda environment variables, so `template.yaml` gives the function read access (`SSMParameterReadPolicy`) and each parameter's name as `<NAME>_SSM_PARAMETER`. At startup, call `let ssm = djugular.lambda.load_ssm_env()?` and wrap `djugular.env.read()` in `provide { djugular.lambda.SsmEnv(ssm) } { ... }`: it fetches decrypted parameters from the local AWS Parameters and Secrets Lambda Extension (`127.0.0.1:2773`) when present, and falls back to SigV4-signed AWS SSM `GetParameters` (chunked by 10, failing closed on any `InvalidParameters`).

## Build files into the binary (`deploy embed`)

`deploy embed` writes your templates, static files and translations into a Blood module, for a Lambda bundle or a container without files of its own:

```sh
blood run -- deploy embed \
  --templates templates \
  --static static \
  --locale locale \
  --namespace camp.assets \
  --out embedded_assets.blood
```

Wire the generated module in `main`: pass `embedded_static: camp.assets.static_files()` in `djugular.Settings` (pass your source `static/` folder to `--static`, not `collectstatic`'s `staticfiles/`, so djugular hashes, rewrites CSS URLs, compresses, and serves them once with `ETag`/`304`/`HEAD` directly from memory without touching the disk), `djugular.templatelet.Memory(camp.assets.templates())` for templates, and `djugular.ribosome.Memory(camp.assets.po_catalogs())` for translations.

In tests or build scripts, `djugular.deploy.render_embedded_module(ns, templates, static_files, catalogs)` produces the same deterministic Blood source in memory:

```blood
fn build_embedded_source() -> str {
    djugular.deploy.render_embedded_module(
        "camp.assets",
        [("home.html", "<h1>Camp Redwater</h1>")],
        [("app.css", "text/css", std.bytes.of_str("body{}"))],
        [("es", "msgid \"Hi\"\nmsgstr \"Hola\"\n")],
    )
}
```

## Cloudflare Workers (`djugular.edge`)

On Cloudflare Workers, a site is WebAssembly (`wasm32-unknown-unknown`) in an isolate, with no files and no SQLite. `djugular.edge` swaps the layers that would need them for the Worker's host bindings (`djugular.edge.WasmHost` + `djugular.edge.WasmBindings`), so the compiled `.wasm` module imports only the seven `env.edge_*` host functions — nothing from POSIX, WASI, or SQLite:

| Layer or function | Role |
|---|---|
| `djugular.edge.WasmHost`, `WasmBindings` | Bridges `djugular.edge.Bindings` to the generated `worker/index.mjs` JSPI shim with zero `std.Unsafe` |
| `djugular.edge.Clock`, `Random`, `Console`, `Env` (with `std.sys.MemFs()`) | Satisfy `djugular.Config`, `djugular.Serve`, and `std.sys.Env` (reading Worker secrets and text vars from `env`) without WASI clock, `getentropy`, `getenv`, or POSIX file calls |
| `djugular.edge.D1("DB")` | Implements `sql.Db` (`Dialect.Sqlite`) over Cloudflare D1, running `hemorm` queries, `INSERT ... RETURNING`, `BLOB` columns, and real affected-row `changes` counts without linking `sql.sqlite`. Interactive `begin`/`commit`/`rollback` fail closed with `sql.Error.Transaction` because D1 is non-interactive |
| `djugular.edge.Kv("CACHE")` | Implements `djugular.cache.Cache` (not atomic `Counters`) over Workers KV, clamping non-zero TTLs to Cloudflare's 60-second minimum. Workers KV has no bulk delete, so `Cache.clear()` fails with `djugular.Error.Broken` |
| `djugular.edge.R2("MEDIA")` / `R2Public` | Implements `djugular.storage.ObjectStore` (`put`, `get`, `get_range`, `head`, `copy`, `list`, `delete`, `if_none_match`) over Cloudflare R2 |
| `djugular.edge.dispatch_wasm(req)` | Parses the Worker shim's JSON fetch envelope, dispatches against `djugular.Website`, and returns the JSON response envelope via `WasmHost.set_response` (preserving repeated `Set-Cookie` headers, binary bodies, and `204`/`HEAD` empty bodies) |
| `djugular.edge.handle_fetch(req_json)` | Pure Blood dispatcher used by `dispatch_wasm` and offline `MemoryBindings` tests; strips visitor-supplied `X-Djugular-Peer` and maps Cloudflare's edge-set `CF-Connecting-IP` header into `djugular.auth_client_ip()` automatically without needing `trust_proxy_headers` |

Put your `@export("djugular_fetch")` entrypoint in a small sibling package (for example `edge/package.blood`) with Wasm linker flags, so your main app package still runs `blood run` and `blood test` natively on macOS and Linux without passing Wasm flags to the native linker:

```text
Package {
    name: "camp_worker"
    deps: [
        Dep { name: "camp", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty], allow_ffi: true }
        Dep { name: "djugular", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }
        Dep { name: "djugular.edge", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty], allow_ffi: true }
        Dep { name: "djugular.hemorm", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }
        Dep { name: "djugular.templatelet" }
        Dep { name: "djugular.cache", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }
        Dep { name: "djugular.storage", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }
        Dep { name: "djugular.telemetry", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }
    ]
    ffi: Ffi {
        symbols: ["djugular_fetch"]
        common: Link { ld_flags: ["--allow-undefined", "--export-memory"] }
    }
}
```

In `edge/worker.blood`, wire `djugular.edge.WasmHost`, `WasmBindings`, and your site's `visitors.Server` inside a needs-free `@export("djugular_fetch")` function, and set `Manifest.entry` to `"camp_worker.djugular_fetch"`. Deploy with `cf deploy --prebuilt` (generated by `deploy init cloudflare-workers` with zero `node_modules` or Wrangler dependency; upload secrets with `cf deploy --prebuilt --secrets-file .env.prod` or `deploy env push cloudflare-workers`).

Test edge handlers, D1 queries, KV caches, R2 objects, and Worker `env` vars offline with `djugular.edge.MemoryBindings`:

```blood
pub fn edge_request(req_json: str) -> str needs { djugular.Website } fails { djugular.Error } {
    djugular.edge.handle_fetch(req_json)?
}

pub fn edge_wasm_entry(req: [u8]) -> i32 needs { djugular.edge.WasmHost, djugular.Website } {
    djugular.edge.dispatch_wasm(req)
}
```

> [!NOTE]
> Linking the module (`--emit cdylib`) needs `wasm-ld` (`brew install lld`, `nix`, or `BLOOD_WASM_LD`). The generated `worker/index.mjs` uses WebAssembly JSPI (`WebAssembly.Suspending` and `WebAssembly.promising`, enabled on Workers `compatibilityDate: "2026-12-01"`) to suspend synchronous Blood calls across async `D1`, `KV`, `R2`, and `fetch` promises, instantiating a fresh per-request linear memory over the pre-compiled `WebAssembly.Module` for concurrent isolate safety. For SQLite, Argon2id password hashing without an isolate's CPU limits, SQL transactions, or SSE and WebSockets on Cloudflare's network, use `cloudflare-containers`.

## Write a platform plugin

A plugin, like one of `django-simple-deploy`'s `dsd-*` packages, is a layer around `djugular.deploy.Platforms`. It can take arguments of its own, and passes any target it doesn't know on to the layer beneath it, such as `djugular.deploy.Builtins`:

```blood
pub layer HetznerBox(server_type: str): djugular.deploy.Platforms needs { djugular.deploy.Platforms } {
    fn list() -> Vec<djugular.deploy.PlatformInfo> {
        let out = djugular.deploy.Platforms.list()
        out.push(.{ name: "hetzner", tier: .Vps, summary: "Single Hetzner Cloud VPS ($server_type)" })
        out
    }

    fn probes(target: str, manifest: djugular.deploy.Manifest) -> Option<Vec<djugular.deploy.Probe>> {
        if target != "hetzner" { return djugular.deploy.Platforms.probes(target, manifest) }
        .Some([
            .ToolAvailable { program: "hcloud", hint: "Install the Hetzner Cloud CLI (`brew install hcloud`)." }
            .ReadFile { path: "deploy/hetzner.env.example" }
        ])
    }

    fn plan(target: str, manifest: djugular.deploy.Manifest, snapshot: djugular.deploy.ProbeSnapshot) -> Option<Result<djugular.deploy.DeployPlan, Vec<str>>> {
        if target != "hetzner" { return djugular.deploy.Platforms.plan(target, manifest, snapshot) }
        let .Some(domain) = manifest.domain else {
            return .Some(.Err(["hetzner requires `domain` in Manifest (or `--domain`)."]))
        }
        let app = manifest.app.clone()
        .Some(.Ok(djugular.deploy.DeployPlan {
            files: [
                .{ path: "deploy/cloud-init.yaml", content: "#cloud-config\nhostname: $app\n# type: $server_type\n# domain: $domain\n" }
            ]
            steps: [
                .Run {
                    label: "Create Hetzner server"
                    program: "hcloud"
                    args: ["server", "create", "--name", app.clone(), "--type", server_type.clone(), "--image", "debian-12", "--user-data-from-file", "deploy/cloud-init.yaml"]
                }
                .Verify {
                    label: "Verify readiness"
                    url: "https://$domain${manifest.health_ready_path}"
                }
            ]
            required_secrets: djugular.deploy.secret_names_from_manifest(manifest)
            checks: [
                .{
                    name: "hcloud CLI"
                    status: if snapshot.has_tool("hcloud") { .Pass } else { .Fail }
                    detail: "hcloud CLI is required for automated provisioning"
                }
            ]
            next_steps: ["Review deploy/cloud-init.yaml, then run `blood run -- deploy up hetzner`."]
        }))
    }
}
```

Provide it in `main`, around `djugular.deploy.manage(manifest)`:

```blood
pub fn main_with_hetzner() needs { djugular.Host, djugular.Workers, djugular.deploy.Platforms } fails { djugular.Error } {
    provide { tls.Unaudited, HetznerBox("cx22") } {
        if djugular.deploy.manage(camp_manifest())? { return }
    }
}
```

## Test a plugin

Planning, writing files and running steps can all be tested without the disk or running a command:

```blood
test "hetzner plan and 3-way reconciliation" {
    provide { djugular.deploy.Builtins, HetznerBox("cx22") } {
        let snap = djugular.deploy.ProbeSnapshot { tools: [("hcloud", true)] }
        let res = djugular.deploy.dry_run("hetzner", camp_manifest(), snap)
        assert res is .Ok(_)
        if res is .Ok(plan) {
            let first = djugular.deploy.reconcile_files(plan.files, [], [], false)
            assert first is .Ok(_)
            if first is .Ok(r1) {
                // Re-running with the same generated files is an idempotent no-op.
                let second = djugular.deploy.reconcile_files(plan.files, r1.files, r1.state, false)
                assert second is .Ok(_)
                // Editing a managed file blocks overwrite unless overwrite_modified is true.
                let edited: Vec<(str, str)> = [("deploy/cloud-init.yaml", "# custom edit\n")]
                assert djugular.deploy.reconcile_files(plan.files, edited, r1.state, false) is .Err(_)
            }
        }
    }
}
```

`djugular.deploy.run_plan_in_memory(plan, secrets)` runs a `DeployPlan` without running anything, and gives back every step and log line, so a test can check that no secret turns up in a command's arguments or the log.
