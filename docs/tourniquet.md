# Feature flags

tourniquet is feature flags: cut off a broken feature immediately in an emergency, or roll one out gradually by user, group, staff, or deterministic percentage without a deploy.

## Define your flags

Flags are a unit enum deriving `djugular.tourniquet.Flags`. Deleting a variant breaks every callsite at compile time, so you can't leave a dead flag behind:

```blood
@derive(Eq, Show, djugular.tourniquet.Flags)
pub enum Flag {
    @djugular.tourniquet.Flags(description: "Open the lake after dark", expose: true)
    NightSwimming
    @djugular.tourniquet.Flags(description: "New bunk matching algorithm", default_on: true)
    NewBunkMatcher
    @djugular.tourniquet.Flags(description: "Two-way radio alerts, rolled out by cabin")
    CabinRadio
}
```

| Attribute | Default | Meaning |
|---|---|---|
| `key` | snake_case variant name | Stable database key (e.g. `"night_swimming"`). Set explicitly before renaming a variant |
| `description` | Variant doc comment | Shown in `morgue` and `tourniquet status` |
| `default_on` | `false` | Value when no DB row exists or the row's mode is `"default"` |
| `expose` | `false` | Opt-in allowlist for `active_exposed<Flag>()`. Internal flags are never exposed to templates or Inertia |

## Set it up

1. `djugular.tourniquet` is a package of its own, next to `djugular`. Add `Dep { name: "djugular.tourniquet", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` to `deps` in your site's `package.blood`.
2. Add `djugular.tourniquet.app()` to `apps`, and run `migrate` (tourniquet ships its own initial migration for `tourniquet_flagrule`). For [the admin](morgue.md#whats-already-in-the-admin), add `djugular.tourniquet.admins()` to what `main` gives `djugular.morgue.Registered`.
3. Provide `djugular.tourniquet.Database` (or `djugular.tourniquet.DatabaseWith(.{ cache_ttl_secs: 5 })`) and `djugular.tourniquet.Registered(Flag.specs())` (so `inspect --json` lists your flags and `check --json` validates them) in `main`, and give your flags to `djugular.tourniquet.manage` before `djugular.manage()`. If several enums have flags, put their `specs()` together; duplicate keys are rejected at startup.

```blood
pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        tls.Unaudited
        djugular.Config(settings())
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        djugular.templatelet.Dir("templates")
        djugular.tourniquet.Database
        djugular.tourniquet.Registered(Flag.specs())
        lake_visitors.Server
    } {
        if djugular.tourniquet.manage(Flag.specs())? { return }
        djugular.manage()?
    }
}
```

`manage` runs the [`tourniquet` command](#control-flags-from-the-admin-or-cli) (alias: `flag`) and says it did. Before `runserver`, it checks the flags instead: if `djugular.tourniquet.app()` is in `settings.apps` and `main` forgets `Database` / `DatabaseWith(...)`, the site refuses to start instead of silently turning flags off.

4. A view that checks flags lists `djugular.tourniquet.Switches` in `needs`, beside `djugular.Web`, and so does the function that derives [`djugular.Serve`](views.md):

```blood
@derive(djugular.Serve)
fn lake_visitors(mut req: http.Request) -> http.Response needs { djugular.Web, djugular.tourniquet.Switches } { provide { Urls, Site.Http.App } { http.App.handle(mut req) } }
```

## Check flags in views, jobs, and entities

### In a view

`is_on` and `require` read the current visitor from `djugular.Web` (logged-in user, or anonymous sticky key), so a view that calls them names [`djugular.auth.Config`](auth.md#settings) too:

```blood
pub fn night_swim() -> http.Response needs { djugular.Web, djugular.auth.Config, djugular.tourniquet.Switches } fails { djugular.Error, djugular.hemorm.Error } {
    djugular.tourniquet.require(Flag.NightSwimming)?
    http.Response.text(200, "Stay where the lifeguard can see you.")
}
```

`require` fails with `djugular.Error.NotFound` (404) when the flag is off.

### For an entity (cabins, teams, workspaces)

Use `djugular.tourniquet.Context.entity(kind, id)` to bucket rollouts deterministically by any domain object instead of the visitor:

```blood
fn radio_enabled(cabin_id: i64) -> bool needs { djugular.tourniquet.Switches } fails { djugular.Error } {
    let ctx = djugular.tourniquet.Context.entity("cabin", cabin_id)
    djugular.tourniquet.is_on_for(Flag.CabinRadio, ctx)?
}
```

### In a background job or command (no HTTP request)

`Context.user(user)?` loads the user's groups and evaluates with the exact same `user:<id>` subject key as HTTP views, with no `djugular.Request` needed. Inactive users (`is_active == false`) never receive `authenticated`, `staff`, or `superusers` grants:

```blood
fn headcount_uses_new_matcher(user: djugular.auth.User) -> bool needs { djugular.hemorm.Db, djugular.tourniquet.Switches } fails { djugular.Error } {
    let ctx = djugular.tourniquet.Context.user(user)?
    djugular.tourniquet.is_on_for(Flag.NewBunkMatcher, ctx)?
}
```

Use `djugular.tourniquet.decide(Flag.NightSwimming, ctx)?` when you also want the `Reason` (`.Killed`, `.ForceOn`, `.Everyone`, `.Staff`, `.Superuser`, `.Authenticated`, `.User`, `.Group`, `.Percent`, `.Default`, `.Override`).

In a view, `is_on`, `require`, and `active_exposed` tell the request's [vitals](vitals.md) trace and [coroner](coroner.md) report how each flag came out: vitals notes the flag key and reason, and a crash report lists the flags the request checked. Flags checked for an explicit `Context` (`is_on_for`, `decide`, `active_exposed_for`) aren't recorded.

## Evaluation order and the kill-switch

Each `FlagRule` row stores a `mode` (`"default"`, `"on"`, `"off"`, `"targeted"`) and an independent emergency `killed: bool`:

1. `killed == true` always returns `false`, overriding `mode`, `everyone`, `staff`, `superusers`, `authenticated`, `users`, `groups`, `percent`, and `default_on`. Only `unkill` clears it.
2. With no DB row, or with `mode == "default"`, the flag returns the variant's compile-time `default_on` (`sync` creates `"default"` rows so it never flips behavior).
3. `mode == "on"` returns `true`; `mode == "off"` returns `false`.
4. `mode == "targeted"` returns `true` when `everyone` is set, when active `staff`, `superusers`, or `authenticated` matches, when the user or group allowlist matches, or when the SHA-256 hash of `(salt, flag_key, subject_key)` mapped into `0..10000` is below `percent * 100`. Otherwise it returns `false`.

Because percentage rollouts hash against each flag's own `salt` rather than `Settings.secret_key`, rotating `secret_key` never reshuffles rollouts, and raising `percent` from 10 to 25 never drops existing buckets. With `Database` (default `cache_ttl_secs: 0`), `kill` takes effect at once; with `DatabaseWith(.{ cache_ttl_secs: N })`, propagation takes at most `N` seconds.

> [!IMPORTANT]
> A feature flag is not a permission. To keep people away from something for good, use [permissions](auth.md#permissions).

## Templates and Inertia

Templates never run queries. Call `active_exposed<Flag>()?` in the view and pass the `Vec<str>` into your template context or Inertia page props. It returns only the keys of variants marked `expose: true` that evaluated to `true`, so off or internal flag names never leave the server:

```blood
@derive(djugular.templatelet.Context)
struct LakeMenu { active_flags: Vec<str> }

pub fn lake_menu() -> http.Response needs { djugular.Web, djugular.auth.Config, djugular.tourniquet.Switches } fails { djugular.Error, djugular.hemorm.Error } {
    let active_flags = djugular.tourniquet.active_exposed<Flag>()?
    djugular.render("camp/menu.html", LakeMenu { active_flags })?
}
```

## Control flags from the admin or CLI

With `djugular.tourniquet.admins()` registered, `morgue` lists every `FlagRule` with bulk **Kill selected flags** and **Unkill selected flags** actions. From the terminal:

```sh
blood run -- tourniquet status                        # show all registered (and orphaned) flags
blood run -- tourniquet status --json                 # same flag status as JSON on stdout
blood run -- tourniquet sync                          # create mode="default" rows for new flags
blood run -- tourniquet night_swimming kill           # emergency cut-off (overrides everything)
blood run -- tourniquet night_swimming unkill         # lift the kill-switch
blood run -- tourniquet night_swimming on             # mode="on" (refuses if killed)
blood run -- tourniquet night_swimming off            # mode="off"
blood run -- tourniquet night_swimming default        # mode="default" (compile-time default_on)
blood run -- tourniquet cabin_radio percent 25        # mode="targeted", 25% rollout
blood run -- tourniquet night_swimming staff on       # mode="targeted", staff=true
```

Unknown flag keys exit nonzero so a typo during an incident never silently succeeds.

## Test it

Use `djugular.tourniquet.Rules(...)` to run the same production evaluator in memory with no database setup (including kill precedence, staff targeting, and monotonic percentage rollouts), or provide `AllOn` / `AllOff`:

```blood
test "the lake can be opened and killed" {
    let r = djugular.tourniquet.rules()
        .on(Flag.NightSwimming)
        .kill(Flag.NewBunkMatcher)
        .percent(Flag.CabinRadio, 25)
    provide { djugular.Host } {
        provide {
            djugular.Config(settings())
            djugular.hemorm.Memory
            djugular.templatelet.Dir("templates")
            djugular.Request.Of(djugular.testing.get("/lake/"))
            djugular.auth.DefaultConfig
            djugular.tourniquet.Rules(r)
        } {
            assert djugular.tourniquet.is_on(Flag.NightSwimming)?
            assert !djugular.tourniquet.is_on(Flag.NewBunkMatcher)?
        }
    }
}
```
