# The 31 Packages

Open when adding a djugular package to an app, or when the compiler says a service isn't provided.

Every package is one Blood namespace in `src/<name>/`, listed in `workspace.blood`. To use one, do each step in its row, and skip the steps marked `—`:

1. **Dep:** add it to `deps` in `package.blood`.
2. **App:** add `<pkg>.app()` to `Settings.apps`, then run `migrate`.
3. **Provide:** add its layers to the `provide` block in `main`.
4. **Manage:** add `if <pkg>.manage()? { return }` before `djugular.manage()?`.
5. **Needs:** list its services in the `needs` of each view or `Urls` layer that uses them, and of the `@derive(djugular.Serve)` function (`visitors`). The Serve derive expands only `djugular.Web` and `djugular.Workers`.

Caps for each `Dep`: `[.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty]` (except `djugular.templatelet`, which needs no caps). For standalone apps outside this workspace, add each package with `blood pkg add github:joshuadavidthomas/djugular --branch=main --path=src/<name> --name=<name> --caps=Clock,Env,Fs,Net,Process,Random,Scheduler,Stdio,Tty` and paste the printed `Grant` lines before running `blood pkg lock`. Inside this workspace, copy from [examples/camp/package.blood](../../../examples/camp/package.blood).

## Core

| Package | App | Provide in `main` | Manage | Needs |
|---|---|---|---|---|
| `djugular` | — | `tls.Unaudited`, `djugular.Config(settings)`, `djugular.Workers`, `visitors.Server`; `main` needs `djugular.Host` | `djugular.manage()?`, always last | `djugular.Web` |
| `djugular.env` | — | — (add `Dep` when calling `djugular.env.*` directly) | `djugular.env.manage<E>()` before `djugular.env.read()` | — |
| `djugular.telemetry` | — | — (`Host` has `JobTelemetry`; Serve gives each request its own) | — | `djugular.telemetry.Telemetry`, only outside views (jobs, tests); add the `Dep` then |
| `djugular.templatelet` | — | `djugular.templatelet.Dir("templates")` | — | in `djugular.Web` |
| `djugular.hemorm` | — | `sql.sqlite.Open(path, readers: 4)` + `djugular.hemorm.Sql`, `crypto.Unaudited` + `djugular.hemorm.Postgres(url)`, `Turso(url, token)` + `Sql`, or `NeonHttp(url)` + `Sql` | — | in `djugular.Web` |
| `djugular.bloodline` | — | — | — (`djugular.manage()` runs migrations) | — |
| `djugular.intake` | — | — | — | — |

## Users and Admin

| Package | App | Provide in `main` | Manage | Needs |
|---|---|---|---|---|
| `djugular.auth` | `auth.app()`, first | `Defaults`, `Configured(..)` (optional), `Middleware`, and `Letters` with mail | `auth.manage()`, last before `djugular.manage()` | mounting `Accounts`/`Logins`: `djugular.auth.SignInProviders, SecondStep, AccountHook, BearerTokens, Config`. Calling `user()`/`login_required()`: `djugular.auth.Config` |
| `djugular.auth.social` | `social.app()`, after auth | `Live([Provider.github(..), ..])`, `Enabled`, `DefaultHook` (after `auth.Defaults`; needs an `http.Client`) | — | auth's five, plus `djugular.auth.social.Providers, djugular.auth.social.Hook` |
| `djugular.auth.mfa` | `mfa.app()`, after auth | `DefaultConfig` or `Configured(..)`, then `Enabled` (after `auth.Defaults`) | `mfa.manage()` (`reset2fa`) | auth's five, plus `djugular.auth.mfa.Config` |
| `djugular.morgue` | `morgue.app()`, after auth (bundles `djugular.ui` assets & templates) | `Registered(admins())`; a files store, or `djugular.files.Disabled` beside `AdminViews` | `morgue.manage()` | `djugular.morgue.Registry, djugular.auth.AccountHook, SecondStep, Config`, plus `djugular.files.Storage` when the store is in `main` |
| `djugular.api` | `api.app()` | `Tokens` + `Configured(..)` or `DefaultConfig`, and `Docs`. `Tokens` replaces `Defaults`' `NoBearerTokens`, so list the other four | `api.manage()` (`typescript`) | `djugular.auth.Config` for `require_scope`; `djugular.api.Config` for `create_pat` |

## Everything Else

| Package | App | Provide in `main` | Manage | Needs |
|---|---|---|---|---|
| `djugular.capillary` | `capillary.app()` | `Sender(way, from: ..)`, `Draining`, `ErrorReports([..])` or `NoErrorReports`, and `auth.Letters` or `NoLetters` | `capillary.manage()` (`sendtestemail`) | `djugular.capillary.Mailer` (for `Accounts`, `TwoFactor`, `send_later`) |
| `djugular.drip` | `drip.app()` | `Database` (or `Immediate`), `Registered(setup)`, your `Worker` layer, `Alongside(worker_options())` for `--with-worker` | `drip.manage()` (`runworker`) | `djugular.drip.Queue` |
| `djugular.cache` | `cache.app()`, for the `Database` backend | a backend (`Memory(.{})`, `Database`, `RespStore`, `Memcached`, `CloudflareKv`, `Disabled`), `Fragments` after templates; `WatchCache` inside `visitors` | — | `djugular.cache.Cache` |
| `djugular.storage` | — | — (`Bucket` for files, bloodbank and `S3`) | — | — |
| `djugular.files` | — | a store (`Dir("media")`, `S3(..)`, `Memory`), then `Serve`; `Links` after templates | — | `djugular.files.Storage` |
| `djugular.tourniquet` | `tourniquet.app()` | `Database` (or `DatabaseWith`), `Registered(Flag.specs())` | `tourniquet.manage(Flag.specs())` | `djugular.tourniquet.Switches` |
| `djugular.ribosome` | — | `Configured(setup)`, `Compiled` | `ribosome.manage()` (`makemessages`, `compilemessages`) | — (`djugular.Translator` is in `djugular.Web`) |
| `djugular.ui` | `ui.app()` (no migrations) | — | `ui.manage([stories])` (`ui list`, `ui publish`, `ui docs`) | Optional `DocsViews` / `DocsViewsWith(stories)` when mounting `djugular.ui.Docs` (debug-only) |
| `djugular.vite` | — | `Assets(.{ entry: "frontend/app.tsx" })`, `Dev` | `vite.manage()` (`build`) | `visitors`: `djugular.vite.Runtime` |
| `djugular.inertia` | — | `Config(layout: "app.html")`, `NoShared`, `Registered([..])` | — | views and `Urls`: `djugular.inertia.Web`; `visitors`: `djugular.inertia.Setup, djugular.inertia.Shared, djugular.vite.Runtime` |
| `djugular.pulse` | — | `http.SseHub.Memory(..)`, `MemoryBroker()`, socket layers + a `Sockets` layer (or `NoSockets`), `Live`, `Registered(streams: .., sockets: ..)` | — | — |
| `djugular.coroner` | — | `Sqlite(path, .{ .. })`, `IdentityScrubber`, `Capture`, all before `visitors.Server` | `coroner.manage()` | — |
| `djugular.vitals` | — | `Monitor(.{})` before `visitors.Server`; `Profiler` in tests | — | — |
| `djugular.bloodbank` | — | `Backups(path, to: ..)` before `sql.sqlite.Open`, `Copying` after it | `bloodbank.manage()`, first | — |
| `djugular.deploy` | — | — (`Platforms` defaults to `Builtins`) | `deploy.manage(manifest)` before `env.read()` | `main`: `djugular.Workers, djugular.deploy.Platforms` |
| `djugular.lambda` | — | `SsmEnv(load_ssm_env()?)` before `djugular.env.read()` when using `<NAME>_SSM_PARAMETER` | — | call `djugular.lambda.serve()?` in place of `runserver` |
| `djugular.edge` | — | `WasmHost`, `WasmBindings` (or `MemoryBindings` in tests), `Clock`, `Random`, `Console`, `Env`, `D1(..)`, `Kv(..)`, `R2(..)` (needs `allow_ffi: true` on `Dep`) | — | `@export("djugular_fetch")` in a separate Wasm package calls `djugular.edge.dispatch_wasm(req)` |
| `djugular.feeds` | — | — (pure functions) | — | — |
| `djugular.specimens` | — | — (`deps` or `test_deps`) | — | — |

## Order Inside `main`

- Before `provide`: `djugular.env.manage<E>()`, `djugular.deploy.manage(manifest)`, then `djugular.env.read()`.
- In `provide`: `bloodbank.Backups` comes before `sql.sqlite.Open`. Templates come before `cache.Fragments`, `files.Links` and your template filters. `coroner.Capture`, `vitals.Monitor` and `api.Docs` are observers and come before `visitors.Server`. `RateLimit` and `Cors` wrap the site and come after it.
- In the body: `bloodbank.manage()` first, `auth.manage()` last (it answers `migrate`), then `djugular.manage()?`.
