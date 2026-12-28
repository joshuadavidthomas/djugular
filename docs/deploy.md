# Deployment

`djugular.deploy` pairs a [`django-simple-deploy`](https://django-simple-deploy.readthedocs.io/)-style plugin engine with production runtime primitives so you can go from a local Camp Redwater checkout to a live server without hand-writing boilerplate or locking into one host.

- **Pre-boot CLI:** `djugular.deploy.manage(manifest)` runs before `read_env()` and before opening a database, so `deploy list`, `deploy doctor`, `deploy init`, and `deploy diff` work on a laptop with no production database or secrets loaded.
- **Stacked `Platforms` plugins:** built-in adapters (`vps`, `docker`, `fly`, `kamal`, `cloudflare-containers`, `lambda`, `cloud-run`, `cloudflare-workers`) and custom third-party plugins are Blood layers on `djugular.deploy.Platforms`. Each plugin declares pure read-only probes and returns a declarative `DeployPlan`; one core engine handles git checks, 3-way SHA-256 managed-file reconciliation, stdin-only secret delivery, log redaction, and health verification.
- **Shared runtime primitives:** exact-match `/healthz` and `/readyz` endpoints with composable `djugular.health.Readiness` layers, pre-open fail-closed `djugular.bloodbank.restore_if_missing`, supervised single-binary `runserver --with-worker`, build-time `deploy embed` asset bundling, `djugular.lambda.serve()` for AWS Lambda, and `djugular.edge` for Cloudflare Workers WebAssembly isolates.

## Describe your deployment (`Manifest`)

Declare the project's deployment shape as plain Blood data and hook `djugular.deploy.manage(manifest)` into `main` right beside `djugular.manage_env<E>()`:

```blood
@derive(djugular.Env)
pub struct CampEnv {
    @djugular.Env(min_length: 32)
    pub secret_key: djugular.Secret
    @djugular.Env(kind: .Host)
    pub domain: str = "camp.example.com"
}

pub fn camp_manifest() -> djugular.deploy.Manifest {
    djugular.deploy.Manifest {
        app: "camp-redwater"
        package_dir: "src/camp"
        domain: .Some("camp.example.com")
        location: .Some("iad")
        db: .Sqlite { path: "/data/camp.db", backups: true }
        with_worker: true
        env_schema: .Some(CampEnv.schema())
    }
}
```

In `main()`, run pre-boot commands before loading production secrets or opening SQLite, and call `djugular.deploy.check_manifest(manifest)` once `Config` is provided so `Manifest` and `Settings` never drift apart:

```blood
pub fn deploy_main() needs { djugular.Host, djugular.Workers } fails { djugular.Error } {
    let manifest = camp_manifest()
    if djugular.manage_env<CampEnv>()? { return }
    if djugular.deploy.manage(manifest)? { return }
}
```

### Manifest fields

| Field | Default | Meaning |
|---|---|---|
| `app` | required | Short slug for containers, systemd units, and provider apps (e.g. `"camp-redwater"`). |
| `package_dir` | `"."` | Blood package folder inside the workspace (e.g. `"src/camp"`). |
| `entry` | `"main"` | Blood entry function to compile. |
| `domain` | `.None` | Public hostname (overridable via `--domain`). |
| `location` | `.None` | Provider region or datacenter code, e.g. `"iad"`, `"ord"`, `"nbg1"` (overridable via `--location`). |
| `port` | `8080` | Internal HTTP port the binary listens on in production. |
| `db` | `.Sqlite { path: "app.db", backups: true }` | Database topology: `.Sqlite { path, backups }`, `.Postgres`, `.D1 { binding }`, `.Turso`, or `.NeonHttp`. |
| `assets` | `.Disk` | Static/template delivery: `.Disk`, `.Embedded`, or `.Cdn`. |
| `with_worker` | `false` | Run the `drip` background worker (via `runserver --with-worker` or a separate worker process). |
| `with_vite` | `false` | Run `blood run -- build` for Vite/Inertia frontend assets before packaging. |
| `with_ribosome` | `false` | Run `blood run -- compilemessages` before packaging. |
| `health_live_path` | `"/healthz"` | Exact liveness probe path. |
| `health_ready_path` | `"/readyz"` | Exact readiness probe path. |
| `env_schema` | `.None` | Pass `Some(MyEnv.schema())` so plugins know every required secret and public variable without reading live values. |
| `options` | `[]` | Plugin-specific `(key, value)` pairs (also settable on the CLI via `--set key=value`). |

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
blood run -- deploy embed --templates src/camp/templates --out src/camp/embedded_assets.blood
```

- **`deploy list`**: lists every registered platform (built-ins plus custom layers) with its tier and summary.
- **`deploy doctor <target>`**: runs the platform's read-only probes (git state, required local CLIs such as `docker`/`flyctl`/`wrangler`, compatibility between `Manifest` and `<target>`) and reports pass/warn/fail checks without modifying anything.
- **`deploy init <target>`**: generates or updates the target's deployment files (Dockerfile, `fly.toml`, systemd unit, `Caddyfile`, `wrangler.jsonc`, etc.) and prints `next_steps`. Runs no provider mutations.
- **`deploy diff <target>`**: shows unified diffs between what `init` would write and what is currently on disk.
- **`deploy env push <target> [--env-file .env.prod]`**: pushes secret values listed in `required_secrets` straight to the target's secret store over **stdin** (never in CLI arguments and never logged).
- **`deploy up <target>`**: runs `init`, executes the plan's build/migrate/deploy steps in order, logs sanitized output to `.djugular/deploy.log`, and verifies the live `/readyz` endpoint.
- **`deploy verify <target> [--url https://...]`**: checks the deployed readiness endpoint.
- **`deploy embed [--templates dir] [--static dir] [--locale dir] [--out path] [--namespace ns]`**: generates a Blood source module containing `templatelet.Memory(...)` templates, raw static bytes, and `.po` translation catalogs so serverless and container images can run with zero runtime disk reads.

### Safe file ownership (3-way SHA-256 reconciliation)

Every generated file is recorded in `.djugular/deploy.state.json` by its SHA-256 digest (no brittle comment markers, so strict JSON and TOML files work identically). On every subsequent `init` or `up`, the engine compares three states:

1. **Absent on disk** -> create the file.
2. **Disk equals proposed** -> no-op.
3. **Disk equals last generated hash** -> safe in-place update.
4. **Disk differs from both** -> refuse with a conflict error so manual edits are never clobbered unless you pass `--overwrite-modified`.

Paths are checked against traversal (`..`, absolute paths, or backslashes are rejected). `.djugular/` is meant to be gitignored so deploy logs and local state never dirty your working tree.

## Built-in platforms

| Target | Tier | What `init` generates |
|---|---|---|
| `vps` | `Vps` | `deploy/<app>.service` (systemd unit with `runserver 127.0.0.1:<port> [--with-worker]`), `deploy/Caddyfile` (auto-HTTPS reverse proxy), `deploy/Dockerfile.build` |
| `docker` | `Container` | Multi-stage Linux `Dockerfile`, `.dockerignore`, `docker-compose.yml` (with `/readyz` healthcheck and persistent volume for SQLite) |
| `fly` | `Container` | `Dockerfile`, `.dockerignore`, `fly.toml` (`release_command` migrations, persistent SQLite volume, `/readyz` HTTP check, `fly secrets import` stdin secret push) |
| `kamal` | `Container` | `Dockerfile`, `.dockerignore`, `config/deploy.yml` (proxy `/readyz` healthcheck, persistent volume), `.kamal/secrets` template |
| `cloudflare-containers` | `Container` | `Dockerfile`, `.dockerignore`, `wrangler.jsonc`, `worker/index.ts` Container router (full native Linux binary on Cloudflare's edge with zero Wasm constraints) |
| `lambda` | `Serverless` | `deploy/Dockerfile.lambda` (compiles `bootstrap` for `provided.al2023`), `template.yaml` (AWS SAM Function URL / HTTP API v2), `aws ssm put-parameter` stdin secret push |
| `cloud-run` | `Serverless` | `Dockerfile`, `.dockerignore`, `service.yaml` (Knative/Cloud Run service with `/healthz` startup probe and `/readyz` readiness probe), `gcloud secrets versions add --data-file=-` stdin secret push |
| `cloudflare-workers` | `EdgeWasm` | `wrangler.jsonc` (D1/KV/R2 bindings), `worker/index.ts` (JSPI-capable Worker shim), `deploy/build-wasm.sh` (`--target wasm32-unknown-unknown --emit cdylib`), `wrangler secret put` stdin secret push |

Targets reject incompatible topologies up front during `doctor`/`init` (for example, `vps` requires `--domain`, `lambda` refuses native `.Sqlite` and in-process `with_worker: true`, `cloudflare-workers` refuses `.Sqlite`, `with_worker: true`, and `assets: .Disk`, and `cloudflare-containers` / `cloud-run` warn when SQLite is configured without `bloodbank` backups).

## Health checks (`/healthz` and `/readyz`)

`@derive(djugular.Serve)` handles liveness and readiness probes before `allowed_hosts`, `ssl_redirect`, upload limits, CSRF, and authentication — matched by **exact path only** (never by prefix, so `/healthz-extra` still goes through normal middleware).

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

- **`GET /healthz`** (liveness): always fast, zero database queries, returns `200 OK` with `{"status":"ok"}` and `Cache-Control: no-store`.
- **`GET /readyz`** (readiness):
  - Immediately returns `503 Service Unavailable` while the server is draining on `SIGTERM`.
  - Caches its result for `cache_ms` (default 2 seconds) so public probes cannot flood the database.
  - Pings `hemorm.Db` when `check_db: true` and runs the `djugular.health.Readiness` service.
  - Always returns a generic public body (`{"status":"ok"}` or `{"status":"unavailable"}`) — detailed reasons are reported internally via `Coroner`, never leaked to unauthenticated callers.

Add custom readiness checks (checking `drip` queue lag, cache reachability, or storage) by wrapping `djugular.health.Readiness` (default `djugular.health.Healthy` on `djugular.Host` and `djugular.Web`):

```blood
pub layer CacheReadiness: djugular.health.Readiness needs { djugular.health.Readiness, djugular.cache.Cache } {
    fn check() -> Result<(), str> {
        djugular.health.Readiness.check()?
        let _ = djugular.cache.get<str>("__readyz__") catch { _ => return .Err("cache unavailable") }
        .Ok(())
    }
}
```

## Single-binary supervision (`runserver --with-worker`)

On a VPS or single container, one binary can supervise HTTP, `drip` background jobs, `capillary` mail, and `bloodbank` continuous SQLite backups together:

```sh
blood run -- runserver 0.0.0.0:8080 --with-worker
blood run -- runserver 0.0.0.0:8080 --with-worker --queues default,mail --worker-concurrency 4
```

On `SIGINT` / `SIGTERM`, djugular shuts down in order:

1. Flips `/readyz` to `503` and stops accepting new HTTP connections while draining in-flight requests.
2. Signals `drip` workers and `capillary` mail loops to stop and waits for active jobs to finish.
3. Signals `bloodbank` last so the final WAL changes written by draining jobs are replicated before the process exits.

## Cold-boot SQLite restore (`bloodbank.restore_if_missing`)

Never open SQLite before restoring: `sql.sqlite.Open` creates an empty file before the `provide` body runs. Use `djugular.bloodbank.Backups(path, opts)` **before** `sql.sqlite.Open`, or call `djugular.bloodbank.restore_if_missing(path, opts)` explicitly before `provide`:

```blood
pub fn restore_before_open(db_path: str, bucket: djugular.storage.Bucket) needs { djugular.Host, djugular.Workers } fails { djugular.Error } {
    let _ = djugular.bloodbank.restore_if_missing(db_path, .{ to: .S3(bucket.clone()) })?
}
```

`restore_if_missing`:
- Restores into a temporary file, fsyncs, and atomically renames into place.
- Refuses to boot if `db_path` exists as a blank database while real backups exist in the bucket (catching accidental `Open`-before-restore ordering).
- **Fails closed** on network, auth, or corrupt-backup errors so a transient bucket outage can never boot an empty database and overwrite good backups.

For standalone CLI restores in entrypoint scripts, `transfusion` also accepts `--if-missing`:

```sh
blood run -- transfusion /data/camp.db --if-missing
```

## AWS Lambda (`djugular.lambda`)

For Tier 3 native serverless, compile a Lambda entrypoint binary named `bootstrap` and call `djugular.lambda.serve()` instead of `runserver`:

```blood
pub fn lambda_main() needs { djugular.Host, djugular.Workers, djugular.Website } fails { djugular.Error } {
    djugular.lambda.serve()?
}
```

`djugular.lambda.serve()` reads `AWS_LAMBDA_RUNTIME_API`, polls `/2018-06-01/runtime/invocation/next`, translates each API Gateway HTTP API v2 / Lambda Function URL JSON event into a full `djugular.Website` request, and posts the JSON response to `/invocation/{id}/response` (or `/invocation/{id}/error` on failure):

- **Paths & queries:** preserves `rawPath` and `rawQueryString` (including repeated query parameters), and strips API Gateway stage prefixes when `requestContext.stage` is non-`$default`.
- **Headers & cookies:** joins the incoming `cookies` array into `Cookie`, normalizes `X-Forwarded-Proto` / `Host`, and splits outgoing `Set-Cookie` headers back into the Lambda `cookies: [...]` array so multiple cookies survive API Gateway.
- **Binary bodies:** decodes `isBase64Encoded: true` request bodies and base64-encodes binary responses (`image/*`, `application/octet-stream`, `font/*`, `application/pdf`, `application/zip`, gzip/br, etc.) automatically.
- **Offline testing:** call `djugular.lambda.handle_event(event_json)` directly inside `provide { ... }` in any unit test with zero AWS credentials or network calls.
- **Serverless rules:** `lambda` refuses native SQLite and in-process `drip` workers (use PostgreSQL / Turso / NeonHttp and run migrations as a separate release step, never on cold start).

## Build-time asset embedding (`deploy embed`)

Generate a self-contained Blood module from your templates, collected static files, and compiled translations so Lambda bundles or minimal scratch containers need no runtime filesystem:

```sh
blood run -- deploy embed \
  --templates src/camp/templates \
  --static src/camp/staticfiles \
  --locale locale \
  --namespace camp.assets \
  --out src/camp/embedded_assets.blood
```

In tests or build scripts, `djugular.deploy.render_embedded_module(ns, templates, static_files, catalogs)` produces the exact same deterministic Blood source in memory:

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

## Cloudflare Workers Wasm (`djugular.edge`)

For Tier 4 edge WebAssembly isolates, `djugular.edge` replaces POSIX/WASI runtime layers with host-imported Worker bindings (`djugular.edge.Bindings`) so the compiled `wasm32-unknown-unknown` module has zero POSIX filesystem or SQLite imports:

- **`djugular.edge.Clock`**, **`djugular.edge.Random`**, **`djugular.edge.Console`** (paired with `std.sys.MemFs()`): satisfy `djugular.Config` and `djugular.Serve` without `__wasi_clock_time_get`, `getentropy`, or POSIX `open`/`fstat`/`pread`.
- **`djugular.edge.D1("DB")`**: implements `sql.Db` (`Dialect.Sqlite`) over `Bindings.d1_query`, so pairing it with `hemorm.Sql` runs ordinary `hemorm` queries against Cloudflare D1 with zero `sql.sqlite` linked into Wasm. Interactive multi-statement transactions (`begin`/`commit`/`rollback`) fail closed with `sql.Error.Transaction` because D1 executes statements non-interactively.
- **`djugular.edge.Kv("CACHE")`**: implements `djugular.cache.Cache` (not atomic `Counters`) over Workers KV.
- **`djugular.edge.R2("MEDIA")`**: implements `djugular.storage.ObjectStore` over Cloudflare R2.
- **`djugular.edge.handle_fetch(req_json)`**: parses the Worker shim's JSON fetch envelope (`method`, `url`, ordered `headers`, `body_b64`) and returns the JSON response envelope preserving repeated headers (such as multiple `Set-Cookie`) and arbitrary binary bodies.

Test edge handlers, D1 queries, KV caches, and R2 objects completely offline with `djugular.edge.MemoryBindings`:

```blood
pub fn edge_request(req_json: str) -> str needs { djugular.Website } fails { djugular.Error } {
    djugular.edge.handle_fetch(req_json)?
}
```

> [!NOTE]
> Linking a `wasm32-unknown-unknown` cdylib (`--emit cdylib`) requires `wasm-ld` (`brew install lld` or `BLOOD_WASM_LD`). Bridging async JS Worker bindings (`D1`, `KV`, `R2`, `fetch`) into synchronous Wasm imports uses WebAssembly JSPI in the generated `worker/index.ts` shim. If you need native SQLite, Argon2id password hashing without tight isolate CPU limits, interactive SQL transactions, or SSE/WebSockets on Cloudflare's network, use **`cloudflare-containers`** instead.

## Writing a custom platform plugin

Third-party plugins (like `django-simple-deploy`'s `dsd-*` packages) are ordinary Blood layers wrapping `djugular.deploy.Platforms`. Because plugins are layers, they can accept typed configuration arguments and chain cleanly onto `djugular.deploy.Builtins`:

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

Register your plugin layer in `main` right around `djugular.deploy.manage(manifest)`:

```blood
pub fn main_with_hetzner() needs { djugular.Host, djugular.Workers } fails { djugular.Error } {
    provide { HetznerBox("cx22") } {
        if djugular.deploy.manage(camp_manifest())? { return }
    }
}
```

## Testing plugins and plans in memory

Every planning, file-reconciliation, and step-execution phase is testable without touching disk or spawning subprocesses:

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

`djugular.deploy.run_plan_in_memory(plan, secrets)` executes a `DeployPlan` against an in-memory runner, verifies secret stdin delivery, and returns every recorded step and redacted log line so you can assert no secret value ever appears in args or logs.
