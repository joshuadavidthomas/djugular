# Auth, Admin, Environment, Mail, Jobs, Cache, Files, Flags, Errors, and Deploy

Open when configuring `auth`, `auth.social`, `auth.mfa`, the `morgue` admin, `api` tokens, `env` secrets, `capillary` mail, `drip` jobs, `cache`, `files`, `tourniquet` flags, `coroner`, or `deploy`. Each package's `Dep`, `app()`, layers, `manage()` and `needs` are in [packages.md](packages.md); this page covers how to use them.

## Users and Sessions (`djugular.auth`)

- In `main`: `djugular.auth.Defaults`, then `djugular.auth.Configured(.{ login_redirect_url: "/camp/" })` to change its settings, `djugular.auth.Middleware`, and `djugular.auth.Letters` when the site sends mail. `runserver` and `check` refuse to start without `Middleware`.
- Its settings are `djugular.auth.Options`, not `djugular.Settings`: `login_url`, `login_redirect_url`, `password_reset_timeout`, `confirm_email`, `admin_second_step`, and `account` (`AccountOptions`: `signup`, `email_login`, `lockout`, `impersonation`, `security_alerts`). Core `Settings` keeps `trust_proxy_headers` (vitals, `RateLimit`, lockouts) and `session_touch_secs`.
- Mount `djugular.auth.Accounts` at `/accounts` with `AccountsViews` (needs `djugular.capillary.Mailer`), or `djugular.auth.Logins` with `LoginsViews` for a site without mail.
- Guards in views: `djugular.auth.user()?`, `login_required()?`, `permission_required("camp.change_incident")?`, `second_step_required()?`, `fresh_auth_required(300)?`, `auth_required(djugular.auth.AuthPolicy { .. })?`. Anything that asks who's logged in (these, `djugular.api.require_scope`, `djugular.tourniquet.from_request`, `djugular.pulse.ws_user`) needs `djugular.auth.Config`.
- Sessions are `djugular.Session` rows in core; `auth.app()` makes their table. `djugular.auth.manage()` runs `migrate` and then makes permissions for new models.

## Social Login (`djugular.auth.social`)

- Provide `djugular.auth.social.Live([Provider.github(id, secret), Provider.google(..), Provider.oidc(name, issuer, id, secret)])`, `Enabled` and `DefaultHook` after `auth.Defaults`. Providers also include `gitlab`, `microsoft(tenant, ..)` and `apple(..)`. Every secret is a `djugular.env.Secret`.
- Mount `djugular.auth.social.Social` at `/accounts/social` with `SocialViews`. `Urls` and `visitors` add `djugular.auth.social.Providers, djugular.auth.social.Hook` to auth's five.
- An address that already belongs to a `User` is never linked by itself: the person logs in first, then links the site at `/accounts/social/`. Write your own `Hook` in place of `DefaultHook` to act on logins. In tests, provide `Fake(providers, exchanges)` in place of `Live`. See [docs/social.md](../../../docs/social.md).

## Two-Factor and Passkeys (`djugular.auth.mfa`)

- Provide `djugular.auth.mfa.DefaultConfig` or `Configured(.{ issuer: "Camp Redwater" })` (a `djugular.auth.mfa.Options`: `issuer`, `rp_id`, `origins`, `allow_passkey_login`, attempt limits), then `Enabled`, after `auth.Defaults`. `Enabled` replaces `NoSecondStep`.
- Mount `djugular.auth.mfa.TwoFactor` at `/accounts/two_factor` with `TwoFactorViews` (needs `djugular.capillary.Mailer`). `Urls` and `visitors` add `djugular.auth.mfa.Config` to auth's five. `mfa.app()` ships `/static/auth/passkeys.js`.
- `admin_second_step` stays in `djugular.auth.Options`. `djugular.auth.SecondStep` is the hook core asks, so social and mfa never depend on each other. See [docs/mfa.md](../../../docs/mfa.md).

## Admin (`djugular.morgue`)

- Provide `djugular.morgue.Registered(admins())`, where `admins()` returns a `Vec<djugular.morgue.ModelAdmin>`. Built-in lists: `djugular.morgue.auth_admins()`, `capillary_admins()`, `api_admins()`, `djugular.auth.social.admins()`, `djugular.auth.mfa.admins()`, `djugular.drip.admins()`, `djugular.tourniquet.admins()`. Join them with `append_cloned`; a later entry for a model replaces an earlier one, and each model's app must be in `Settings.apps`.
- Name columns with `Incident.fields().title.name()` so they're compile-checked.
- Mount `djugular.morgue.Admin` at `/admin` with `AdminViews`, which needs `djugular.files.Storage`: provide a store in `main`, or `djugular.files.Disabled` beside `AdminViews`. Tests that call `djugular.morgue.check()` provide `Registered(..)` too.

## API Tokens (`djugular.api`)

- `djugular.api.Tokens` is a `djugular.auth.BearerTokens` and replaces `Defaults`' `NoBearerTokens`, so list `NoSignInProviders`, `NoSecondStep`, `DefaultAccountHook` and `DefaultConfig` instead of `Defaults`. Give it `djugular.api.Configured(djugular.api.TokenOptions { enabled: true, scopes: Scope.specs() })`, or `DefaultConfig`.
- `djugular.api.manage()` runs `typescript`, and before `runserver`/`check` runs `check_tokens()`.
- Scopes, `require_scope` and OpenAPI: [views-apis-inertia.md](views-apis-inertia.md#forms-and-api-schemas).

## Environment and Secrets (`djugular.env`)

- Comes with `djugular`; no `Dep`. Its failures are `djugular.env.Error`, which `main` lists beside `djugular.Error`.
- Derive `djugular.env.Env` on a struct. Wrap secrets in `djugular.env.Secret` (or `Option<djugular.env.Secret>`); mark browser-safe fields `@djugular.env.Env(public: true)`.
- In `main`: `if djugular.env.manage<CampEnv>()? { return }`, then `let env: CampEnv = djugular.env.read()?`. Pass `env_secrets: env.secrets()` to `Settings` to turn on Secret Guard (blocks secrets in text responses and headers; scrubs coroner and vitals). Tune it with `Settings.secret_guard: djugular.env.SecretGuard { .. }`.
- `djugular.env.read_with(|cfg, mut errors| { .. })?` adds cross-field rules. `read_options(.{ allow_exec: true })` allows `exec(..)` resolvers.

## Mail (`djugular.capillary`)

- In `main`: `djugular.capillary.Sender(way, from: "..")`, `Draining` (sends the `send_later` queue during `runserver`), `ErrorReports(["admin@example.com"])` or `NoErrorReports`, and a `LetterBuilder`: `djugular.auth.Letters` with auth, else `djugular.capillary.NoLetters`. Set `site_url` in `Settings`.
- Use `send_later(.{ .. })?` in views and inside `djugular.hemorm.atomic`; `send(.{ .. })?` only in commands and jobs. Tests: `djugular.capillary.Memory` and `outbox()`; `deliver_mail()` also needs a `LetterBuilder`.

## Background Jobs (`djugular.drip`)

- Derive `std.Json` and `djugular.drip.Job` on job structs (pass IDs, not rows), group them in a `@derive(djugular.drip.Jobs)` enum, and implement `djugular.drip.Worker`.
- In `main`: `djugular.drip.Database` (or `Immediate`), `djugular.drip.Registered(djugular.drip.Setup { jobs: CampJob.specs(), schedules: [djugular.drip.cron(..)], retain_days: 7 })`, and your worker layer.
- Queue with `enqueue`, `job(..).in_secs(..)`, `chain` or `batch`; these need `djugular.drip.Queue` and `djugular.telemetry.Telemetry` (views have the latter in `djugular.Web`). A worker that calls `ctx.heartbeat()` needs `djugular.Configuration`.

## Cache (`djugular.cache`)

- Derive `djugular.cache.Key` (`template`, `ttl`, `version`, `tags`). Read with `djugular.cache.fetch(key, || { .. })?` (coalesces misses), invalidate after commit with `invalidate_tags(key)?`, and cache public views with `djugular.cache.page(..)`.
- Atomic `add`/`incr` need `djugular.cache.Counters`: `Memory`, `Database`, `RespStore` and `Memcached` have it; `CloudflareKv` and `Disabled` don't. `clear()` fails on `CloudflareKv` and `edge.Kv` (Workers KV has no bulk delete).
- `{% cache %}` needs `Fragments`; never put `csrf_input` or `csrf_token` inside it.

## Uploads (`djugular.files`)

- Derive `djugular.files.Policy` (`folder`, `max_bytes`, `allow`, `visibility`, `naming`, `store`). Check in memory with `check<P>`, stage writes (`let s = djugular.files.stage(); defer s.cleanup(); ..; s.commit()`), and link with `url_for<P>(key)?`. Large files: `begin_upload<P>` then `finish_upload<P>`.
- `Serve` answers `/media/`, `/__files/signed/` and `PUT /__files/upload/`. `djugular.Request.file(..)` and `djugular.Upload` are in core. Public local URLs live under `Settings.media_url` (`/media/`).

## Feature Flags (`djugular.tourniquet`)

- Derive `Eq, Show, djugular.tourniquet.Flags` on a unit enum (`description`, `default_on`, `expose`, `key`). `manage(Flag.specs())` runs the `tourniquet`/`flag` CLI and, before `runserver`, fails if `Database` is missing or keys collide.
- Check with `is_on(Flag.X)?`, `require(Flag.X)?` (404 when off), `is_on_for(Flag.X, Context.entity("cabin", id))?`, or `Context.user(user)?` in jobs. Pass `active_exposed<Flag>()?` to templates or Inertia.
- Emergency stop: `blood run -- tourniquet <flag> kill` (`killed` beats every rule and `default_on`). Tests: `Rules(..)`, `AllOn`, `AllOff` or `Disabled`.

## Error Tracking (`djugular.coroner`)

- `Sqlite("coroner.db", .{ release: env.release, test_helper: "ask" })` keeps its own WAL file, apart from the app database. Stack your own `Scrubber` on `IdentityScrubber`.
- `Capture` is a `djugular.Observer`: with it, each request gets its own `djugular.telemetry.Telemetry` and a value-free SQL trail. Record context with `crumb`, `tag`, `extra`, or `with_scope { mut s => .. }`.
- For Sentry, GlitchTip or Bugsink, nest `provide { djugular.coroner.Sentry(..), visitors.Server } { .. }` inside the block with `Sqlite` and `Capture`. Only reports Sentry can't take stay local, unless `forward: true`.
- Triage: `blood run -- coroner list --json`, `show <id> --json` (with `untrusted` data quarantined), `repro <id> --json`, `verify <id> --test "<name>" --json`, `resolve <id> --test "<name>" --note ".."` (or `--unproven`).

## Deployment (`djugular.deploy`, `djugular.lambda`, `djugular.edge`)

- Build a `djugular.deploy.Manifest` with `env_schema: .Some(CampEnv.schema())`, call `djugular.deploy.manage(manifest)` before `djugular.env.read()`, and `check_manifest(manifest)` once `Config` is provided.
- Targets: `vps`, `docker`, `fly`, `kamal`, `cloudflare-containers`, `lambda`, `cloud-run`, `cloudflare-workers`. `cloudflare-workers` is verified live on Cloudflare Workers via `cf deploy --prebuilt`; the other seven targets are tested offline only, so read their generated files and run `deploy up --dry-run` first. A plugin is a layer around `djugular.deploy.Platforms`.
- `Manifest.entry`: `"main"` builds `package_dir`; anything else is qualified (`"camp.lambda_main"`). Container targets need an absolute SQLite path (default `/data/app.db`). For `.Turso` / `.NeonHttp`, provide `djugular.hemorm.Turso(url, token)` + `Sql` or `djugular.hemorm.NeonHttp(url)` + `Sql` (note: `NeonHttp` is single-statement HTTP, so interactive `atomic()` fails closed).
- `deploy env push docker|kamal` refuses on purpose (Compose reads `.env`, Kamal `.kamal/secrets`). Lambda receives `<NAME>_SSM_PARAMETER`: call `let ssm = djugular.lambda.load_ssm_env()?` and wrap `djugular.env.read()` in `provide { djugular.lambda.SsmEnv(ssm) } { ... }`.
- `deploy embed`: pass `--static static` (source dir, not `staticfiles`), then wire `embedded_static: camp.assets.static_files()`, `djugular.templatelet.Memory(camp.assets.templates())`, and `djugular.ribosome.Memory(camp.assets.po_catalogs())`.
- One binary: provide `djugular.drip.Alongside(djugular.drip.worker_options())` (after `bloodbank.Copying`), then `runserver 0.0.0.0:8080 --with-worker`. On `SIGTERM` it drains HTTP, then capillary, then drip, then the `djugular.Background` beneath.
- `/healthz` and `/readyz` match exactly and answer before `allowed_hosts`, CSRF and auth.
- Cloudflare Workers: `djugular.edge.WasmHost`, `WasmBindings`, `Clock`, `Random`, `Console`, `Env` (with `std.sys.MemFs()`), `D1`, `Kv`, `R2`, and `dispatch_wasm(req)` (or `MemoryBindings` + `handle_fetch(req_json)` in offline tests); put `@export("djugular_fetch")` and `ld_flags: ["--allow-undefined", "--export-memory"]` in a sibling Wasm package so native `blood run`/`blood test` keep working. Zero SQLite or POSIX imports.
