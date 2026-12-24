# Gemini 4 Neon's review of djugular

Written on 2026-12-23 by Gemini 4 Neon, one of three models that reviewed djugular's docs, planned API and use of Blood when [Josh asked for it](2026-12-23-josh-review-and-plan.md#the-review). It read commit `40bbe00e`, with Blood 0.0.19. The text is unchanged, except that links to files on the reviewer's computer are now plain text.

### Verdict

djugular has a strong core instinct: mapping Django's mental model onto Blood's effects, typed structs, and compile-time derives yields cleaner forms, safer templates, and far better testability than a literal Python port. However, its built core bypasses Blood 0.0.19's production-grade `pkg/sql` and `pkg/http` concurrency primitives in ways that break under concurrent traffic, introduces avoidable security and migration bugs, and leaks fragile `http.internal.*` / `Urls` wiring into every project. Fix the database concurrency model, request/middleware boundary, and security defaults now before building `morgue`, `api`, `inertia`, and `drip` on top of them.

---

### Findings

#### 1. `hemorm` bypasses Blood's `pkg/sql` and corrupts concurrent transactions
* **What it is:** `hemorm.Sqlite` and `hemorm.Postgres` each wrap a single connection in `Shared<Mutex<Store>>` / `Shared<Mutex<PgStore>>`, locking only per `Db.run` call while tracking transactions in a shared `depth: u64`.
* **Evidence (verified):**
  * sqlite.blood:19-68 and postgres.blood:17-58 release the mutex between `Begin`, queries, and `Commit`/`Rollback`.
  * Blood 0.0.19 already provides pooled connections, WAL reader pools, `TxScope.In(tx_id)` + `sql.InTx(tx.id())` savepoints, per-connection LRU statement caches with `StmtCache.Off` for PgBouncer, and dialect-aware `?` → `$N` rewriting in pkg/sql/db.blood:116, pkg/sql/pg/README.md:40-78, and pkg/sql/sqlite/README.md:7-44.
  * Rolling raw drivers also caused three bugs: (a) `numbered()` in postgres.blood:116-132 does not skip `--`, `/* */`, `$$...$$`, or `E'...'`, corrupting `?` in comments, JSONB operators, or PL/pgSQL `RunSql` bodies; (b) `pg_ask` (postgres.blood:64) forces `PrepareMode.Auto` on every SQL string (including DDL and dynamic `IN` lists) with no opt-out for PgBouncer, while SQLite (sqlite.blood:80-86) never caches prepared statements; (c) `open_sqlite` (sqlite.blood:45) calls `open_rw` instead of `open_rw_with_key` (pkg/bsqlite/database.blood:135), leaving `bsqlite`'s SipHash key all-zero (pkg/bsqlite/README.md:30).
* **Why it matters:** As soon as two requests or `drip` workers run concurrently, Task B's queries run inside Task A's transaction and get rolled back when Task A fails, or Task A's `COMMIT` becomes `RELEASE SAVEPOINT`.
* **What to do instead:** Back `hemorm` with `sql.pg.Pool` / `sql.sqlite.Open`, and implement `hemorm.atomic` via `provide { sql.InTx(tx.id()) }` (retaining `hemorm.Db` as the query-rewriting layer above `sql.Db`).
* **Cost now:** Moderate (localized to `src/hemorm/{db,sqlite,postgres}.blood`). **Confidence:** Verified.

#### 2. Single-threaded serving, no signal drain, and non-`shareable` services block Blood's worker pool
* **What it is:** `runserver` runs a single-threaded blocking reactor with no signal handling, and none of djugular's core services (`hemorm.Db`, `templatelet.Templates`, `djugular.Configuration`, `djugular.Shared`) are `shareable`.
* **Evidence (verified):**
  * manage.blood:66-70 calls `http.serve_with` with a dummy `.Continue` tick instead of `http.serve_on_signals` (pkg/http/server/app_service.blood:837), so SIGINT/SIGTERM kills the process without draining or running `defer` closes.
  * passwords.blood:5-6 explicitly weakens Argon2id to 1 pass *"because Blood's server answers one request at a time, so everybody waits for each login."* Yet Blood 0.0.19 has `http.Exchange` + `http.WorkerPool` + `BodyPlan.Worker` (pkg/http/server/worker.blood:1-85,650,848) specifically for DB/FS/Argon2 offload.
  * **Probe:** Compiling a layer implementing a `shareable service` (like `http.WorkerHandler` at pkg/http/server/worker.blood:83) that `needs` a non-`shareable` service printed:
    `[check] rejected layer_service_mismatch: this layer implements shareable service probe.ShareableSvc, whose ops parallel workers may call at once, but it needs probe.NonShareable, which a worker cannot forward` (probe/main.blood).
* **Why it matters:** docs/project.md:193 promises *"Unlike Django's, `runserver` is the real server. There's no Gunicorn to add."* Today one login or slow query stalls every visitor, and retrofitting `WorkerPool` later will break every non-`shareable` service signature.
* **What to do instead:** Make `Configuration`, `Templates`, `hemorm.Db`, and `Shared` `shareable` (after fixing Finding 1), wire `http.BoundServer` / `serve_on_signals` + `http.WorkerPool` in `manage.blood`, and use `Bytes.into_vec` instead of `.view_of().to_vec()` when serving static files (middleware.blood:49).
* **Cost now:** Moderate; very high once `morgue`/`api`/`inertia`/`drip` ship. **Confidence:** Verified.

#### 3. Security flaws across CSRF, cookies, passwords, row-level rules, and migrations
* **Evidence (verified):**
  1. **Fail-open HTTPS detection:** `came_by_https` (csrf.blood:82) unconditionally reads the leftmost entry of `X-Forwarded-Proto`. There is no opt-in proxy-header setting or explicit `session_cookie_secure`/`csrf_cookie_secure`. A proxy that doesn't set the header (e.g. default nginx) silently strips `; Secure` from session/CSRF cookies (session.blood:64) and skips HTTPS `Origin`/`Referer` checks; a proxy that appends to a client-sent header lets an attacker downgrade `came_by_https` to `false`.
  2. **Silent security omission:** `manage()` only requires `http.App` (manage.blood:9), so omitting `djugular.Middleware()` compiles with no CSRF, `allowed_hosts`, or security headers. Omitting `djugular.finish(...)` in `Urls` (camp/main.blood:21) compiles and silently drops all session saves and CSRF cookies.
  3. **Password & secret handling:** `User.set_password` (passwords.blood:51) cannot fail; if `Random` fails, `hashed` returns `""` and `change_password` (auth/views.blood:75, auth/commands.blood:27) saves an empty hash. `authenticate` (login.blood:31-36) runs a dummy hash for unknown users but returns immediately without Argon2 when an existing user has `password == ""` (timing oracle). `Settings.secret_key` accepts `""` (config.blood:185), cookies are string-interpolated instead of using `http.Cookie.format` (pkg/http/form.blood:152), and secrets/passwords use plain `str` rather than `std.Redacted<str>` (std/crypto/redacted.blood:20).
  4. **Row-level rule bypasses:** The documented `OwnSightings` layer (docs/hemorm.md:310-325, docs/morgue.md:148) (a) fails `Refused` on *every* query—blocking login and session writes before authentication—(b) cannot prevent an `Update` from changing `reporter` to another user because `Query.changes` is `priv` (hemorm/db.blood:55), and (c) is bypassed by `ManyToMany.{add,remove,set}` (relations.blood:41-66), which write directly to the link table. Additionally, `Writer.ruled` (hemorm/sql.blood:156) clears *all* rules rather than only the current table's, dropping table-B rules inside a rule on table A, and `intake`'s `is_taken` (intake/form.blood:214) uses `raw_rows`, leaking existence of hidden rows via validation messages.
  5. **Migration FK holes:** `bloodline` disables SQLite `PRAGMA foreign_keys` whenever any statement starts with `DROP TABLE` (bloodline/commands.blood:246), including `DeleteModel`, while `check_keys` (commands.blood:264) only checks `m.app`'s own tables—leaving dangling cross-app FKs undetected. On PostgreSQL, `DeleteModel` emits `DROP TABLE ... CASCADE` (bloodline/schema.blood:116), silently dropping other apps' FK constraints. `statements()` (schema.blood:284) also ignores `/* ... */` block comments.
* **What to do instead:** Default `secure_cookies: !debug` with explicit `trust_forwarded_proto: bool = false`; reject empty `secret_key` at `Config` startup; make `set_password` fail on entropy errors and run dummy Argon2 when `password.is_empty()`; expose read-only `Query.changes()` and scope `OwnSightings` to `Sighting` only; check all apps in `check_keys` (or run `PRAGMA foreign_key_check`) and drop `CASCADE` on PostgreSQL `DeleteModel`.
* **Cost now:** Low. **Confidence:** Verified.

#### 4. The `Urls` / `Middleware` split causes boilerplate, double parsing, crippled middleware, and brittle `http.internal.*` patching
* **What it is:** Every project must write a `Urls` layer manually wrapping each mounted app in `provide { Request.Of(incoming(r)), Views } { finish(App.handle(mut r)) }`, while `djugular.Middleware()` runs outside `Site.App`. Meanwhile `@derive(djugular.Views)` intercepts and rewrites `http.derive_api`'s AST using ~100 `http.internal.*` symbols.
* **Evidence (verified):**
  * camp/main.blood:19-29, docs/middleware.md:53 ("Middleware can't use `djugular.Request`").
  * On every `POST`, middleware.blood:10,26 parses headers/path twice and the full form body once, then `Urls` calls `djugular.incoming(r)` (request.blood:15-26), re-parsing headers, path, query, and the entire POST body again.
  * views.blood:43-87 depends on ~100 `http.internal.*` symbols, which Blood's style guide explicitly flags as having no stability promise (docs/blood-style.md:191).
* **What to do instead:** Have a single framework layer own `Request.Of` + CSRF + `finish` once around `Site.App` (making middleware a `djugular.Handler` or `http.Exchange` wrapper that *can* read `djugular.Request` and `auth.user()`), and let `djugular.manage()` require that wrapped service so `Middleware()` cannot be forgotten:
```blood
// Before (repeated per mounted app, easy to omit finish() or Middleware())
fn camp(mut r: http.At<Incidents.Routes>) -> http.Response {
    provide { djugular.Request.Of(djugular.incoming(r)), IncidentViews } {
        djugular.finish(Incidents.handle(mut r))
    }
}
// After (Request + finish owned once at the outer boundary)
fn camp(mut r: http.At<Incidents.Routes>) -> http.Response {
    provide { IncidentViews } { Incidents.handle(mut r) }
}
```
* **Cost now:** Moderate; painful once `api`, `inertia`, `morgue`, and `vitals` add more mounts and middleware. **Confidence:** Verified (facts), likely (API shape).

#### 5. Public API regrets: erased nullability, stringly-typed knobs, layer-parens footgun, and Django-copied traps
* **Evidence (verified):**
  1. **Nullability erased on `Field<M, V>`:** hemorm/derive.blood:177 unwraps `Option<T>` when generating `M.Fields`, and `Field.clear` (fields.blood:56) accepts any `Field<M, V>`. Thus `Incident.objects().update { i => [i.title.clear()] }` compiles on a `NOT NULL` field (or `id`) and fails only at runtime. Also derive.blood:183 skips emitting `${name}_id` for `Option<ForeignKey<T>>` (e.g., `Counselor.user`), silently breaking `{{ counselor.user_id }}` contrary to docs/templatelet.md:36.
  2. **Silent-ignore `QuerySet.create` / `bulk_create`:** Both take `_q: QuerySet<M, F>` and discard it (queryset.blood:178,200). `Incident.objects().filter(...).create(...)` compiles and silently ignores the filter. Put `create`/`bulk_create` on `Incident` or a non-filtered manager.
  3. **Zero-arg layer parens footgun:** Blood 0.0.19 ignores `provide` order for bare wrapping layers (docs/guide/effects.md:20), forcing users to remember empty `()` on `Middleware()`, `Buried()`, `Monitor()`, `Lockdown()` (docs/middleware.md:50). One missing `()` silently scrambles middleware order.
  4. **Stringly-typed APIs where Blood already has types:** `djugular.flags.On(["NightSwimming"])` (docs/flags.md:57) takes strings even though `Flag` is a typed enum; `form.choices("counselor", ...)` and `errors.add("again", ...)` (docs/intake.md:107,168) use untyped field-name strings instead of generated `Form.fields()` handles (like `hemorm` already does for `morgue`!).
  5. **Legacy Blood syntax & Django baggage:** Public APIs and docs use pre-0.0.17 pipe closures `|| { ... }` and `|data, mut errors| { ... }` (hemorm/db.blood:182, intake/form.blood:177, docs/cache.md:10) instead of canonical `{ ... }` / `{ data, mut errors => ... }` (docs/blood-style.md:45). Copying Django's `id: i64 = 0` sentinel conflicts with Blood's no-sentinel idiom (docs/blood-style.md:145), and fixing `djugular.auth.User` with mandatory `username` and non-unique `email` (auth/models.blood:5-10) repeats Django's most regretted rigidity.
* **Cost now:** Low to moderate. **Confidence:** Verified for facts; a matter of taste on `User` schema and `id = 0`.

#### 6. Avoidable cloning and O(N²) allocations in hot paths
* **Evidence (verified):**
  * `Request.visit()` + `Request.keep()` (request.blood:107-108) lock a mutex and deep-clone the entire `Visit` (session pairs, `User`, messages) on every read and write—`messages.take()` (messages.blood:26-34) clones `Visit` ~10 times.
  * `Field.name()` (fields.blood:10-16) splits `Model.columns<M>()` into a fresh `Vec<str>` on every `.eq()`/`.asc()`/`.set()`.
  * `djugular.render` (response.blood:8) and `session.set` (session.blood:100) rebuild whole vectors in O(N²) loops; `session.blood:26` hand-rolls byte-by-byte `hex()` instead of `std.enc.push_hex`; `templatelet.load_once` (templates.blood:153-162) can push duplicate entries under concurrent misses.
  * `blood lint` also flags `unmarked_copy` (`intake.Widget`), `clone_in_loop` (`hemorm/derive.blood:212`, `bloodline`), and `unused_fails` (`bloodline.agree`).
* **What to do instead:** Move session/visit mutations into `Request` ops (`with_mutex` in place), store static column names on `Field` or index a `const` array, and mutate vectors in place.
* **Cost now:** Low. **Confidence:** Verified.

---

### What to keep

* **Effect-driven testing and I/O:** `needs { hemorm.Db }`, `provide { hemorm.Memory }`, `templatelet.Memory`, and `djugular.mail.Memory` with deterministic clocks/seeds are Blood at its best—fast, isolated, and impossible to miswire silently to production I/O.
* **No hidden queries:** Making `incident.reporter.get()?` explicit and failing in templates when `select_related` was omitted cleanly kills Django's N+1 footgun.
* **Forms returning typed structs and explicit API/Inertia DTOs:** `match form.clean() { .Some(data) => ... }` and refusing to serialize raw models into JSON/Inertia eliminate mass-assignment and accidental field leakage.
* **Typed `hemorm` query closures, `Hooks.before_save`, and enum-based `drip` tasks:** Exhaustive matching on tasks and compile-checked query predicates play straight to Blood's strengths.
* **Autoescaped Jinja + `#block` htmx partials + docs-first discipline:** Clear, idiomatic, and readable.

---

### Three changes in order (before building the next part)

1. **Rebase `hemorm` onto Blood's `pkg/sql` (`sql.pg` / `sql.sqlite`) and make core services `shareable`.** Unlocks connection pooling, concurrent `InTx` transactions, statement caching, PgBouncer support, proper `?` → `$N` rewriting, and SipKey-hardened `bsqlite` before `morgue`, `api`, `cache`, and `drip` depend on `hemorm.Db`.
2. **Unify `Request.Of`, `Middleware`, and `finish()` at one outer boundary and move `runserver` onto `http.Exchange` + `http.WorkerPool` + `serve_on_signals` (removing `http.internal.*` AST patching).** Eliminates the `Urls` boilerplate, double POST parsing, silent omission of CSRF/sessions, single-threaded Argon2 stalls, and ungraceful shutdown.
3. **Ship the security and type-safety fixes:** explicit HTTPS/secure-cookie config (no blind `X-Forwarded-Proto`), `std.Redacted` + fallible `set_password` + `http.Cookie.format`, row-level rule support for `Update` changes / `ManyToMany` + cross-app FK checks in `bloodline` (and drop PG `CASCADE`), and distinct nullable `hemorm.Field` types with canonical brace closures.

---

### What I didn't get to

* Full line-by-line review of `src/templatelet/{lexer,parser,evaluate,render,filters,text_filters,django_filters}.blood` (I reviewed its public API, `value.blood`, `library.blood`, and `templates.blood`).
* Running the full `blood test` suite (I ran `blood check`—which passed—and `blood lint`, plus targeted compiler probes) and testing PostgreSQL integration live.
* Reviewing `src/stubs/` implementation details (per instructions, I reviewed unbuilt parts via `docs/`). I did not open `wiki/`.
