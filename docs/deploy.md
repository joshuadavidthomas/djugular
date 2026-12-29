# Deployment

`djugular.deploy` gets a site from a local checkout to a live server without hand-writing boilerplate or locking into one host. It follows the [`django-simple-deploy`](https://django-simple-deploy.readthedocs.io/) plugin model: every target (`vps`, `docker`, `fly`, `kamal`, `cloudflare-containers`, `lambda`, `cloud-run`, `cloudflare-workers`, or your own layer) declares read-only probes and returns a `DeployPlan`, while one engine handles git checks, 3-way SHA-256 file reconciliation, stdin-only secret delivery, log redaction, and health checks.

> [!WARNING]
> **Experimental scaffolding.** Every built-in target generates configs and runs provider CLIs, and the plans are covered by offline tests, but none has been verified end to end in a live cloud deployment yet. Read what `deploy init` writes (and `deploy up --dry-run`) before pointing it at production. See [current limitations](#current-limitations).

`djugular.deploy`, `djugular.lambda`, `djugular.edge`, and [`djugular.bloodbank`](bloodbank.md) are packages of their own, next to `djugular`. Add the ones your site uses to `deps` in its `package.blood`, for example `Dep { name: "djugular.deploy", caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio] }`.

## Describe your deployment (`Manifest`)

Describe how your project deploys as plain Blood data and hook `djugular.deploy.manage(manifest)` into `main` right beside `djugular.env.manage<E>()`:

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
        package_dir: "src/camp"
        domain: .Some("camp.example.com")
        location: .Some("iad")
        db: .Sqlite { path: "/data/camp.db", backups: true }
        with_worker: true
        env_schema: .Some(CampEnv.schema())
    }
}
```

Run `djugular.env.manage` and `djugular.deploy.manage` before loading production secrets or opening SQLite, so `deploy list`, `doctor`, `init`, and `diff` work on a laptop with no production credentials. Once `Config` is provided, call `djugular.deploy.check_manifest(manifest)` so `Manifest` and `Settings` stay in sync. `djugular.Host` doesn't include deploy targets, so list `djugular.deploy.Platforms` in `needs`; `main` then wires the built-in targets (`djugular.deploy.Builtins`) for you:

```blood
pub fn deploy_main() needs { djugular.Host, djugular.Workers, djugular.deploy.Platforms } fails { djugular.Error, djugular.env.Error } {
    let manifest = camp_manifest()
    if djugular.env.manage<CampEnv>()? { return }
    if djugular.deploy.manage(manifest)? { return }
}
```

### Manifest fields

| Field | Default | Meaning |
|---|---|---|
| `app` | required | Short slug for containers, systemd units, and provider apps (e.g. `"camp-redwater"`). |
| `package_dir` | `"."` | Blood package folder inside the workspace (e.g. `"src/camp"`). |
| `entry` | `"main"` | What `blood build` compiles: `"main"` builds `package_dir`'s `main`; set a qualified function such as `"camp.lambda_main"` (or a `.blood` file) to build another entry. A bare name like `"lambda_main"` is refused, since the namespace is unknown. |
| `domain` | `.None` | Public hostname (overridable via `--domain`). |
| `location` | `.None` | Provider region or datacenter code, e.g. `"iad"`, `"ord"`, `"nbg1"` (overridable via `--location`). |
| `port` | `8080` | Internal HTTP port the binary listens on in production. |
| `db` | `.Sqlite { path: "/data/app.db", backups: true }` | Database topology: `.Sqlite { path, backups }`, `.Postgres`, `.D1 { binding }`, `.Turso`, or `.NeonHttp` (the last two are placeholders: Blood has no SQL driver for them yet). Container targets keep SQLite on a `/data` volume and refuse a relative path; open the same path in `main`. |
| `assets` | `.Disk` | Static/template delivery: `.Disk`, `.Embedded`, or `.Cdn`. |
| `with_worker` | `false` | Run the `drip` background worker (via `runserver --with-worker` or a separate worker process). |
| `with_vite` | `false` | Build Vite/Inertia frontend assets with `npx vite build` in a Node stage of the `Dockerfile` and copy the output (`--set vite_out_dir=...`, default `static/build`) into the image. Commit what `blood run -- typescript` generates; the image doesn't regenerate it. |
| `with_ribosome` | `false` | Run the built binary's `compilemessages` while building the image (`main` has to call [`djugular.ribosome.manage()`](ribosome.md#set-it-up)). |
| `health_live_path` | `"/healthz"` | Exact liveness probe path. |
| `health_ready_path` | `"/readyz"` | Exact readiness probe path. |
| `env_schema` | `.None` | Pass `Some(MyEnv.schema())` so plugins know every required secret and public variable without reading live values. |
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
blood run -- deploy embed --templates src/camp/templates --out src/camp/embedded_assets.blood
```

| Command | What it does |
|---|---|
| `deploy list [--json]` | Lists every registered platform (built-ins plus custom layers) with its tier and summary. |
| `deploy doctor <target> [--json]` | Runs read-only probes (git state, local CLIs such as `docker`/`flyctl`/`wrangler`, `Manifest` compatibility) and reports pass/warn/fail checks without modifying anything. Each missing CLI gets an install hint (`[HINT]`, or `hints` in `--json`). |
| `deploy init <target>` | Writes or updates the target's config files (`Dockerfile`, `fly.toml`, systemd unit, `Caddyfile`, `wrangler.jsonc`) and prints `next_steps`. Makes no provider calls. |
| `deploy diff <target>` | Shows unified diffs between what `init` would write and what is on disk. |
| `deploy env push <target> [--env-file .env.prod]` | Pushes `required_secrets` straight to the target's secret store over stdin (never in CLI arguments and never logged). Targets without a remote store fail with what to do instead: `docker` reads `.env`, and `kamal` reads `.kamal/secrets`. It also fails when `env_schema` declares no secrets. |
| `deploy up <target>` | Runs `init`, executes build, secret push, migrate, and deploy steps in order, writes redacted output to `.djugular/deploy.log`, and verifies `/readyz`. |
| `deploy verify <target> [--url https://...]` | Checks the live readiness endpoint, retrying for up to 30 seconds while the service comes up. Plain `http://` is accepted only for loopback hosts (`127.0.0.1`, `localhost`, `[::1]`); anything else must be `https://`. |
| `deploy embed [--templates dir] [--static dir] [--locale dir] [--out path] [--namespace ns]` | Packs templates, static bytes, and `.po` catalogs into one Blood module for diskless images and serverless bundles. |

### Safe file ownership (3-way SHA-256 reconciliation)

Every generated file is recorded in `.djugular/deploy.state.json` by its SHA-256 digest, with no comment markers so strict JSON and TOML files work the same way. On each later `init` or `up`, the engine compares three states:

1. Absent on disk: create the file.
2. Disk matches proposed: do nothing.
3. Disk matches the last generated hash: update in place.
4. Disk differs from both: refuse with a conflict error so manual edits are never overwritten unless you pass `--overwrite-modified`.

Paths are checked against traversal (`..`, absolute paths, and backslashes are rejected). File modes are reconciled too: an executable such as `deploy/build-wasm.sh` is set back to `0755` on every run if its mode drifted, even when its content didn't change, and a failing `chmod` stops the deploy. Keep `.djugular/` in `.gitignore` so deploy logs and local state stay out of git.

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
| `cloudflare-workers` | `EdgeWasm` | `wrangler.jsonc` (D1/KV/R2 bindings), `worker/index.ts` (JSPI-capable Worker shim), `deploy/build-wasm.sh` (`--target wasm32-unknown-unknown --emit cdylib`), `wrangler secret put` stdin secret push |

The generated `Dockerfile` ends with the runnable `runtime` stage, so a plain `docker build .` (Docker, Compose, Fly, Kamal, Cloud Run, Cloudflare Containers) builds the container image; its `export` stage holds only the binary, for `docker build --target export` (as `vps` uses). The runtime image creates `/data` (and the SQLite directory) owned by the unprivileged `app` user, so a mounted volume is writable.

The image doesn't run `collectstatic`: djugular hashes and serves `static_dirs` itself at boot. With `with_ribosome`, the builder runs the built binary's `compilemessages`, giving every required `env_schema` variable without a default a placeholder that passes its checks (never a real secret, and never in the runtime image), so a `djugular.env.read` in `main` doesn't fail during `docker build`. If `main` connects to PostgreSQL before `manage()`, that build step needs a reachable database.

Targets reject incompatible topologies during `doctor` and `init`. For example, `vps` requires `--domain`, `lambda` refuses native `.Sqlite` and in-process `with_worker: true`, `cloudflare-workers` refuses `.Sqlite`, `with_worker: true`, and `assets: .Disk`, and `cloudflare-containers` and `cloud-run` warn when SQLite is configured without `bloodbank` backups.

## Current limitations

- **Not yet verified live.** Every target above is scaffolding tested offline only; expect to adjust generated files on first deploy.
- **`.Turso` and `.NeonHttp`** are accepted in a `Manifest` as placeholders, but Blood has no SQL driver for either yet, so a site can't open them.
- **Fly with SQLite** migrates in the `app` process at boot, not in `release_command` (Fly's release Machine doesn't mount volumes).
- **Cloudflare Containers** only see Worker secrets that `worker/index.ts` forwards through `envVars`; secrets you add outside `env_schema` need adding there too.
- **Lambda** gets SSM parameter names, not values; your code reads them at startup.
- **`deploy embed`** writes a Blood module, but `static.blood` doesn't serve its embedded static files yet.
- **Cloudflare Workers** (`cloudflare-workers`) host bindings and the `djugular_fetch` export aren't wired for a production `wrangler deploy`.

## Health checks (`/healthz` and `/readyz`)

`@derive(djugular.Serve)` handles liveness and readiness probes before `allowed_hosts`, `ssl_redirect`, upload limits, CSRF, and authentication. Matching is exact path only, so `/healthz-extra` still goes through normal middleware.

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

`GET /readyz` immediately answers `503 Service Unavailable` while the server is draining on `SIGTERM`. Otherwise it caches its result for `cache_ms` (default 2 seconds) so public probes cannot flood the database, pings `djugular.hemorm.Db` when `check_db` is true, and runs the `djugular.health.Readiness` service. The public body is always `{"status":"ok"}` or `{"status":"unavailable"}`; detailed reasons go to `Coroner` and never leak to unauthenticated callers.

Add custom readiness checks (for `drip` queue lag, cache reachability, or storage) by wrapping `djugular.health.Readiness` (default `djugular.health.Healthy` on `djugular.Host` and `djugular.Web`):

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

On a VPS or single container, one binary can supervise HTTP, `drip` background jobs, `capillary` mail, and whatever `main` gives it as `djugular.Background`, such as [`djugular.bloodbank.Copying`](bloodbank.md) copying SQLite, together. The workers are [`djugular.drip.Alongside(djugular.drip.worker_options())`](drip.md#run-them), a `djugular.Background` too: put `Copying` before it in `main`, so it copies what the last jobs wrote.

```sh
blood run -- runserver 0.0.0.0:8080 --with-worker
blood run -- runserver 0.0.0.0:8080 --with-worker --queues default,mail --worker-concurrency 4
```

On `SIGINT` or `SIGTERM`, djugular shuts down in order:

1. Flips `/readyz` to `503` while still accepting connections for a short readiness window (300 ms), so a load balancer's probe sees the `503` instead of a refused connection. Then it stops accepting new HTTP connections and drains in-flight requests.
2. Signals `capillary` mail loops to stop, then `djugular.Background`: `Alongside` stops its `drip` workers and waits for active jobs to finish.
3. Then the `djugular.Background` beneath it stops, so `bloodbank` copies the final WAL changes written by draining jobs before the process exits.

## Cold-boot SQLite restore (`bloodbank.restore_if_missing`)

Never open SQLite before restoring: `sql.sqlite.Open` creates an empty file before the `provide` body runs. Place `djugular.bloodbank.Backups(path, opts)` before `sql.sqlite.Open` (with `djugular.bloodbank.Copying` after it), or call `djugular.bloodbank.restore_if_missing(path, opts)` before `provide`:

```blood
pub fn restore_before_open(db_path: str, bucket: djugular.storage.Bucket) needs { djugular.Host, djugular.Workers } fails { djugular.Error } {
    let _ = djugular.bloodbank.restore_if_missing(db_path, .{ to: .S3(bucket.clone()) })?
}
```

`restore_if_missing` restores into a temporary file of its own beside `db_path`, fsyncs, and links it into place, which never writes over a file that appeared meanwhile. If a copy in the middle of the backups is missing, it fails rather than restore the older part before the gap. It refuses to boot if `db_path` already exists as a blank database while real backups exist in the bucket (catching accidental `Open`-before-restore ordering), and it fails closed on network, auth, or corrupt-backup errors so a bucket outage can never boot an empty database and overwrite good backups.

For standalone CLI restores in entrypoint scripts, `transfusion` accepts `--if-missing`, which does nothing if the file is there already (also with `--at`):

```sh
blood run -- transfusion /data/camp.db --if-missing
```

## AWS Lambda (`djugular.lambda`)

For Tier 3 serverless, compile a Lambda entrypoint binary named `bootstrap` and call `djugular.lambda.serve()` instead of `runserver`:

```blood
pub fn lambda_main() needs { djugular.Host, djugular.Workers, djugular.Website } fails { djugular.Error } {
    djugular.lambda.serve()?
}
```

`djugular.lambda.serve()` reads `AWS_LAMBDA_RUNTIME_API`, polls `/2018-06-01/runtime/invocation/next`, translates each API Gateway HTTP API v2 or Lambda Function URL JSON event into a `djugular.Website` request, and posts the response to `/invocation/{id}/response` (or `/invocation/{id}/error` on failure).

It preserves `rawPath` and `rawQueryString` (including repeated query parameters), strips non-`$default` API Gateway stage prefixes, joins incoming `cookies` into `Cookie`, splits outgoing `Set-Cookie` headers back into the Lambda `cookies` array, and base64-decodes/encodes binary request and response bodies (`image/*`, `application/octet-stream`, `font/*`, `application/pdf`, `application/zip`, gzip, brotli). In tests, call `djugular.lambda.handle_event(event_json)` directly inside `provide { ... }` with no AWS credentials or network calls.

`lambda` refuses native SQLite and in-process `drip` workers. Use PostgreSQL and run migrations as a separate release step, never on cold start.

`deploy env push lambda` stores each secret as an SSM `SecureString` named `/<app>/<NAME>`, piping the value on stdin to `aws ssm put-parameter --value file:///dev/stdin` so it never appears in any process's arguments. CloudFormation can't resolve `ssm-secure` references in Lambda environment variables, so `template.yaml` gives the function read access (`SSMParameterReadPolicy`) and each parameter's name as `<NAME>_SSM_PARAMETER`, not its value. `djugular.lambda` doesn't fetch SSM parameters yet: read them at startup (for example with the AWS Parameters and Secrets Lambda Extension) before `read_env`.

## Build-time asset embedding (`deploy embed`)

Generate a self-contained Blood module from your templates, collected static files, and compiled translations so Lambda bundles or minimal containers need no runtime filesystem:

```sh
blood run -- deploy embed \
  --templates src/camp/templates \
  --static src/camp/staticfiles \
  --locale locale \
  --namespace camp.assets \
  --out src/camp/embedded_assets.blood
```

> [!NOTE]
> The generated module exposes the bundled files as Blood data, but `static.blood` doesn't serve its static files automatically yet; templates and catalogs still need wiring in `main`.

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

## Cloudflare Workers Wasm (`djugular.edge`) — Experimental Scaffolding

> [!WARNING]
> **Experimental scaffolding:** `djugular.edge` compiles against `wasm32-unknown-unknown` with zero POSIX/SQLite imports and runs offline tests through `djugular.edge.MemoryBindings`, and `deploy init cloudflare-workers` generates starter `wrangler.jsonc`, `worker/index.ts`, and `deploy/build-wasm.sh` files. Live Cloudflare Workers JSPI host bindings and the `djugular_fetch` cdylib export are not yet wired end-to-end for production `wrangler deploy`. Use `cloudflare-containers` for live deployments on Cloudflare.

For Tier 4 edge WebAssembly isolates, `djugular.edge` replaces POSIX and WASI runtime layers with host-imported Worker bindings (`djugular.edge.Bindings`), so the compiled `wasm32-unknown-unknown` module has zero POSIX filesystem or SQLite imports:

| Layer or function | Role |
|---|---|
| `djugular.edge.Clock`, `Random`, `Console` (with `std.sys.MemFs()`) | Satisfy `djugular.Config` and `djugular.Serve` without WASI clock, `getentropy`, or POSIX file calls |
| `djugular.edge.D1("DB")` | Implements `sql.Db` (`Dialect.Sqlite`) over `Bindings.d1_query`, running `hemorm` queries without linking `sql.sqlite`. Multi-statement `begin`/`commit`/`rollback` fail closed with `sql.Error.Transaction` because D1 is non-interactive |
| `djugular.edge.Kv("CACHE")` | Implements `djugular.cache.Cache` (not atomic `Counters`) over Workers KV. Workers KV has no bulk delete, so `Cache.clear()` fails with `djugular.Error.Broken` |
| `djugular.edge.R2("MEDIA")` | Implements `djugular.storage.ObjectStore` over Cloudflare R2 |
| `djugular.edge.handle_fetch(req_json)` | Parses the Worker shim's JSON fetch envelope and returns the JSON response envelope, preserving repeated headers (`Set-Cookie`) and binary bodies |

Test edge handlers, D1 queries, KV caches, and R2 objects offline with `djugular.edge.MemoryBindings`:

```blood
pub fn edge_request(req_json: str) -> str needs { djugular.Website } fails { djugular.Error } {
    djugular.edge.handle_fetch(req_json)?
}
```

> [!NOTE]
> Linking a `wasm32-unknown-unknown` cdylib (`--emit cdylib`) requires `wasm-ld` (`brew install lld` or `BLOOD_WASM_LD`). Bridging async JS Worker bindings (`D1`, `KV`, `R2`, `fetch`) into synchronous Wasm imports uses WebAssembly JSPI in the generated `worker/index.ts` shim. If you need native SQLite, Argon2id password hashing without tight isolate CPU limits, interactive SQL transactions, or SSE/WebSockets on Cloudflare's network, use `cloudflare-containers` instead.

## Writing a custom platform plugin

Third-party plugins (like `django-simple-deploy`'s `dsd-*` packages) are Blood layers wrapping `djugular.deploy.Platforms`. Because plugins are layers, they accept typed configuration arguments and chain onto `djugular.deploy.Builtins`:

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

Register your plugin layer in `main` around `djugular.deploy.manage(manifest)`:

```blood
pub fn main_with_hetzner() needs { djugular.Host, djugular.Workers, djugular.deploy.Platforms } fails { djugular.Error } {
    provide { HetznerBox("cx22") } {
        if djugular.deploy.manage(camp_manifest())? { return }
    }
}
```

## Testing plugins and plans in memory

Planning, file reconciliation, and step execution are all testable without touching disk or spawning subprocesses:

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

`djugular.deploy.run_plan_in_memory(plan, secrets)` runs a `DeployPlan` against an in-memory runner, checks stdin secret delivery, and returns every recorded step and redacted log line so you can assert no secret value ever appears in arguments or logs.
