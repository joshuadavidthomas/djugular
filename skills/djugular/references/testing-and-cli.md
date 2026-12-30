# Testing, Query Profiling, Fakes, and CLI Reference

Open when writing Blood tests, making sample rows with `specimens`, asserting query budgets with `vitals`, faking a subsystem offline, or looking up a djugular CLI command.

## Test Setup

Tests get no `default` layers, so a test provides every service it uses. Services that `djugular.Host` doesn't have, such as `Config`, a database or templates, can sit beside it. To replace one that `Host` has (`Shared`, `Coroner`, `Translator`, ..), nest a second `provide` inside `provide { djugular.Host } { .. }`, or you get `ambiguous_provider`.

```blood
test "staff see the incident list" {
    provide {
        djugular.Host
        djugular.Config(settings(true))
        djugular.hemorm.Memory
        djugular.templatelet.Dir("examples/camp/templates")
        official.Filter
        djugular.capillary.Memory
        djugular.auth.Defaults
        djugular.auth.Middleware
        djugular.auth.Letters
        djugular.morgue.Registered(admins())
        visitors.Server
    } {
        djugular.testing.create_tables()?
        let tray = djugular.specimens.tray()
        let staff = tray.staff()?
        let _ = tray.create(Incident { title: "Lights under the lake", ..tray.build<Incident>() })?

        let client = djugular.testing.client()
        djugular.auth.login_client(mut client, staff)?
        let res = client.get("/camp/")
        assert res.status == 200
    }
}
```

- The `provide` block must hold every service in `visitors`' `needs`: here camp's `morgue.Registry`, auth's five (from `Defaults`) and `capillary.Mailer`.
- `client.get(..)` and `client.post(path, [("title", "..")])` return a response and don't fail; `post` sends a CSRF token. `djugular.auth.login_client(mut client, user)?` logs in with no second step; `djugular.auth.mfa.login_2fa_client(mut client, user)?` with one, just taken. For a view called directly, `djugular.auth.as_user(djugular.testing.post(..), user)` logs the request in, and `provide { djugular.Request.Of(request), IncidentViews } { .. }` runs it.
- `djugular.auth.Middleware` wraps `Host`'s `NoMiddleware`. Without `Host`, provide `djugular.NoMiddleware` beneath it.
- `sql.sqlite.Memory` / `djugular.hemorm.Memory` need `std.sys.Random` as well as `std.sys.Clock`; in tests without `djugular.Host`, provide `std.sys.Random.Fixed(1)` beside `std.sys.Clock.Fixed(...)`. Tests that run the server, HTTP client, SMTP, or Postgres also provide `tls.Unaudited` (and `crypto.Unaudited` for Postgres).
- `create_tables()` builds tables from the models; `run_migrations()` runs the migrations. Neither makes permissions: call `djugular.auth.sync_permissions()?` when a test grants some.
- Inertia: `djugular.testing.inertia_client()` and `djugular.inertia.read_page(res)?`.

## Sample Rows (`djugular.specimens`)

- `Incident.specimen(n)` builds a deterministic unsaved row without touching the DB (`unique` and `unique_together` fields vary with `n`).
- `let tray = djugular.specimens.tray()` keeps a local counter (`1, 2, ...`) safe for parallel tests:
  - `tray.create_one<Incident>()?` / `tray.create(row)?` recursively fills blank non-null `ForeignKey`s inside `djugular.hemorm.atomic` (rolling back on failure).
  - `tray.share(robin)?` reuses an already-saved parent across rows (`tray.share_column(table, col, id)` pins one column; `tray.unshare<T>()` clears).
  - `tray.create_many_with<Incident>(10) { mut row, i => ... }?` mutates rows in place.
  - `tray.attach(mut row.weapons, 2)?` creates and attaches `ManyToMany` rows.
  - Auth helpers: `tray.user()?`, `tray.staff()?`, `tray.superuser()?`, `tray.user_with_password("secret")?`.

## Query Budgets (`djugular.vitals`)

```blood
provide { djugular.vitals.Profiler } {
    let (_, prof) = djugular.vitals.capture(|| { load_bylines()? })?
    prof.assert_budget(.{ max_queries: 1, max_duplicates: 0, max_similar: 0, max_n_plus_one: 0 })?
}
```

Shorthands: `djugular.vitals.assert_queries(max, || { ... })?`, `djugular.vitals.assert_no_n_plus_one(|| { ... })?`, `djugular.vitals.explain_query(sql)`, `explain_profile(prof)`, `djugular.vitals.history()`, `djugular.vitals.find(id)` (the last two need `djugular.vitals.Monitor(...)`, provided before `visitors.Server`; set `explain_slow: true` to attach read-only `EXPLAIN` plans automatically). `Profiler` is `djugular.telemetry.Recording` + `djugular.telemetry.WatchDb` + `djugular.telemetry.WatchTemplates`; `capture`, `span`, and `note` need `djugular.telemetry.Telemetry`.

The toolbar and `history()` only record visitors in `internal_ips`, and a test client without an address isn't one: use `djugular.testing.client().from_ip("127.0.0.1")`, or send `X-Djugular-Peer: 127.0.0.1` with `djugular.testing.visit`. `X-Forwarded-For` counts only with `trust_proxy_headers: true`, for vitals, `RateLimit`, and lockouts alike.

## Offline Test Doubles

| Subsystem | Provide / Helper |
|-----------|------------------|
| Database | `djugular.hemorm.Memory` + `djugular.testing.create_tables()?` |
| Templates | `djugular.templatelet.Memory([("path.html", "...")])` |
| Email | `djugular.capillary.Memory` |
| Bearer tokens / PATs | `djugular.api.Tokens`, `djugular.api.Configured(..)` (or `DefaultConfig`) and `djugular.auth.Middleware` before `visitors.Server`, in place of `Defaults`' `NoBearerTokens` (which lets no token in), then `djugular.api.create_token(user, name)?` or `create_pat(..)?` |
| Social login | `djugular.auth.social.Fake(providers, exchanges)` |
| WebAuthn / TOTP | `djugular.auth.mfa.FakeAuthenticator.new(rp_id, origin)`, `djugular.auth.mfa.totp_code_at(secret_b32, unix_secs)?` |
| Env & secrets | `djugular.env.Sources.empty()` + `djugular.env.read_from<T>(sources)?` |
| Feature flags | `djugular.tourniquet.Rules(rules)`, `AllOn` / `AllOff`, or `Disabled` (`Switches` isn't in `djugular.Host`) |
| Background jobs | `djugular.drip.Database` + `djugular.drip.Registered(...)` + `enqueued_of<J>()`, `inspect`, `run_next`, `drain`, `advance_secs`, `Ctx.fake()` |
| Cache & files | `djugular.cache.Memory(.{})`, `djugular.files.Memory` (+ `djugular.files.Serve` to fetch `/media/`) |
| Translations | `djugular.ribosome.Configured(setup)`, `djugular.ribosome.Memory([("es", po_source)])` |
| Error tracking | `djugular.coroner.Memory(.{ release: "v1.0" })` + `djugular.coroner.IdentityScrubber` + `djugular.coroner.Capture` |
| Vite | `djugular.vite.Fake` |
| Lambda / Edge / Deploy | `djugular.lambda.handle_event(json)`, `djugular.edge.MemoryBindings`, `djugular.deploy.run_plan_in_memory(...)` |

## CLI Commands

### Inspect and Verify

```sh
blood run -- inspect [--json]                      # full app/model/route/migration graph
blood run -- check [--deploy] [--json]             # multi-pass startup + security checks with fix hints
blood run -- env check [--allow-exec] [--json]     # masked env validation (never prints secret values)
blood run -- env schema [--check] [--ts path]      # generate or verify .env.schema and public TS types
blood run -- env scan [dir...]                     # scan templates/frontend for leaked secret var names
blood run -- tourniquet status [--json]            # flag states (via djugular.tourniquet.manage(specs))
blood run -- typescript [--check] [path]           # generate or verify frontend/djugular.ts (via djugular.api.manage())
blood run -- makemessages [-l lang | --all] [--check]  # via djugular.ribosome.manage()
blood run -- compilemessages [--check]             # via djugular.ribosome.manage()
blood run -- deploy list [--json]
blood run -- deploy doctor <target> [--json]
blood run -- coroner list [--status open|resolved|all] [--release R] [--json]
blood run -- coroner show <id> [--events N] [--json]
blood run -- coroner repro <id> [--helper fn] [--json]
blood run -- coroner verify <id> --test "<name>" [--file <path>] [--json]
blood run -- coroner resolve <id> (--test "<name>" | --unproven) [--note "..."] [--release R] [--json]
blood run -- coroner reopen <id> [--json]
blood run -- coroner prune [--days N] [--json]
blood run -- coroner test-event [--json]
```

### Run and Operate

```sh
blood run -- runserver [addr:port] [--with-worker] [--queues a,b] [--worker-concurrency N]   # worker flags need djugular.drip.Alongside
blood run -- runworker [--queues a,b] [--concurrency N] [--once] [--shutdown-timeout 30]   # djugular.drip.manage()
blood run -- makemigrations [app]
blood run -- migrate [app] [name]
blood run -- showmigrations [app]
blood run -- sqlmigrate app name
blood run -- dumpdata [app[.Model]] [--exclude app[.Model]] [--indent N] [-o file]
blood run -- loaddata <file.json> [...]
blood run -- flush [--no-input]
blood run -- createsuperuser                      # this and the next two: djugular.auth.manage()
blood run -- changepassword <username>
blood run -- unlock --user <name> | --ip <ip> | --all
blood run -- reset2fa <username>                  # djugular.auth.mfa.manage()
blood run -- clearsessions
blood run -- sendtestemail <address>              # djugular.capillary.manage()
blood run -- collectstatic [--clear] [--dry-run]
blood run -- build [--collectstatic]              # djugular.vite.manage()
blood run -- backups                              # this and transfusion: djugular.bloodbank.manage()
blood run -- transfusion <file> [--at <utc>] [--if-missing]
blood run -- tourniquet sync                         # rows for new flags
blood run -- tourniquet <flag> kill | unkill | on | off | default | percent <0-100> | staff <on|off>
blood run -- deploy init | diff | env push | up | verify | embed ...
```
