# Wiring, Settings, and Layers

Open when writing `main`, `Settings`, `App`, `Urls` or `visitors`, overriding a layer, or replacing a Django signal with a layer. For what each package adds, see [packages.md](packages.md).

## `main`, in Order

Each `// Optional:` line belongs to one package; keep only the ones the app uses, in this order. [examples/camp/main.blood](../../../examples/camp/main.blood) is a working instance.

```blood
pub fn main() needs { djugular.Host, djugular.Workers, djugular.deploy.Platforms } fails { djugular.Error, djugular.env.Error, sql.Error } {
    let manifest = camp_manifest()
    if djugular.env.manage<CampEnv>()? { return }        // env schema/check/scan, before any secret is read
    if djugular.deploy.manage(manifest)? { return }      // deploy list/doctor/init/..., before SQLite opens

    let env: CampEnv = djugular.env.read()?
    provide {
        tls.Unaudited
        // Optional (PostgreSQL): crypto.Unaudited
        djugular.Config(build_settings(env))
        djugular.Workers
        // Optional: djugular.bloodbank.Backups("camp.db", to: .S3(bucket))   // before sql.sqlite.Open
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        // Optional: djugular.bloodbank.Copying
        djugular.templatelet.Dir("templates")
        // Optional: djugular.capillary.Sender(.Console, from: "Camp <office@example.com>"), djugular.capillary.Draining, djugular.capillary.NoErrorReports
        // Optional: djugular.auth.Defaults, djugular.auth.Configured(.{ login_redirect_url: "/camp/" }), djugular.auth.Middleware, djugular.auth.Letters
        // Optional: djugular.auth.social.Live(providers), djugular.auth.social.Enabled, djugular.auth.social.DefaultHook
        // Optional: djugular.auth.mfa.DefaultConfig, djugular.auth.mfa.Enabled
        // Optional: djugular.tourniquet.Database, djugular.tourniquet.Registered(Flag.specs())
        // Optional: djugular.cache.Memory(.{}), djugular.cache.Fragments
        // Optional: djugular.files.Dir("media"), djugular.files.Serve, djugular.files.Links
        // Optional: djugular.ribosome.Configured(camp_languages()), djugular.ribosome.Compiled
        // Optional: djugular.vite.Assets(.{ entry: "frontend/app.tsx" }), djugular.vite.Dev
        // Optional: djugular.inertia.Config(layout: "app.html"), djugular.inertia.NoShared, djugular.inertia.Registered([ShowIncident.page()])
        // Optional: djugular.drip.Database, djugular.drip.Registered(camp_jobs()), CampWorker, djugular.drip.Alongside(djugular.drip.worker_options())
        // Optional: djugular.morgue.Registered(admins())
        // Observers, before visitors.Server:
        // Optional: djugular.coroner.Sqlite("coroner.db", .{ release: "v1" }), djugular.coroner.IdentityScrubber, djugular.coroner.Capture
        // Optional: djugular.vitals.Monitor(.{})
        // Optional: djugular.api.Configured(token_options()), djugular.api.Tokens, djugular.api.Docs  // then list Defaults' other four, not Defaults
        visitors.Server
        // Wrappers around the site, after visitors.Server:
        // djugular.RateLimit(.{ path: "/api/", max: 60, window_secs: 60 })
        // djugular.Cors(.{ origins: ["https://app.example.com"], paths: ["/api/"] })
    } {
        // Optional: if djugular.bloodbank.manage()? { return }             // backups, transfusion; first
        // Optional: if djugular.capillary.manage()? { return }             // sendtestemail
        // Optional: if djugular.coroner.manage()? { return }               // coroner ...; recovers crash slots
        // Optional: if djugular.morgue.manage()? { return }                // admin checks
        // Optional: if djugular.tourniquet.manage(Flag.specs())? { return } // tourniquet, flag
        // Optional: if djugular.drip.manage()? { return }                  // runworker
        // Optional: if djugular.ribosome.manage()? { return }              // makemessages, compilemessages
        // Optional: if djugular.vite.manage()? { return }                  // build
        // Optional: if djugular.api.manage()? { return }                   // typescript; token settings check
        // Optional: if djugular.auth.mfa.manage()? { return }              // reset2fa
        // Optional: if djugular.auth.manage()? { return }                  // createsuperuser, changepassword, unlock, migrate; last
        djugular.manage()?
    }
}
```

Without `djugular.deploy`, drop the manifest lines and `djugular.Workers, djugular.deploy.Platforms` from `needs`. If the app doesn't read its environment, drop the env lines and `djugular.env.Error`. Each `manage()` returns `true` when it ran a command, so `main` stops; before `runserver` it runs its package's startup checks and returns `false`, while `check [--json]` collects every wired package's structured findings through `djugular.Extras`.

## Bundles

| Bundle | What it holds |
|---|---|
| `djugular.Host` | The machine (`std.sys.Host`) and no-op defaults: `NoShared`, `PrintCoroner`, `NoBackground`, `http.SseHub.None`, `NoStreams`, `NoExtras`, `NoObserver`, `djugular.telemetry.JobTelemetry`, `NoTranslator`, `NoMiddleware`, `djugular.health.Healthy` |
| `djugular.Workers` | An 8-worker pool (`std.tasks.PoolTasks`) |
| `djugular.Web` | What a view needs: `Request`, `djugular.hemorm.Db`, `djugular.templatelet.Templates`, `Configuration`, `Shared`, `djugular.telemetry.Telemetry`, `Observer`, `Translator`, `Middleware`, `djugular.health.Readiness` |
| `djugular.auth.Defaults` | `NoSignInProviders`, `NoSecondStep`, `DefaultAccountHook`, `NoBearerTokens`, `DefaultConfig`. To replace one (say `NoBearerTokens` with `djugular.api.Tokens`), list the other four |

`djugular.Web` holds nothing from another package. `ribosome.locale()`, `say` and `gettext` need only `djugular.Web`, because `djugular.Translator` is in it.

## `Site`, `Urls`, and `visitors`

Mount app services on a root `Site`, implement it in `Urls`, and serve it with `@derive(djugular.Serve)`. Every service that the mounted layers need, beyond `djugular.Web`, is listed in both `Urls` and `visitors`:

```blood
@derive(djugular.Views)
pub service Site {
    @http.mount(path: "/camp")
    fn camp(mut r: http.At<Incidents.Http.Routes>) -> http.Response
    @http.mount(path: "/accounts")
    fn accounts(mut r: http.At<djugular.auth.Accounts.Http.Routes>) -> http.Response
    @http.mount(path: "/admin")
    fn admin(mut r: http.At<djugular.morgue.Admin.Http.Routes>) -> http.Response
}

layer Urls: Site needs { djugular.Web, djugular.morgue.Registry, djugular.auth.SignInProviders, djugular.auth.SecondStep, djugular.auth.AccountHook, djugular.auth.BearerTokens, djugular.auth.Config, djugular.capillary.Mailer } {
    fn camp(mut r: http.At<Incidents.Http.Routes>) -> http.Response {
        provide { IncidentViews } { Incidents.Http.handle(mut r) }
    }
    fn accounts(mut r: http.At<djugular.auth.Accounts.Http.Routes>) -> http.Response {
        provide { djugular.auth.AccountsViews } { djugular.auth.Accounts.Http.handle(mut r) }
    }
    fn admin(mut r: http.At<djugular.morgue.Admin.Http.Routes>) -> http.Response {
        provide { djugular.files.Disabled, djugular.morgue.AdminViews } { djugular.morgue.Admin.Http.handle(mut r) }
    }
}

@derive(djugular.Serve)
fn visitors(mut req: http.Request) -> http.Response needs { djugular.Web, djugular.morgue.Registry, djugular.auth.SignInProviders, djugular.auth.SecondStep, djugular.auth.AccountHook, djugular.auth.BearerTokens, djugular.auth.Config, djugular.capillary.Mailer } {
    provide { Urls, Site.Http.App } { http.App.handle(mut req) }
}
```

Per-request layers that need each request's own telemetry, such as `djugular.cache.WatchCache`, go in `visitors`: `provide { djugular.cache.WatchCache, Urls, Site.Http.App } { .. }`. Template globals (`djugular.Shared`) go there too, before `Urls`.

## `Settings.apps`

Built-in apps go before project apps, and `djugular.auth.app()` before everything that depends on it:

```blood
apps: [
    djugular.auth.app()
    djugular.auth.social.app()  // with djugular.auth.social
    djugular.auth.mfa.app()     // with djugular.auth.mfa
    djugular.morgue.app()
    djugular.capillary.app()    // send_later, Accounts
    djugular.drip.app()         // background jobs
    djugular.tourniquet.app()   // feature flags
    djugular.cache.app()        // the cache.Database backend
    djugular.api.app()          // Bearer tokens and PATs
    camp.app()
]
```

An `App` can ship `templates` and `static_assets` as `(name, contents)` pairs, as `morgue.app()` does. Set `installed: true` on an app meant for other projects, so their `makemigrations` leaves it alone.

## Overriding a Layer

Never put `djugular.Host` and a replacement for one of its services (see Bundles) in one `provide` block (`ambiguous_provider`). Nest:

```blood
provide { djugular.Host, djugular.Config(settings), djugular.hemorm.Memory } {
    provide {
        djugular.ribosome.Configured(camp_languages())
        djugular.ribosome.Compiled    // a djugular.Translator, replacing Host's NoTranslator
        CampShared                    // a djugular.Shared, replacing Host's NoShared
    } {
        // the inner layers win
    }
}
```

`Config` and `hemorm.Memory` can sit beside `Host` because `Host` has no `Configuration` or database.

## Layers Instead of Signals

- **Per-request hooks from a package:** wrap `djugular.Middleware` (`names`, `request`, `response`, `variable`), as `djugular.auth.Middleware` does. Each op gets a `djugular.Visiting`; `provide { djugular.Request.Again(visiting) } { .. }` makes it the request, and `djugular.visiting()` returns what to keep in the `djugular.Visited`.
- **Database rules** (soft delete, tenants, audit): a layer for `djugular.hemorm.Db` that needs `djugular.hemorm.Db` and overrides `run` and `execute`.
- **Error reporting:** wrap `djugular.Coroner`, provided before `visitors.Server`.
- **Template globals:** implement `djugular.Shared`, provided inside `visitors` before `Urls`.
- **Readiness checks (`/readyz`):** wrap `djugular.health.Readiness` and chain `djugular.health.Readiness.check()?`.
