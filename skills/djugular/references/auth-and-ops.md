# Auth, Admin, Environment, Mail, Jobs, Cache, Files, Flags, and Deploy

Open when configuring authentication, `morgue` admin, `env` secrets, `capillary` mail, `drip` jobs, `cache`, `files`, `tourniquet` flags, or `deploy` targets.

## Auth (`djugular.auth`) and Admin (`djugular.morgue`)

- Add `djugular.auth.app()` before `djugular.morgue.app()` in `Settings.apps`. Mount `djugular.auth.Accounts` at `/accounts` (needs `capillary.Mailer`) or `djugular.auth.Logins` (no email). Mount `djugular.morgue.Admin` at `/admin` with `djugular.morgue.AdminViews`.
- View guards: `djugular.auth.user()?`, `login_required()?`, `permission_required("camp.change_incident")?`, `second_step_required()?`, `fresh_auth_required(300)?`, `auth_required(AuthPolicy { second_step: true, max_age_secs: .Some(300) })?`.
- Social login: provide `djugular.auth.SocialProviders([Provider.github(...), Provider.google(...), Provider.oidc(...)])` alongside `http.Client`. Every provider takes a `djugular.Secret` and starts fail-closed (no silent account takeover).
- Account options live in `Settings.account` (`signup`, `email_login`, `lockout`, `impersonation`, `tokens`, `security_alerts`) and `Settings.two_factor` (`issuer`, `rp_id`, `origins`, `allow_passkey_login`).
- Register models in `App.admin: [.{ model: Incident.model(), list_display: [...], search_fields: [...] }]`. Use `Incident.fields().title.name()` so column names are compile-checked.

## Environment and Secrets (`djugular.env`)

- Derive `djugular.Env` on a struct; wrap secrets in `djugular.Secret` (or `Option<djugular.Secret>`) and mark browser-safe fields `@djugular.Env(public: true)`.
- Call `if djugular.manage_env<CampEnv>()? { return }` before `djugular.read_env<CampEnv>()?` in `main`. Pass `env_secrets: env.secrets()` into `Settings` to activate runtime Secret Guard (blocks secret leaks in text responses and headers, and scrubs `Coroner` and `vitals`).
- Use `djugular.read_env_with(|cfg, mut errors| { ... })?` for cross-field rules (e.g. forbidding SQLite or `debug: true` in production).

## Email (`djugular.capillary`) and Background Jobs (`djugular.drip`)

- **Mail:** add `djugular.capillary.app()`, set `site_url`, and provide `djugular.capillary.Sender(way, from: "...")` in `main`. Use `send_later(.{ ... })?` inside views and `djugular.hemorm.atomic` transactions; use `send(.{ ... })?` only in commands or jobs. Provide `djugular.capillary.ErrorReports(["admin@example.com"])` or a custom `djugular.Coroner` layer for 500 alerts.
- **Jobs:** derive `std.Json` and `djugular.drip.Job` on job structs (pass IDs, not full rows), group them in `@derive(djugular.drip.Jobs)` enum, add the `djugular.drip` package to `deps`, provide `djugular.drip.Registered(.{ jobs: CampJob.specs(), schedules: [djugular.drip.cron(...)], retain_days: 7 })` in `main`, implement `djugular.drip.Worker`, add `djugular.drip.app()`, provide `djugular.drip.Database` (or `Immediate`), and call `if djugular.drip.manage()? { return }` before `djugular.manage()` (runs `runworker`). Queue with `enqueue`, `job(...).in_secs(...)`, `chain`, or `batch` (these need `djugular.drip.Queue` and `djugular.Telemetry`; views get the latter from `djugular.Web`). A `Worker` layer that calls `ctx.heartbeat()` needs `djugular.Configuration`; one that leaves breadcrumbs (`djugular.Telemetry.push_crumb(...)` or `djugular.coroner.crumb`) needs `djugular.Telemetry`.

## Caching (`djugular.cache`) and Uploads (`djugular.files`)

- **Cache:** add the `djugular.cache` dep; views and the `@derive(djugular.Serve)` function list `djugular.cache.Cache` in `needs`; provide `djugular.cache.Fragments` after the templates for `{% cache %}` and `djugular.cache.WatchCache` inside the Serve function for vitals. Derive `djugular.cache.Key` (`template`, `ttl`, `version`, `tags`), read/coalesce misses with `djugular.cache.fetch(key, || { ... })?`, invalidate after commit with `invalidate_tags(key)?`, and cache public views with `djugular.cache.page(...)`. Atomic `add`/`incr` require `djugular.cache.Counters` (provided by `Memory`, `Database`, `RespStore`, `Memcached`, NOT `CloudflareKv` or `Disabled`). `CloudflareKv` and `edge.Kv` `clear()` fail (Workers KV has no bulk delete).
- **Files:** derive `djugular.files.Policy` (`folder`, `max_bytes`, `allow`, `visibility`, `naming`, `store`). Validate in memory (`check<P>`), stage writes (`let s = djugular.files.stage(); defer s.cleanup(); ...; s.commit()`), and resolve URLs via `url_for<P>(key)?`. Large files use `begin_upload<P>` + `finish_upload<P>`. Provide `Dir`, `S3`, `Stores`, `FromStore`, or `Memory`. Local and in-memory public URLs live under `Settings.media_url` (default `/media/`) unless a store sets its own `url_prefix`.

## Feature Flags (`djugular.tourniquet`)

- Opt-in package: add `Dep { name: "djugular.tourniquet", ... }` to `package.blood`. Core `djugular.Host`/`djugular.Web` don't carry `Switches`.
- Derive `Eq, Show, djugular.tourniquet.Flags` on a unit enum (`description`, `default_on`, `expose`, `key`). Register `djugular.tourniquet.app()` in `Settings.apps`, provide `djugular.tourniquet.Database` in `main`, and call `if djugular.tourniquet.manage(Flag.specs())? { return }` before `djugular.manage()?` (it runs the `tourniquet`/`flag` CLI and, before `runserver`, fails if `Database` is missing or keys collide).
- Views that check flags need `{ djugular.Web, djugular.tourniquet.Switches }`, and so does the `@derive(djugular.Serve)` function. Tests: `Rules(...)`, `AllOn`, `AllOff`, or `Disabled` (no default in `test` blocks).
- Check with `is_on(Flag.X)?`, `require(Flag.X)?` (404 when off), `is_on_for(Flag.X, Context.entity("cabin", id))?`, or `Context.user(user)?` in jobs. Pass `active_exposed<Flag>()?` to templates/Inertia. `is_on`/`require`/`active_exposed` record into the request's `djugular.Telemetry` (vitals trace and coroner context); `*_for`/`decide` don't. Emergency stop: `blood run -- tourniquet <flag> kill` (`killed` overrides every rule and `default_on`).

## Error Tracking (`djugular.coroner`)

- Add the `djugular.coroner` package to `deps`. Provide `djugular.coroner.Sqlite("coroner.db", .{ release: env.release, test_helper: "ask" })`, `djugular.coroner.IdentityScrubber` (or your own `Scrubber` stacked on it), and `djugular.coroner.Capture` before `visitors.Server` in `main`, and call `if djugular.coroner.manage()? { return }` before `djugular.manage()` (runs `coroner ...` and recovers crash slots before `runserver`) (isolated WAL SQLite handle; never shares the app DB or calls `capillary.Mailer` inside the store). Add `djugular.coroner.Sentry(.{ dsn: env.sentry_dsn })` in a nested `provide` inside the one with `Sqlite`/`Capture` for external Sentry/GlitchTip/Bugsink export; set `forward: true` to also keep every report locally (otherwise only reports Sentry couldn't take are kept).
- `Capture` is a `djugular.Observer`: with it, `@derive(djugular.Serve)` gives each request its own `djugular.Telemetry` and records the value-free SQL trail (`djugular.WatchDb`). Record context with `crumb`, `tag`, `extra`, or `with_scope { mut s => ... }` (pops on success, retains on failure).
- Agent triage loop: `blood run -- coroner list --json`, `show <id> --json` (dossier with `untrusted` prompt-injection quarantine and prior resolution notes), `repro <id> --json` (honest `captured`/`missing`/`assumed` scaffold + `specimens` hints), `verify <id> --test "<name>" --json`, and `resolve <id> --test "<name>" --note "..."` (or `--unproven --note "..."`).

## Deployment (`djugular.deploy`, `djugular.lambda`, `djugular.edge`)

- Build a `djugular.deploy.Manifest` (setting `env_schema: .Some(CampEnv.schema())`), call `if djugular.deploy.manage(manifest)? { return }` before `read_env()` (with `djugular.deploy.Platforms` in `main`'s `needs`; `main` wires `Builtins`), and call `check_manifest(manifest)` after `Config`.
- Built-in targets: `vps`, `docker`, `fly`, `kamal`, `cloudflare-containers`, `lambda`, `cloud-run`, and `cloudflare-workers`. All are experimental scaffolding, tested offline but not yet verified in live cloud deployments; review generated files and `deploy up --dry-run` first. Custom plugins are layers wrapping `djugular.deploy.Platforms`.
- `Manifest.entry`: `"main"` builds `package_dir`; any other entry must be qualified (`"camp.lambda_main"`). Default SQLite path is `/data/app.db`; container targets refuse relative SQLite paths. `.Turso`/`.NeonHttp` are placeholders with no Blood driver.
- `deploy env push docker|kamal` fails on purpose: Compose reads `.env`, Kamal reads `.kamal/secrets`. Lambda gets SSM parameter names (`<NAME>_SSM_PARAMETER`), not values; read them at startup. `deploy doctor` prints install hints for missing CLIs.
- Single-binary supervision: provide `djugular.drip.Alongside(djugular.drip.worker_options())` (after `djugular.bloodbank.Copying`, if any), then `blood run -- runserver 0.0.0.0:8080 --with-worker` drains HTTP -> `capillary` -> `drip` workers -> the `djugular.Background` beneath (e.g. `Copying`) in order on `SIGTERM`.
- Health endpoints: exact-match `/healthz` and `/readyz` run before `allowed_hosts`/CSRF/auth; wrap `djugular.health.Readiness` for custom checks.
- Edge Wasm (`cloudflare-workers`): use `djugular.edge.Clock`, `Random`, `Console`, `std.sys.MemFs()`, `djugular.edge.D1`, `Kv`, `R2`, and `handle_fetch(req_json)` (zero SQLite or POSIX imports).
