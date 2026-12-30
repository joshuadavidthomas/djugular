# Blood

The parts of [Blood](https://blood-lang.org) that shape djugular, as of v0.0.28, updated 2026-12-30. Blood is changing daily, so check a fact here against the pinned version in [workspace.blood](../workspace.blood) before relying on it. Most of the baseline comes from [Blood's docs and source](raw/2026-12-23-blood.md). Bullets marked *tested* were compiled with 0.0.19 ([first set](raw/2026-12-23-blood-api-probes.md#results), [second set](raw/2026-12-23-blood-api-probes-2.md#results), [building templatelet](raw/2026-12-23-templatelet-first-slice.md#blood)), or came up in building and upgrading [src/](../src).

## Version policy

Josh decided that djugular stays in lockstep with new Blood releases and recommends everyone trying djugular stay on the latest Blood version too, since Blood is a fast-moving new language. Upgrades land in their own commit (`workspace.blood`, `package.lock`, CI, generated Dockerfiles, docs, and skills together).

## Before relying on it

- It is early pre-alpha, with no backward compatibility before 1.0, and its ownership checker has known gaps.
- **A program can pass `blood check` and then refuse to build,** with `BIR ownership rule UseUninit`. It happens when a block uses a value that's given away later, unless the function that takes the block is `@inline`. 0.0.21 still does it. *Tested.*
- **`blood test` sometimes hangs,** waiting to open a file in its cache, when several run at once. Running it again works.
- **Its server answers one request at a time,** unless the program gives it workers, and its own workers can't use a database. [djugular brings its own](parts/views.md#several-requests-at-once). *Tested.*
- **A trap stops the whole program,** with exit code 101, and nothing can catch it: a number too big for its type, or text cut in the middle of a letter. In a server, that's every visitor. Random tests are good at finding them. *Tested.*
- **Its SQLite can't open every SQLite file.** It refuses one with an index on an expression, and Neon adds R-Tree tables, UTF-16 and `auto_vacuum`. A computed default works since 0.0.21. *Tested,* the first and last on 0.0.21.
- **Its SQLite handles the write-ahead log differently.** A connection that has run `BEGIN`, or waits its turn to write, holds a place in the log, so a checkpoint that restarts it fails as busy. Starting the log again empties the file first. [*Tested*](sources/2026-12-24-backup-copying-test.md) on 0.0.21.
- **Its SQLite looks through the whole file before the next write,** if another connection has started the log again. That's about 90 ms for 1 GB. Doing it on the connection that writes avoids it. [*Tested*](sources/2026-12-24-bloodbank-tests.md) on 0.0.21.
- **On Linux, a signal can end the program even if it listens for it.** Only threads that start after `std.sys.Signals.open` leave signals alone. A Mac doesn't show it. [*Tested*](sources/2026-12-24-bloodbank-tests.md) on 0.0.21.
- Its cryptography and TLS are unaudited. Blood's own advice for a production server is to handle TLS in front of it with something like Caddy or nginx. Django's signing, sessions and password hashing would rest on the same cryptography. It does have Argon2 for passwords, marked as not for production. Since 0.0.27, `tls.Tls` and `crypto.Crypto` are explicit capabilities with no `default` layer, so `djugular.Host` cannot provide them; apps provide `tls.Unaudited` (and `crypto.Unaudited` for PostgreSQL) in `main` and tests. *Tested on 0.0.28.*
- **Strict direct dependencies (`undeclared_dep`).** A package must declare every package whose symbols it names directly (including `djugular.env`, `html`, `tls`, `tls.io`, `crypto`, and `sql.sqlite`), rather than relying on transitive dependencies through `djugular`. Root `Grant` entries also require `source: .Blood` or `.Git { ... }`, and `bsqlite` / `sql.sqlite` require `.Random` in `caps` and `std.sys.Random` in scope (`std.sys.Random.Fixed` in deterministic tests). *Tested on 0.0.28.*
- **Non-entry helpers cannot provide `sql.sqlite.Memory` or `sql.sqlite.Open`** unless they hold `sql.Db, sql.sqlite.Sqlite` in `needs`; database layers belong in `main` or `test`. *Tested on 0.0.28.*

## What it gives djugular

- **Declared effects.** A function that uses the database says `needs { sql.Db }`, and a test provides a different database. Django does this with settings and test database setup.
- **Code generation from a struct.** `@derive` runs an ordinary Blood function at compile time, and outside packages can write their own. This is how a model or a template context can know its fields. *Tested* for both.
- **SQL.** The `sql` package has SQLite and PostgreSQL adapters, transactions, bound parameters and typed columns. There is no MySQL or Oracle. Both keep a pool, and `sql.tx` starts a transaction as `DEFERRED`, so one that writes should be `sql.tx_write`. *Tested.*
- **Tests with random values.** `test "…" (seed: u64)` runs with 8 seeds, or as many as `--seeds` says, and `std.tape.fresh(seed)` makes text and numbers from one. A failure names its seed. *Tested.*
- **HTTP.** The `http` package has a server, routing, forms, and cookies; escaped HTML lives in the separate `html` package (`html.Buffer`). It has no support for file uploads (multipart). Since 0.0.28, `http.derive_api` nests generated route items under `{T}.Http.*` (`Routes`, `Url`, `App`, `handle`, `Client`); `djugular.Views` keeps the same `{T}.Http.*` layout (plus `{T}.Http.urls`). *Tested on 0.0.28.*

## What works differently from Python

- **No looking up a field by name while running.** Reflection happens only at compile time. Django's templates and ORM both do this constantly.
- **Closures can't be kept.** They can only be passed straight to a call. A function pointer, `fn(A) -> B`, can be stored in a struct field, but a list of them can't be copied. *Tested.*
- **Tasks can't share a function pointer.** A layer whose settings hold one can't be used from `fork`, or by a server's workers. A `@derive` on the function that makes a layer does the same job, and can use services. *Tested.*
- **A list of tasks to wait for** has to be joined to the end, so `join(..)?` on the first of two is refused. `all { a()?, b()? }` runs both and passes on an error. *Tested.*
- **A function pointer can't use a service** such as the database, and neither can a trait's function. So Django's `urlpatterns`, a list of views, isn't possible. Blood's `http.Api` derive makes routes from a service instead. *Tested.*
- **A service is fixed where it's provided.** Code that's given its services in `main` doesn't see one that middleware swaps in later. To give views something for one request, provide the views inside that request. *Tested.*
- **Layers keep their order only when written with parentheses.** The last listed is outermost. *Tested.*
- **A layer can't change its own values,** so state that changes needs a `Mutex`: `let store: Shared<Mutex<Store>> = Shared.new_mutex(..)` in the layer, with a `defer` that releases it. *Tested.*
- **A layer's setup has to be plain calls to your own functions.** `let store = new_store()` works, and so does `defer close(move store)`. A block there, or `std.sync.Shared.new_mutex(0)` in some places, is refused with `unsupported construct: layer_step`. *Tested.*
- **An `assert` can't be right inside a `provide` whose layer owns something,** such as a database, in a function that isn't a test. Give the value back and check it outside. *Tested.*
- **A derive sees only its own attributes,** on other structs too. So the fields of an included struct say `@hemorm.Model(..)`. *Tested.*
- **A layer in another package can't write a service's function that returns a `Shared<T>`.** It can pass it through with `..`. *Tested.*
- **A function that provides a layer has to hold what the layer needs,** unless it's `main` or a test. The error asks for the service the layer provides, which is the wrong one. *Tested.*
- **A bundle gives several layers one name, but takes no arguments.** *Tested.*
- **A PostgreSQL address has to name a user:** `postgres://camp@localhost/camp`. *Tested.*
- **A function can be named under a service,** such as `Request.htmx()`, and used by whoever holds it. *Tested.*
- **`http` says little about where a view is.** Its contract names a view only by its function, and the `/` of an app mounted at `/camp` is `/camp`, with no slash. *Tested.*
- **A `priv` method can only be called in its own file,** while a `priv` function works across its package. *Tested.*
- **Traits have no associated types,** and one can't extend another. Default methods work. *Tested.*
- **No inheritance, and no taking in another struct's fields.** A derive can read a nested struct's fields, but it can't add one to the struct it's on, or write a service. Services can't be generic. [What hemorm does instead](parts/hemorm.md#what-replaces-inheritance). *Tested.*
- **A layer can wrap the service it provides,** as `super()` would, and Blood's own `sql` does. One that needs something which itself needs that service has to go in a `provide` inside the first. *Tested.*
- **Only the package that owns an error can say its HTTP status,** and a service that derives `http.Api` needs a status for every error it declares. [`djugular.Views`](parts/views.md#direction) gets around it. *Tested.*
- **Trait objects are doubtful.** The parser accepts `dyn Trait`, but the docs don't explain it and Blood's own packages don't use it.
- **A derive sees one type and what it refers to,** not every type in the program. Something has to list a project's models.
- **A layer's `needs` spread to its users.** A layer that needs the clock can't be provided in a test that doesn't provide one. *Tested.*
- **Upper and lower case map one letter to one,** so `ß` stays `ß`, and there's no Unicode normalization. *Tested.*
- **A worker can't use a service that isn't `shareable`,** and `sql.Db` isn't. It can borrow PostgreSQL's pool by name, with `sql.pg.Pooled(pool)`. *Tested.*
- **An `@inline` function can't be called inside a `provide` whose layer takes an argument,** in the same function: `a layer state argument that is not a place cannot be expanded yet`. Put the body in a function of its own. *Tested.*
- **`[..].contains` works on a `Vec` and not on a fixed array,** and `if x is .A | .B` needs a `match`. *Tested.*
- **A closure in braces can't end the call in the header of an `if`, `while` or `for`.** The brace is read as the block. Put the closure inside the parentheses: `filter({ w => .. })`. *Tested.*
- **A layer can use `..` for one service only.** One that offers two has to write out every function. *Tested.*
- **A layer can only offer a `shareable` service if what it needs is `shareable` too.** *Tested.*
- **`try` catches one kind of error.** A call that can fail with two needs `try { .. } catch { .. }`, or an `Option` to drop them both into. *Tested.*
- **Its TLS can take over an open connection,** as SMTP needs, but it only speaks TLS 1.3. *Tested.*
- **`blood run` leaves out a file named `tests.blood`,** as it does `*_tests.blood`, but `blood check` and `blood test` read it. Code in one passes every check and then won't build. *Tested.*
- **No arithmetic operator overloading,** so expressions like Django's `F("votes") + 1` become method calls.
- **Generic storage and derives (0.0.28):** generic functions storing or returning `T` inside containers or structs require `T: std.Storable`, and `std.meta.block_stmts` always produces `()` (use `std.meta.block_tail` when a generated block returns a value). *Tested on 0.0.28.*

## Where to look things up

- [Guides and reference, by topic](raw/2026-12-23-blood.md#language)
- `blood guide <topic>` prints the guides offline.
- [Artery's porting playbook](raw/2026-12-23-artery-porting-playbook.md) lists pitfalls its author ran into with 0.0.19.
