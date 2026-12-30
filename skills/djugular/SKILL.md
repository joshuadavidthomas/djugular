---
name: djugular
description: Use when building, debugging, testing, or deploying a web application with djugular in Blood (.blood files, workspace.blood, package.blood). Covers the 31 djugular packages and their wiring in main, hemorm models and queries, bloodline migrations, views, intake forms and API schemas, templatelet Jinja templates and server components, djugular.ui, Inertia with Vite, pulse SSE/WebSockets, auth, auth.social login, auth.mfa passkeys and 2FA, morgue admin, api tokens and OpenAPI, capillary mail, drip jobs, cache, files, tourniquet flags, ribosome i18n, env secrets, vitals profiling, coroner error tracking, specimens, bloodbank backups, and deploy plugins. Handles compiler errors about unprovided services in needs/provide, ambiguous_provider, moved_read_param, pure traits, and djugular CLI commands.
---

# djugular

djugular is a Django-like web framework in [Blood](https://blood-lang.org) `0.0.28` (djugular tracks new Blood releases in lockstep; stay on the latest release with `blood update`). Each part is its own package and namespace (`djugular.auth`, `djugular.morgue`, ...), and each subsystem is a Blood `service` with `layer`s that `main` provides by name. Models, queries, forms, API schemas, flags, cache keys and translations are checked at compile time.

## First Step

Ask the running app before grepping files. From the workspace root, name the app's package directory; in a standalone single-package repo, drop it (`blood run -- ...`):

```sh
blood run examples/camp -- inspect --json   # apps, models, FKs, pending migrations, routes, admin models, pages, streams, sockets, jobs, flags, languages, services
blood run examples/camp -- check --json     # multi-pass startup, migration, package and security findings, each with a fix hint
```

If `blood` is not on `PATH`, run `export PATH="$HOME/.blood:$PATH"` first.

To start a standalone app:

1. Create a package (`blood new <app> && cd <app>`) and add `djugular` plus any optional `djugular.*` packages from [references/packages.md](references/packages.md) via Git sources (`blood pkg add github:joshuadavidthomas/djugular --branch=main --path=src/<pkg> --name=<pkg> --caps=Clock,Env,Fs,Net,Process,Random,Scheduler,Stdio,Tty`), along with `blood pkg add http tls sql sql.sqlite` (and `crypto` if using `djugular.hemorm.Postgres`). Paste the `Grant` lines `blood pkg add` prints into `package.blood`, set `toolchain: "0.0.28"`, and run `blood pkg lock`.
2. Model `main.blood` on `examples/camp/main.blood`, providing `tls.Unaudited` (and `crypto.Unaudited` for Postgres) in `provide { ... }` and starting with `migrations: []` on your `djugular.App` so it compiles before any migration exists.
3. Run `blood run -- makemigrations`, change `migrations: []` to `migrations: <app>.migrations.all()`, then run `blood run -- migrate` and `blood run -- check --json`.

If working inside a clone of the djugular repo instead, add your app directory to `members` in `workspace.blood` and pass its path (`blood run <dir> -- ...`).

## Wiring a Package

Nothing optional is on by default. A package you use needs up to five things: a `Dep` in `package.blood`, its `app()` in `Settings.apps`, its layers in `main`'s `provide`, a `manage()` call before `djugular.manage()?`, and its services in `needs`. [references/packages.md](references/packages.md) has the row for each of the 31 packages.

**The `needs` trap.** `@derive(djugular.Serve)` expands only the `djugular.Web` and `djugular.Workers` bundles. Every other service that a mounted layer needs must be spelled out, one by one, in the `needs` of that layer, of `Urls`, and of `visitors`:

```blood
@derive(djugular.Serve)
fn visitors(mut req: http.Request) -> http.Response needs { djugular.Web, djugular.morgue.Registry, djugular.auth.SignInProviders, djugular.auth.SecondStep, djugular.auth.AccountHook, djugular.auth.BearerTokens, djugular.auth.Config, djugular.capillary.Mailer } {
    provide { Urls, Site.Http.App } { http.App.handle(mut req) }
}
```

Never write `djugular.auth.Defaults` or `djugular.inertia.Web` in `visitors`; list the services instead. If the compiler says a service isn't provided, find the package's row in the map and add what's in its Needs column. When a layer provided inside a function (such as `AdminViews` inside `Urls.admin`) lacks a service, Blood names the service that layer *provides*, not the one it lacks.

## Blood 0.0.28 Traps

1. **No `needs` on a `trait` method.** Traits are pure (`trait method cannot declare 'needs'`). Use a `service` and `layer`, or return data from the trait and do the effects in a function.
2. **Clone borrowed `str` before moving it** into a struct, tuple or `Vec`: `title: data.title.clone()` (`moved_read_param`).
3. **One provider per service in a `provide` block.** `djugular.Host` already provides `Shared`, `Coroner`, `Observer`, `Translator` and others as no-ops; replacing one beside `Host` is `ambiguous_provider`. Nest instead: `provide { djugular.Host } { provide { djugular.ribosome.Configured(setup), djugular.ribosome.Compiled } { .. } }`. Services `Host` lacks (`Config`, a database, templates) and layers that wrap a `Host` service (`djugular.auth.Middleware` around `NoMiddleware`) can sit beside it.
4. **Tests get no `default` layers.** A `test` provides every service it uses: `djugular.Host` and the app's layers, nested as in trap 3 when one replaces a `Host` service.
5. **Name enum variants in full in generic calls:** `is_on(Flag.NightSwimming)`, `t.say(CampMsg.Missing)`, not `.NightSwimming`.
6. **A closure in braces can't end an `if`, `while` or `for` header.** Write `filter({ w => .. })` there.
7. **`blood check` can pass and `blood build` still fail** with `BIR ownership rule UseUninit`, when a block uses a value moved later. Run `blood run` (or `scripts/smoke.sh`) before you call it done.
8. **`blood run` skips `tests.blood` and `*_tests.blood`.** Keep code that `main` uses out of them.

## djugular Rules

1. **Keep startup order.** `djugular.env.manage<E>()` and `djugular.deploy.manage(manifest)` go before `djugular.env.read()` and before opening a database. `djugular.bloodbank.Backups(..)` goes before `sql.sqlite.Open(..)`. In the body, `bloodbank.manage()` goes first and `auth.manage()` last, right before `djugular.manage()?`.
2. **Never derive `djugular.intake.Schema` on a `djugular.hemorm.Model`** (`not_both_hemorm_model_and_intake_schema`). Project rows into `*Out` structs.
3. **Start every model with `id: i64 = 0`.** Insert with `Model.create(..)`, and `.filter { .. }` before `.delete()`.
4. **Load relations before rendering.** Templates refuse an unloaded `ForeignKey`, so call `.select_related { i => i.reporter }` in the view.
5. **Keep `djugular.env.Secret` wrapped** until a driver or header needs `.expose()`, and pass `env_secrets: env.secrets()` to `Settings` to turn on Secret Guard.

## Open the Right Reference

| Task | Open |
|------|------|
| Adding a package: `Dep`, `app()`, layers, `manage()`, `needs` | [references/packages.md](references/packages.md) |
| `main`, `Settings`, `App`, `Urls`, `visitors`, nested `provide`, custom layers | [references/wiring-and-layers.md](references/wiring-and-layers.md) |
| Models, queries, relations, `before_save`, transactions, migrations, SQLite, `bloodbank` | [references/models-and-migrations.md](references/models-and-migrations.md) |
| Views, templates, forms, API schemas, OpenAPI/TypeScript, `pulse`, Inertia + Vite, `ribosome`, `feeds` | [references/views-apis-inertia.md](references/views-apis-inertia.md) |
| `auth`, `auth.social`, `auth.mfa`, `morgue`, `env`, `capillary`, `drip`, `cache`, `files`, `tourniquet`, `coroner`, `deploy` | [references/auth-and-ops.md](references/auth-and-ops.md) |
| Tests, `specimens`, `vitals` query budgets, offline fakes, every CLI command | [references/testing-and-cli.md](references/testing-and-cli.md) |

## Minimal View and Model

```blood
@derive(djugular.hemorm.Model)
@djugular.hemorm.Model(display: "title")
pub struct Incident {
    id: i64 = 0
    @djugular.hemorm.Model(max_length: 200) title: str
    @djugular.hemorm.Model(on_delete: .Cascade) reporter: djugular.hemorm.ForeignKey<djugular.auth.User>
}

@derive(djugular.templatelet.Context)
struct IndexPage { incidents: Vec<Incident> }

@derive(djugular.Views)
pub service Incidents {
    @http.get(path: "/")
    fn index() -> http.Response fails { djugular.Error, djugular.hemorm.Error }
}

pub layer IncidentViews: Incidents needs { djugular.Web } {
    fn index() -> http.Response fails { djugular.Error, djugular.hemorm.Error } {
        let incidents = Incident.objects().select_related { i => i.reporter }.all()?
        djugular.render("camp/index.html", IndexPage { incidents })?
    }
}
```

## Verify

**Memory:** testing the whole workspace at once can use more than 16 GB of RAM. On a 16 GB machine, test one package at a time (`blood test src/<app>`, `blood test src/djugular.auth`), never several at once, and stop a runaway run by its PID, never with `pkill` or `killall`.

After each change:

```sh
blood test src/<app>                          # one package's tests
blood run src/<app> -- check --json           # startup checks, including each package's manage()
```

Before opening a PR, run the checks that apply (shown with `blood run --`; add the package path in a workspace):

```sh
blood run -- check --deploy --json            # production security settings
blood run -- env check --json                 # environment, secrets masked
blood run -- env schema --check               # .env.schema matches @derive(djugular.env.Env)
blood run -- typescript --check               # frontend/djugular.ts is current (djugular.api.manage())
blood run -- makemessages --all --check       # .po catalogs current (djugular.ribosome.manage())
blood run -- compilemessages --check          # .mo catalogs current
blood run -- deploy doctor <target> --json    # target preflight
```

In the djugular repo itself, also run `blood run tools/doctest/check.blood` (every docs example compiles) and `bash scripts/smoke.sh` (boots camp and probes it).
