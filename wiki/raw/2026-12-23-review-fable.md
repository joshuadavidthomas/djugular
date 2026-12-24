# Fable 5.2's review of djugular

Written on 2026-12-23 by Fable 5.2, one of three models that reviewed djugular's docs, planned API and use of Blood when [Josh asked for it](2026-12-23-josh-review-and-plan.md#the-review). It read commit `40bbe00e`, with Blood 0.0.19. The text is unchanged, except that links to files on the reviewer's computer are now plain text.

Checks finished; here is the report.

# djugular review: API and use of Blood

**Verdict.** The shape is right: URLs as a derived service, views as layers, and one `hemorm.Db.run(Query)` op that layers wrap are native Blood and worth keeping. The weak part is what sits under it: one process, one request at a time, one connection, and a trap anywhere kills the site. The database seam and the stringly-typed model reflection are the APIs you will regret most, and both get much dearer to change once morgue sits on them.

I did not open `wiki/`. `$B` is the Blood 0.0.19 source tree; probes are in `scratchpad/review/fable`.

## Findings

### 1. One request can kill the server (verified)

- **Fact:** `read_time` slices user text by byte offset: `t[19..t.len()]` (`src/hemorm/columns.blood:121`, again at `:124`).
- **Fact:** a built program exits 101 on a trap (`$B/docs/guide/traps.md:17`). I found no trap recovery in `pkg/http`.
- **Probe (test):** `NightForm.bind([("seen_at", "aaaaaaaaaaaaaaaaaaé")]).clean()` printed `blood trap: utf8_boundary in hemorm:hemorm.read_time at src/hemorm/columns.blood:121`.
- **Probe (served site):** I built a site with one `Timestamp` form field and ran `runserver 8731`. A POST of that value got an empty reply (curl exit 52), the next request was refused (exit 7), and the log shows `server exit code: 101`.

**Why it matters:** any form with a date-time field is a remote off switch. More broadly, every `v[i]`, slice or overflow in anyone's view has the same effect. `docs/project.md:193` says "`runserver` is the real server. There's no Gunicorn to add", which is misleading while this holds.

**Instead:**

```blood
// before
let zone = t[19..t.len()].clone()
// after
if !t.is_char_boundary(19) { return .None }   // $B/std/text/utf8.blood:22
```

Then put byte-noise fuzz tests on every parser of untrusted text, and say in the docs that a trap ends the process, so run it under a supervisor.

**Cost:** an hour for the fix; the fuzz tests are cheap, since my generated ones took minutes.

### 2. The database seam has no notion of a connection or transaction (verified by reading; consequences likely)

- **Fact:** each adapter holds one connection and one global `depth` counter (`src/hemorm/sqlite.blood:5,63-68`, `src/hemorm/postgres.blood:4`). `docs/hemorm.md:473` documents "keeps one connection".
- **Fact:** `begin`, `commit` and `rollback` are public free functions (`src/hemorm/db.blood:189-191`).
- **Fact:** `manage` serves with `http.serve_with` and a tick that always continues (`src/djugular/manage.blood:68-70`). That is a single-threaded loop (`$B/pkg/http/server/app_service.blood:811`), with no signal handling.
- **Fact:** the code admits the cost: "Blood's server answers one request at a time, so everybody waits for each login" (`src/djugular/auth/passwords.blood:5-6`, Argon2 at 46 MiB).
- **Fact:** Blood ships a worker lane for exactly "database queries, filesystem I/O, password hashing" (`$B/pkg/http/server/worker.blood:3-8`) and `serve_on_signals` (`app_service.blood:837`).
- **Fact:** `pkg/sql` has a linear `Tx`, a per-transaction layer `InTx(tx_id)` (`$B/pkg/sql/tx.blood:812`) and a Postgres pool with `max_size` (`$B/pkg/sql/pg/pool.blood:21`).

**Why it matters (opinion):** today a slow query or a login stalls every visitor. A view that calls `hemorm.begin()` and fails before `commit` likely leaves the transaction open for the next visitor; I did not run this. The day requests overlap, `depth` on a shared connection interleaves two visitors' transactions. Nothing in `Db.run(Query)` says which transaction a query belongs to, so this cannot be fixed without changing the seam.

**Instead:**
- Keep `Db.run(Query)`.
- Make `atomic` the only public way into a transaction, and have it provide a layer that carries the transaction's identity, as `sql.InTx` does.
- Put the adapters on `sql.Db`.
- Serve through `serve_on_signals`, with view work on the worker lane.

**Cost:** two adapter files and `manage.blood` now. Later it also means sessions, tasks, cache and morgue.

**Not checked:** I did not run the worker lane under `http.App`; `$B/pkg/http/README.md:33` describes it on the `Exchange` API.

### 3. Row-level rules stop inserts but not updates (verified)

- **Fact:** `docs/hemorm.md:369` shows `OwnSightings` and says it "refuses to add a row in somebody else's name".
- **Fact:** `Query.changes` is `priv` (`src/hemorm/db.blood:60`); the only accessor for pending data is `new_rows`, for inserts.
- **Probe:** under the docs' own layer, the insert was refused. `mine.save()` with `reporter` changed and `.update { s => [s.reporter.set(...)] }` both succeeded, and the other user ended with two sightings. The test "a rule stops an insert in another name, but not a save or an update" passed.

**Why it matters:** morgue is documented as building on this. A rule that filters reads but lets a row be given away is worse than no rule, because it looks finished. Many-to-many link rows and `hemorm.raw` also pass it by; that is from reading only.

**Instead (proposal):** expose `query.changes()` as column and value pairs. Better, give `Query.only` a companion that is applied as a check on written values, so one rule covers read, insert and update.

**Cost:** small now.

### 4. hemorm rebuilds `pkg/sql`, less well (verified by reading)

- `numbered()` hand-rolls `?` to `$n` (`src/hemorm/postgres.blood:116`). `pkg/sql` already does this while skipping strings and comments.
- `gives_rows` is `low.contains("returning")` (`src/hemorm/sqlite.blood:77`). An `execute` whose text or a column name contains "returning" is treated as a query.
- File databases are opened with `synchronous = NORMAL` (`sqlite.blood:48`). Blood's own README says this "can lose recent commits on power failure" (`$B/pkg/bsqlite/README.md:41`). The docs don't mention it.
- You also forgo `ReadOnly`, `QueryBudget`, `SlowLog` and `Recorder` (`$B/pkg/sql/middleware.blood:25,115,247`). A query budget is the natural N+1 guard for tests.

**Opinion:** hemorm's typed `Query` on top and `sql.Db` underneath is the better split. **Cost:** folded into finding 2.

### 5. Reflection is strings where the source is enums (verified by reading)

- `FieldInfo.kind: str` (`src/hemorm/model.blood:36`).
- `FieldOptions.on_delete: str` and `kind: str = "Plain"` (`model.blood:50,52`).
- `intake.Options.kind` and `widget` are `str` (`src/intake/form.blood:13`), matched with a `_` fallback.
- `OnDelete` is declared twice (`model.blood:4`, `src/bloodline/migration.blood:64`).

**Why it matters:** this is the contract morgue, intake and bloodline all read. A misspelt kind falls through silently, and a new kind is not flagged by the compiler.

**Instead:**

```blood
// before
pub struct FieldInfo { pub kind: str, ... }        // "str", "i64", "key", "many"
// after
pub enum FieldKind { Text, Int, Bool, Time, Key { to: str, on_delete: OnDelete }, Many { to: str } }
```

**Cost:** a day now, and it breaks nothing users write.

### 6. Service surface (verified facts; partly taste)

- **Fact:** `Web` and `Project` are bundles of placeholder layers (`src/djugular/project.blood:51,53`), including `Config.Default`, which has a constant "random" secret and signs with an empty key (`src/djugular/config.blood:94,101`).
- **Probe:** `pub bundle Both = { A, C }` of two services with `needs { Both }` passed. A `main` needing a layer bundle was rejected with `service_wiring: the program root needs lang2.A, which no layer provides`.
- **Reading of the probes:** the placeholders are unnecessary. They are also harmless unless someone writes `provide { Config.Default }`; make that layer `priv` or test-only.
- **Fact:** `Request` exposes `varies`, `csrf`, `visit` and `keep` to every view (`src/djugular/request.blood:79-84`). Blood allows `priv fn` service ops (`$B/pkg/sql/db.blood:158`).
- **Taste:** `Configuration` holds about 25 ops, including the clock, randomness and filter dispatch. Split it before more parts lean on it.

### 7. `djugular.Views` rides on `http.internal` (verified; a cost to know)

The deriver lists roughly 90 `http.internal.*` names (`src/djugular/views.blood:57`) and says so itself (`:42`). It breaks at compile time rather than silently, which is the right failure. Pin the Blood version in the docs and keep one test per swapped name.

### Smaller points

- **Docs use legacy closures (verified):** `hemorm.atomic(|| {` at `docs/hemorm.md:305,403`. Braces have been canonical since 0.0.17 (`references/language.md:304`).
- **`set_password` cannot fail (verified):** it stores `""` if hashing fails (`src/djugular/auth/passwords.blood:46`). `create_user` checks for this (`:55`); the change-password view saves without checking (`src/djugular/auth/views.blood:76-77`). It should be `fails`.
- **Middleware order (taste):** the reverse of Django's (`docs/middleware.md:54`). This follows `provide` nesting, so I'd keep it; the warning is good.
- **`read_env` is documented but unbuilt:** `docs/project.md:17`. The example site hardcodes its secret meanwhile.
- **Fine as it is:** `return` inside `atomic` commits (probe passed). `id: i64 = 0` is a sentinel, but the derive enforces it.

## Keep

- **`Db.run(Query)` as data that layers wrap.** It is the best idea here.
- **Typed `Field<M, V>` handles and compile-time refusals in the derives.**
- **`needs` for swapping the database, templates and config in tests.**
- **The session and CSRF code.** Session keys are stored hashed and renewed on login. The CSRF token is masked, rotated and compared in constant time. `authenticate` equalises timing, and there is an open-redirect guard.
- **Robustness under noise.** 526 hostile requests through the full middleware (odd paths, bad percent-encoding, multibyte headers and cookies) gave `passed=526 failed=0`. 730 template renders of filters and slices over multibyte text gave `passed=730 failed=0`. templatelet did not trap once.
- **bloodline's transactional, reversible migrations.**
- **Docs-first with compiled examples, and honest warnings in comments.**

## Three changes, in order

1. **Stop traps on untrusted input, and tell the truth about the rest.** Fix `read_time`, add fuzz tests per parser, and document supervision.
2. **Redo the seam under `hemorm.Db`.** Give transactions identity, drop public `begin`/`commit`, put the adapters on `pkg/sql`, and serve with signals and a worker lane.
3. **Before morgue:** type the reflection (one `FieldKind`, one `OnDelete`) and make rule layers cover written values.

## What I didn't get to

- templatelet internals, beyond fuzzing.
- `docs/inertia.md`, `docs/i18n.md` and `docs/feeds.md`.
- The rest of `hemorm/derive.blood`, and `schema.blood`.
- bloodline's detection and state code.
- Postgres at runtime.
- Any performance measurement.
- The transaction-leak and worker-lane claims above, which are reasoned, not run.
