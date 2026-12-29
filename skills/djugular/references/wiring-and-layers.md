# Wiring, Settings, and Layers

Open when wiring `main`, `Settings`, `App`, `Urls`, `@derive(djugular.Serve)`, pre-boot CLI hooks, or custom Blood layers.

## Canonical `main` Order

Run pre-boot commands (`djugular.env.manage`, `djugular.deploy.manage`) *before* `djugular.env.read()` and before opening a database. Place `bloodbank.Backups` *before* `sql.sqlite.Open` so cold-boot restores run before SQLite creates an empty file. Optional packages (`djugular.auth`, `djugular.deploy`, `djugular.bloodbank`, `djugular.tourniquet`, `djugular.morgue`, `djugular.files`, `djugular.storage`, `djugular.capillary`, ...) are separate `Dep`s; the ones with commands get a `manage` call before `djugular.manage()?`. `djugular.Host` doesn't include deploy targets: list `djugular.deploy.Platforms` in `main`'s `needs` and `main` wires `djugular.deploy.Builtins`:

```blood
pub fn main() needs { djugular.Host, djugular.deploy.Platforms } fails { djugular.Error, djugular.env.Error, sql.Error } {
    let manifest = camp_manifest()
    if djugular.env.manage<CampEnv>()? { return }
    if djugular.deploy.manage(manifest)? { return }

    let env: CampEnv = djugular.env.read()?
    let settings = build_settings(env)
    provide {
        djugular.Config(settings)
        djugular.Workers
        // Optional: djugular.bloodbank.Backups("camp.db", .{ to: .S3(bucket) })  // MUST precede sql.sqlite.Open
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        // Optional: djugular.bloodbank.Copying  // runserver's djugular.Background: copies what Backups names
        djugular.templatelet.Dir("templates")
        // Optional: djugular.capillary.Sender(way, from: "Camp <office@example.com>"), djugular.capillary.Draining  // mail; Draining sends send_later's queue in runserver
        // ...with djugular.capillary.ErrorReports(["admin@example.com"]) (500 letters) or djugular.capillary.NoErrorReports, which Draining needs
        // ...and djugular.auth.Letters (with auth) or djugular.capillary.NoLetters: Draining asks its LetterBuilder for account mail
        // Optional: djugular.auth.Defaults, djugular.auth.Middleware  // users and sessions; Defaults = NoSignInProviders, NoSecondStep, DefaultAccountHook, NoBearerTokens, DefaultConfig
        // ...and djugular.auth.Configured(.{ login_redirect_url: "/camp/" })  // auth's settings (djugular.auth.Options), on top of Defaults
        // Optional: djugular.tourniquet.Database
        // Optional: djugular.cache.Memory(.{}), djugular.cache.Fragments  // Fragments: {% cache %} in templates
        // Optional: djugular.files.Dir("media"), djugular.files.Serve, djugular.files.Links  // store; /media/ + signed URLs; {{ file_url() }} (after templates)
        // Optional: djugular.ribosome.Configured(camp_languages()), djugular.ribosome.Compiled  // the site's djugular.Translator
        // Optional: djugular.vite.Assets(.{ entry: "frontend/app.tsx" }), djugular.vite.Dev  // and `if djugular.vite.manage()? { return }` before djugular.manage()
        // Optional: djugular.inertia.Config(layout: "app.html"), djugular.inertia.NoShared, djugular.inertia.Registered([ShowIncident.page()])
        // Optional: djugular.drip.Database, djugular.drip.Registered(.{ jobs: CampJob.specs() }), CampWorker
        // Optional: djugular.morgue.Registered(admins())  // what the admin shows (a djugular.morgue.Registry, also listed in inspect)
        // Optional: djugular.drip.Alongside(djugular.drip.worker_options())  // runserver --with-worker (after Copying)
        // Observers go BEFORE visitors.Server, which asks them about each request:
        // Optional: djugular.coroner.Sqlite("coroner.db", .{ release: "v1" }), djugular.coroner.IdentityScrubber, djugular.coroner.Capture
        // Optional: djugular.vitals.Monitor(.{})
        // Optional: djugular.api.Tokens  // Bearer tokens + /accounts/tokens/ (a djugular.auth.BearerTokens; replaces Defaults' NoBearerTokens, so list Defaults' other four)
        // ...with djugular.api.Configured(.{ enabled: true, scopes: Scope.specs() }) or djugular.api.DefaultConfig  // djugular.api.TokenOptions
        // Optional: djugular.api.Docs    // /openapi.json + /docs/ in debug (an Observer)
        visitors.Server
        // Wrappers around Website go AFTER visitors.Server:
        // djugular.RateLimit(.{ path: "/api/", max: 60, window_secs: 60 })
        // djugular.Cors(.{ origins: ["https://app.example.com"], paths: ["/api/"] })
    } {
        // Optional: if djugular.bloodbank.manage()? { return }            // backups, transfusion
        // Optional: if djugular.capillary.manage()? { return }            // sendtestemail + runserver/check site_url check
        // Optional: if djugular.morgue.manage()? { return }               // runserver/check admin (Registered ModelAdmin) checks
        // Optional: if djugular.tourniquet.manage(Flag.specs())? { return } // tourniquet/flag CLI + runserver check
        // Optional: if djugular.coroner.manage()? { return }              // coroner CLI + crash-slot recovery
        // Optional: if djugular.drip.manage()? { return }                 // runworker + runserver job checks
        // Optional: if djugular.ribosome.manage()? { return }             // makemessages, compilemessages + runserver/check i18n checks
        // Optional: if djugular.api.manage()? { return }                  // typescript + runserver/check: djugular.api.check_tokens() (TokenOptions add up, enabled needs Tokens)
        // Optional: if djugular.auth.mfa.manage()? { return }             // reset2fa; runserver/check need auth.mfa.app()
        // Optional: if djugular.auth.manage()? { return }                 // createsuperuser, changepassword, unlock; migrate + permissions; runserver/check needs auth.Middleware
        djugular.manage()?
    }
}
```

## Bundles and Mounting (`Site`, `Urls`, `visitors`)

- `djugular.Host`: machine services (`std.sys.Host`) plus default no-op layers (`NoShared`, `PrintCoroner`, `NoBackground`, `http.SseHub.None`, `NoStreams`, `NoExtras`, `NoObserver`, `JobTelemetry`, `NoTranslator`, `NoMiddleware`, `health.Healthy`). `djugular.auth`, `djugular.storage`, `djugular.files`, `djugular.morgue`, `djugular.capillary`, `djugular.coroner`, `djugular.vitals`, `djugular.drip`, `djugular.cache`, `djugular.ribosome`, `djugular.vite`, `djugular.inertia`, `djugular.pulse`, and `djugular.api` are packages of their own; add each one you use to `deps`, and a test that uses them provides their services itself (tests get no service defaults).
- `djugular.Workers`: 8-worker concurrency pool (`std.tasks.PoolTasks`).
- `djugular.Web`: request-scoped bundle needed by views (`Request`, `djugular.hemorm.Db`, `djugular.templatelet.Templates`, `Configuration`, `Shared`, `djugular.telemetry.Telemetry`, `Observer`, `Translator`, `Middleware`, `Readiness`). It has nothing from `djugular.auth`: a function that mounts `djugular.auth.Accounts` or `Logins` (and the `@derive(djugular.Serve)` function) also lists `djugular.auth.SignInProviders, djugular.auth.SecondStep, djugular.auth.AccountHook, djugular.auth.BearerTokens`, and `djugular.morgue.AdminViews` needs `djugular.auth.AccountHook` and `djugular.morgue.Registry`. The Serve derive only expands `djugular.Web` and `djugular.Workers`, so write those services out rather than a bundle. `djugular.Translator` picks each request's language and translates templates (`NoTranslator`: English, untranslated; `djugular.ribosome.Compiled`/`Memory(..)` are translators), so `ribosome.locale()`, `say`, and `gettext` need only `djugular.Web`. `djugular.telemetry.Telemetry` is what the request records (breadcrumbs, tags, SQL trail, trace) for observers such as `coroner.Capture` and `vitals.Monitor`; it lives in the `djugular.telemetry` package, so code that names it adds that `Dep`. Optional packages' services aren't in it: a view that checks flags lists `djugular.tourniquet.Switches` in `needs` too, a view that queues jobs lists `djugular.drip.Queue`, a view that caches lists `djugular.cache.Cache`, a view that saves or links uploads (and `djugular.morgue.AdminViews`) needs `djugular.files.Storage`, and so does the `@derive(djugular.Serve)` function. Provide `djugular.cache.WatchCache` inside that function (next to `Urls, Site.App`) so vitals sees cache operations; it needs each request's own `Telemetry`.

Mount app services into a root `Site` service and wrap with `@derive(djugular.Serve)`:

```blood
@derive(djugular.Views)
pub service Site {
    @http.mount(path: "/camp")
    fn camp(mut r: http.At<Incidents.Routes>) -> http.Response
    @http.mount(path: "/accounts")
    fn accounts(mut r: http.At<djugular.auth.Accounts.Routes>) -> http.Response
    @http.mount(path: "/admin")
    fn admin(mut r: http.At<djugular.morgue.Admin.Routes>) -> http.Response
}

layer Urls: Site needs { djugular.Web, djugular.auth.SignInProviders, djugular.auth.SecondStep, djugular.auth.AccountHook, djugular.auth.BearerTokens, djugular.auth.Config, djugular.capillary.Mailer } {
    fn camp(mut r: http.At<Incidents.Routes>) -> http.Response {
        provide { IncidentViews } { Incidents.handle(mut r) }
    }
    fn accounts(mut r: http.At<djugular.auth.Accounts.Routes>) -> http.Response {
        provide { djugular.auth.AccountsViews } { djugular.auth.Accounts.handle(mut r) }
    }
    fn admin(mut r: http.At<djugular.morgue.Admin.Routes>) -> http.Response {
        provide { djugular.files.Disabled, djugular.morgue.AdminViews } { djugular.morgue.Admin.handle(mut r) }  // or a real store in main
    }
}

@derive(djugular.Serve)
fn visitors(mut req: http.Request) -> http.Response needs { djugular.Web, djugular.auth.SignInProviders, djugular.auth.SecondStep, djugular.auth.AccountHook, djugular.auth.BearerTokens, djugular.auth.Config, djugular.capillary.Mailer } {
    provide { Urls, Site.App } { http.App.handle(mut req) }
}
```

## App Registration Order

List built-in apps in `Settings.apps` before project apps (especially `djugular.auth.app()` before `djugular.morgue.app()`):

```blood
apps: [
    djugular.auth.app()
    djugular.morgue.app()
    djugular.capillary.app()   // if using send_later / Accounts
    djugular.drip.app()        // if using background jobs
    djugular.tourniquet.app()  // if using feature flags (djugular.tourniquet package)
    djugular.cache.app()       // if using cache.Database
    djugular.api.app()         // if using Bearer tokens or PATs (with djugular.api.Tokens)
    camp.app()
]
```

## Overriding Layers Without `ambiguous_provider`

Never put `djugular.Host` and a replacement for one of its bundled services in the same `provide { ... }` block. Always nest:

```blood
provide { djugular.Host } {
    provide {
        djugular.Config(settings)
        djugular.hemorm.Memory
        djugular.tourniquet.Rules(rules)
    } {
        // inner layers win cleanly
    }
}
```

## Custom Layers Instead of Signals

- **Per-request hooks from a package:** wrap `djugular.Middleware` (`names`, `request`, `response`, `variable`), as `djugular.auth.Middleware` does. Each op gets a `djugular.Visiting`; `provide { djugular.Request.Again(visiting) } { .. }` makes it the request, and `djugular.visiting()` returns what to keep in the `djugular.Visited`.
- **Database rules (soft delete, multi-tenancy, audit hooks):** wrap `djugular.hemorm.Db` with a layer needing `djugular.hemorm.Db` and override `run` / `execute`.
- **Error reporting:** wrap `djugular.Coroner` and provide before `visitors.Server`.
- **Template globals:** implement `djugular.Shared` and provide inside `visitors` before `Urls`.
- **Readiness checks (`/readyz`):** wrap `djugular.health.Readiness` and chain `djugular.health.Readiness.check()?`.
