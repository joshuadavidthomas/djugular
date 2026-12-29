---
name: djugular
description: Use when building, debugging, testing, or deploying a web application with djugular in Blood (.blood files, workspace.blood, package.blood). Covers hemorm models and queries, bloodline migrations, views, intake forms and API schemas, templatelet Jinja templates, Inertia with Vite, pulse SSE/WebSockets, auth and morgue admin, capillary mail, drip jobs, cache, files, tourniquet flags, ribosome i18n, env secrets, vitals profiling, coroner error tracking, specimens, and deploy plugins. Handles compiler errors about needs/provide/ambiguous_provider, moved_read_param, pure traits, and djugular CLI commands.
---

# djugular

Build, debug, test, and deploy full-stack web applications in [Blood](https://blood-lang.org) using djugular. Every subsystem is a Blood `service` + `layer` wired explicitly in `main`, and models, queries, forms, API schemas, feature flags, cache keys, and translations are checked at compile time.

## First Step in Any djugular Project

Inspect the live app before grepping files. From the djugular workspace root, qualify the app package directory (e.g. `examples/camp` or `src/<app>`); inside a standalone single-package repo, omit the path (`blood run -- ...`):

```sh
blood run examples/camp -- inspect --json   # apps, models, FKs, pending migrations, live/disabled services, routes, flags
blood run examples/camp -- check --json     # multi-pass startup diagnostics + warnings with fix hints
```

If `blood` is not on `PATH`, prefix commands with `export PATH="$HOME/.blood:$PATH"`.

Starting a brand-new app in a clone of the djugular repo:
1. Add `"src/<app>"` to `members` in `workspace.blood` and copy `examples/camp/package.blood` (updating `name` and `entry`, keeping the `deps` and `caps` grants). If the app uses `djugular.feeds`, `djugular.specimens`, `djugular.lambda`, `djugular.edge`, or `djugular.deploy`, add each as its own `Dep`, like `Dep { name: "djugular.deploy", caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio] }`; they are separate workspace packages.
2. Model `src/<app>/main.blood` on `examples/camp/main.blood`, **starting with `migrations: []` on your `App`** (so the app compiles before `makemigrations` generates `src/<app>/migrations/`).
3. Run `blood run src/<app> -- makemigrations`, then change `migrations: []` to `migrations: <app>.migrations.all()`, and run `blood run src/<app> -- migrate` and `blood run src/<app> -- check --json`.

## Critical Rules and Blood 0.0.21 Gotchas

1. **Never declare `needs` on a `trait` method.** Blood traits are strictly pure (`trait method cannot declare 'needs'`). Use a `service` + `layer` for effectful abstractions, or return plain data from a pure trait method and execute effects in an ordinary function.
2. **Clone borrowed `str` parameters before moving them into structs, tuples, or vectors.** Blood rejects moving a read-borrowed parameter (`moved_read_param`); write `title: data.title.clone()`.
3. **Never provide a second layer for a service already inside `djugular.Host` in the same `provide` block.** That triggers `ambiguous_provider`. (A layer that wraps the service, such as `djugular.auth.Middleware` around `Host`'s `NoMiddleware`, is fine beside it.) Override with a nested block: `provide { djugular.Host } { provide { djugular.Config(s), djugular.hemorm.Memory, ... } { ... } }`.
4. **Always provide layers explicitly in `test` blocks.** `default` layers work in `main`, not in `test` blocks. Tests need `provide { djugular.Host } { provide { ... } { ... } }`.
5. **Preserve startup order in `main`.** Run `djugular.env.manage<E>()` and `djugular.deploy.manage(manifest)` *before* `djugular.env.read()` and before opening a database. Place `djugular.bloodbank.Backups(...)` (or `restore_if_missing(...)`) *before* `sql.sqlite.Open(...)` so SQLite does not create an empty file first, and `djugular.bloodbank.Copying` after it. Inside the `provide` body, call optional packages' `manage` before `djugular.manage()?`: `if djugular.bloodbank.manage()? { return }`, `if djugular.capillary.manage()? { return }`, `if djugular.tourniquet.manage(Flag.specs())? { return }`, `if djugular.auth.manage()? { return }`.
6. **Never derive `djugular.intake.Schema` on a `djugular.hemorm.Model`.** The compiler refuses it (`duplicate_definition … not_both_hemorm_model_and_intake_schema`) so new model columns cannot leak over APIs or Inertia. Project models into explicit `*Out` structs.
7. **Always declare `id: i64 = 0` on `djugular.hemorm.Model` structs.** Use `Model.create(...)` (not a filtered `QuerySet`) to insert, and always `.filter { ... }` before `.delete()`.
8. **Load relations before rendering templates.** Accessing an unloaded `ForeignKey` in `templatelet` fails instead of running a hidden query. Call `.select_related { x => x.rel }` in the view.
9. **Name enum variants in full on generic calls.** Blood cannot infer the enum type for `.Variant` in generic functions like `is_on(Flag.NightSwimming)` or `t.say(CampMsg.Missing)`.
10. **Keep `djugular.env.Secret` wrapped until the boundary.** `Show` and `std.Json` emit `"[REDACTED]"`; call `.expose()` only where a driver or header requires the raw string, and pass `env_secrets: env.secrets()` into `Settings` so Secret Guard is active.

## Open the Right Reference

Load only the reference needed for the current task:

| Task | Open |
|------|------|
| Wiring `main`, `Settings`, `App`, `Urls`, `Serve`, nested `provide`, custom DB/Coroner/Readiness layers | [references/wiring-and-layers.md](references/wiring-and-layers.md) |
| Models, queries, relations, `before_save`, transactions, `bloodline` migrations, SQLite & `bloodbank` | [references/models-and-migrations.md](references/models-and-migrations.md) |
| Views, `templatelet` Jinja, `intake` forms/schemas, REST/OpenAPI/TS, `pulse` SSE/WS, Inertia + Vite, `feeds`, `ribosome` | [references/views-apis-inertia.md](references/views-apis-inertia.md) |
| Auth (passkeys, 2FA, social, lockout, impersonation), `morgue`, `env`, `capillary`, `drip`, `cache`, `files`, `tourniquet`, `coroner`, `deploy` | [references/auth-and-ops.md](references/auth-and-ops.md) |
| Tests, `specimens` trays, `vitals` query budgets, offline fakes, full CLI & `--json` commands | [references/testing-and-cli.md](references/testing-and-cli.md) |

## Minimal View + Model Shape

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

## Verification Loop

Run after every change:

```sh
blood check                                    # type, effect, and derive checks
blood test                                     # unit and HTTP client tests
blood run -- check --json                      # startup config and auth (capillary.manage(), morgue.manage(), auth.manage() and ribosome.manage() check mail, the admin, accounts and i18n first)
```

Before shipping or opening a PR, run the full static/drift checks that apply to the project:

```sh
blood run -- check --deploy --json             # production security settings
blood run -- env check --json                  # masked env validation (zero secrets printed)
blood run -- env schema --check                # .env.schema matches @derive(djugular.env.Env)
blood run -- typescript --check                # frontend/djugular.ts matches routes/API/Inertia (djugular.api.manage())
blood run -- makemessages --all --check        # .po catalogs up to date
blood run -- compilemessages --check           # .mo catalogs valid and up to date
blood run -- deploy doctor <target> --json     # target topology and CLI preflight
```
