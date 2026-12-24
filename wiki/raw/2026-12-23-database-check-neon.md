# Gemini 4 Neon's check of the database plan

Written on 2026-12-23 by Gemini 4 Neon, one of two models that [Josh asked](2026-12-23-josh-review-and-plan.md#the-double-check) to check an agent's plan for moving the databases onto Blood's `sql` package. The claims it numbers are that agent's. The text is unchanged, except that links to files on the reviewer's computer are now plain text.

### 1. Verdict

**Yes, with changes.** Moving both SQLite and PostgreSQL onto Blood's `sql` package is viable, and the core concurrency model works. However, four changes are needed before building:

1. **Upgrade to Blood 0.0.21 first.** It already passes `blood check` on djugular unchanged, fixes 0.0.19's frozen `sql.sqlite` clock (`CURRENT_TIMESTAMP`), fixes computed `DEFAULT (...)` rejection (Claim 7), and adds `pg.Config.options` (`-c TimeZone=UTC`).
2. **Replace the `WorkerPool` + `WorkerHandler` hand-off with a direct `http.WorkerLane` implementation** (one channel hop, one worker set, sound shutdown, streaming preserved).
3. **Wire `hemorm.OnSql()` (and user `hemorm.Db` layers) per worker/request**, not once at startup—naive `sql.InTx` breaks outer `hemorm.Db` layers due to Blood's lexical effect binding.
4. **Fix ORM/backend gaps exposed by testing:** handle `sql.pg` returning `Val.Text` for PostgreSQL `NUMERIC` (`AVG`), don't surface racy pool-global `last_server_error()` to users, and use `TxMode.Immediate` explicitly.

---

### 2. Claim-by-Claim Summary

| # | Status | Evidence |
|---|---|---|
| 1 | **OVERSTATED** | Ran 4W+4R forked tasks on `sql.sqlite.Open(readers: 4)` with `sql.tx_write`+`InTx`+savepoints: `writes_ok=200 reads_ok=800 errs=0 final_val=200 leaked_sp=0`. Agent's `forkserve` never ran a transaction; 0.0.19 `sql.sqlite` also freezes `CURRENT_TIMESTAMP` (`2026-12-15 16:00:00`) and routes `Query` PRAGMAs to readers (`foreign_keys=0`). |
| 2 | **OVERSTATED** | Confirmed `WorkerHandler` cannot `needs { sql.Db }` (`layer_service_mismatch`). Agent's `forkserve` hand-off is unsound (blocking send/recv shutdown deadlock, drops streaming `Outcome`s, clones `req` and recompiles routes per request, doubles worker tasks). Implementing `http.WorkerLane` directly compiles and works cleanly. |
| 3 | **CONFIRMED** | Release open on 105 MB (`plain_800000.db`) took 52.3 ms (`trusted=false`) vs 3.5 µs/query; `trusted=true` drops open to 0.71 ms, but 8 concurrent WAL opens still failed 7–8/8 (`Error.Busy`) because `bsqlite.Database.open_rw` takes nonblocking `fcntl`/`guard_main_alone`/SHM locks before `set_busy_timeout`. |
| 4 | **OVERSTATED** | Ran release HTTP load test on `DirectWorkerLane`+`sql.sqlite.Open(readers: 4)`: 22,888 read/s; mixed 9,804 read/s + 5,213 tx-write/s + 30 concurrent `sqlite3` writes, 0 errors, 0 lost rows (`total=20887`). Agent's `forkserve` only ran `GET`, scanned `WHERE id < 50`, and skipped transactions, POST bodies, contention, and crashes. |
| 5 | **CONFIRMED** *(with redesign)* | Built and ran mini-hemorm on `sql` for both `sql.sqlite.Open(readers: 4)` and Postgres 16 (4 concurrent workers, `Buried()` layer, nested `atomic`, `BEGIN IMMEDIATE`, read-your-own-writes, errors, SQLite table-rebuild migration: `60/60 ok, 0 err`). Proved naive `sql.InTx` breaks outer `hemorm.Db` layers; found Postgres `AVG()` `Val.Text` and SQLite `NotNull` error loss. |
| 6 | **CONFIRMED** *(with caveats)* | Ran on file-backed `sql.sqlite.Open` (agent's `pragprobe` used in-memory `bsqlite`): defaults WAL/`synchronous=1`/`busy_timeout=5000`/`foreign_keys=1`/`cache_size=-16384`; `cache_size` works; `mmap_size` stays `0`; `temp_store=MEMORY` and `journal_size_limit` fail `Error.Usage`; `wal_autocheckpoint=0` works. `sql.tx` is `DEFERRED` (must use `tx_write`/`.Immediate`); Litestream is plausible on Linux/macOS but untested. |
| 7 | **CONFIRMED** *(0.0.19; fixed in 0.0.21)* | On 0.0.19, `default_1000.db` and `DEFAULT (lower('ABC'))` fail `sql.Error.Usage` (`bsqlite.Error.Unsupported`) in both `sql.sqlite.Open` and today's `hemorm` (`open_rw`). Also refused: expression indexes, `auto_vacuum=FULL|INCREMENTAL`, R-Tree, UTF-16 (`Error.Internal`). Fixed for computed defaults in 0.0.21. |
| 8 | **CONFIRMED** *(with race)* | Ran `NamedPostgres(url)` on Postgres 16: lazy open (`idle=0` before first query; dead port fails only on query), 8 concurrent tasks `200/200 ok (total_rows=201)`. Proved `last_server_error` races (`3/100` cross-task SQLSTATE mismatches); agent's `named` was never run and unsafely exposes it. |
| 9 | **CONFIRMED** | Ran both halves on Postgres 16: raw `pg.Conn` (today's `hemorm`) returned `Ok(command_tag=ROLLBACK)` with `rows_kept=0` after a caught error; `sql.pg` returned `Err(Error.Transaction)` with `rows_kept=0` and preserved primary `23505`. |
| 10 | **CONFIRMED** *(10a ran; 10b–f code read)* | 10a ran: `read_time("2026-01-01T00:00:0é")` trapped `utf8_boundary` (exit 101, kills whole process even in a fork). 10b–f verified in repo source, with extra sites missed by the prior agent (see §3). |
| 11 | **OVERSTATED** | Order needs two changes: upgrade to Blood 0.0.21 first, and pull single-place request handling ahead of (or into) the DB/server move so per-worker `hemorm.OnSql()` + user `hemorm.Db` layers wire once. |
| 12 | **CONFIRMED** *(ran on 0.0.21)* | Verified SHA-256 of Blood 0.0.21 and ran probes + `blood check` on a repo copy (`ok: check`). 0.0.20/0.0.21 fix Claim 7 (`default_1000.db` opens & inserts), fix frozen `sql.sqlite` clock (`needs { std.sys.Clock }`), and add `pg.Config.options`. Claims 1–4, 6, 8–9 unchanged. |

---

### 3. What Was Wrong, Missing, or Overstated

- **Claim 1 & 4 (`forkserve` flaws):** forkserve/main.blood never called `sql.tx`/`InTx`/`savepoint`, only mounted `GET /*rest`, queried `WHERE id < 50`, and recompiled routes per request. In 0.0.19, `sql.sqlite` never calls `set_clock_wall_ns`, so `SELECT CURRENT_TIMESTAMP` returned `2026-12-15 16:00:00` (breaking `bloodline`'s `default: .Some("now")`). Also, `BatchKind.Query` on `PRAGMA foreign_keys` hits a WAL reader (`0`) while the writer has `1`.
- **Claim 2 (hand-off soundness & limits):** `forkserve` pairs `WorkerPool` + `WorkerHandler` with a blocking `jobs.send`/`reply.recv` channel to 2 tasks. On shutdown with a full queue or hung view, `pool.close()` cannot wake `jobs.send` or `reply.recv`, deadlocking `workers.join_ok()` before `Channel.close(jobs)`. It also forces buffered `http.Response` (no `Outcome.Pull`/`Sse`/`Pipe`) and doubles worker tasks against `carrier_limit` (measured `Tasks.width=18, carrier_limit=286, WorkerPool.max_workers=214`). On our direct `DirectWorkerLane` test (`overload` mode, `max_in_flight=2, workers=1`), excess requests shed immediately with `503 Service Unavailable`, client mid-request disconnect was handled cleanly (worker finished and reactor dropped the stale `ConnId` outcome), and shutdown exited cleanly. **Trap caveat:** any trap (e.g., 10a) kills the entire process (exit 101), skipping `defer`. A hung view pins one worker slot (and the SQLite writer if in a transaction) until it returns; there is no per-request cancellation wired from client disconnect.
- **Claim 5 (lexical binding & type/error gaps):** Providing `sql.InTx` inside an outer `hemorm.Db` layer fails because layers capture `needs` lexically. Running that exact setup printed:
  `direct sql.Db count=1 | outer OnSql read=Val.Int { 0: 0 } | outer OnSql write=ERR(OrmError.DatabaseError { message: Error.Busy })`.
  Wrapping `provide { WithTx(id) } { body()? }` inside `@inline fn atomic(body)` also fails because closures capture `needs` at the call site (on Postgres, `after inner sp rollback: visible_rows=2`). Moving `OnSql()` + user `hemorm.Db` layers *per worker* fixed everything (`SQLite(readers:4)+Buried` and `Postgres+Buried` both passed `60/60 ok, 0 err, sp_leaked=0`). Remaining gaps to handle in `hemorm`:
  - `sql.pg` decodes Postgres `NUMERIC` (OID 1700, returned by `AVG()`) as `Val.Text("10.0000000000000000")`; `hemorm`'s `Column for f64` in columns.blood rejects `.Text` (cast `AVG` to `double precision` or parse `.Text`).
  - `sql.sqlite` collapses `NotNull` and `Check` into `sql.Error.Constraint`, losing `"a value is missing"`.
  - In 0.0.19, calling `@inline fn atomic` directly inside a stateful `provide` block hits `linear_not_consumed`; call via a `needs { hemorm.Db }` helper.
- **Claim 6 (production SQLite & Litestream):** `sql.sqlite` defaults `cache_size=-16384` (16 MiB, capped at 32,768 pages = 128 MiB). Refusing `temp_store=MEMORY` just spills large sorts to an unlinked file beside the DB (acceptable). Refusing `journal_size_limit` means a paused reader/Litestream can grow `-wal` until a `TRUNCATE` checkpoint runs. Ignoring `mmap_size` means reads go through `bsqlite`'s buffer pool. Litestream is plausible on Linux/macOS (`bsqlite` speaks SQLite 3.55 WAL+SHM and supports `wal_autocheckpoint=0`), incompatible with Windows (`bsqlite` takes an exclusive main lock), and **untested** against `bsqlite`—needs a soak+restore test before relying on it in production.
- **Claim 8 (`last_server_error` race):** Under 2 concurrent tasks (`23505` vs `23503`), `Pg.last_server_error()` returned the wrong task's SQLSTATE `3/100` times. Classify errors strictly from `sql.Error`, not `last_server_error()`.
- **Claim 10 extras:** In 10c, `Query.changes` in db.blood is `priv`, so `OwnSightings` in hemorm.md cannot even inspect updated fields without a new `Query` API. In 10e, commands.blood and login.blood also call `set_password`+`save` without checking `u.password.is_empty()` (locks out the user; does not allow blank login). In 10f, csrf.blood also trusts `X-Forwarded-Proto` from any client.
- **Claim 11 & 12 (plan order):** Put **Blood 0.0.21 upgrade** first (`hemorm.Memory` wraps `std.sys.Clock.Fixed` internally since `sql.sqlite.Memory` now `needs { std.sys.Clock }`), fix Claim 10 bugs, then combine **single-place request handling** with the **DB/server move** so each worker provides `hemorm.OnSql()` + project `hemorm.Db` layers once per request.

---

### 4. Recommended Design for Claims 2 and 5 (Compiled Blood Code)

**Claim 2 — Direct `http.WorkerLane` (compiled in `c24_http_load/main.blood`, 22.8k read/s):** Skip `WorkerPool` and `WorkerHandler`. `DirectWorkerLane` owns one `OffloadQueue<Outcome>` + one `Channel<DirectWork>`, and workers forked inside `provide { sql.sqlite.Open(...) }` (or `sql.pg.Open(...)`) pull jobs and call `job.complete(outcome)` directly:

```blood
priv linear struct DirectWork {
    priv job: http.OffloadJob<http.Outcome>,
    priv meta: http.RequestMeta,
    priv req: http.Request,
    priv body: http.CompletedBody,
}
// DirectWorkerLane implements http.WorkerLane using OffloadQueue.with_wake + work_ch.try_send
// (returning Overloaded -> 503 immediately when full). Workers run inside Open:
provide { sql.sqlite.Open(path, readers: 4u64, busy_ms: 5_000u64) } {
    let lane = DirectLane.new(64u64)
    defer lane.release()
    let (srv, handle) = http.BoundServer.bind(http.ServerConfig { addr: http.LOOPBACK, port })?
    scope {
        let workers: Vec<std.tasks.Task<(), std.tasks.NoError>> = Vec.new_linear()
        for _ in 0u64..8u64 {
            workers.push_linear(fork {
                let wl = lane.share(); defer wl.release()
                loop {
                    let .Some(DirectWork { job, meta: _, req, body: _ }) = move lane_recv(wl) else { break }
                    let out = provide { OnSql(), Buried() } { handle_request(req) }
                    if job.complete(move out) is .Err(_) { lane_dec_active(wl) }
                }
            })
        }
        provide { DirectWorkerLane(lane), AppExchange, http.SseHub.None, http.Ticker.None, http.PipeLane.None } {
            let _: Option<()> = try srv.run()
        }
        lane.close()
        for t in move workers { std.tasks.Task.join_ok(move t) }
    }
    handle.release()
}
```

**Claim 5 — Per-worker `OnSql()` over shared `sql.Db` (compiled & run on SQLite + Postgres in `c589_hemorm_pg/main.blood`):** Each worker provides its own `OnSql()` (holding only `tx_id: Option<u64>` and `sp_stack: Vec<u64>`, zero DB connections), keeping zero-arg `hemorm.atomic(|| { ... })` and user `hemorm.Db` layers intact with `begin`/`commit`/`rollback` kept non-public:

```blood
pub service OrmDb {
    fn dialect() -> sql.Dialect
    fn run(query: OrmQuery) -> OrmAnswer fails { OrmError }
    fn tx_begin() fails { OrmError }      // internal to atomic; Auto -> Begin(.Immediate), In -> SAVEPOINT
    fn tx_commit() fails { OrmError }
    fn tx_rollback() fails { OrmError }
}

pub layer OnSql(): OrmDb needs { sql.Db } {
    let st: std.sync.Shared<std.sync.Mutex<WorkerTxState>> = new_tx_state()
    defer drop_tx_state(move st)
    fn dialect() -> sql.Dialect { sql.Db.dialect() }
    fn run(query: OrmQuery) -> OrmAnswer fails { OrmError } { on_sql_run(st, query)? }
    fn tx_begin() fails { OrmError } { on_sql_begin(st)? }
    fn tx_commit() fails { OrmError } { on_sql_commit(st)? }
    fn tx_rollback() fails { OrmError } { on_sql_rollback(st)? }
}

@inline
pub fn atomic<T>(body: || -> T fails E) -> T needs { OrmDb } fails { OrmError, E } {
    OrmDb.tx_begin()?
    let done = false
    defer { if !done { let _: Option<()> = try OrmDb.tx_rollback() } }
    let out = body()?
    OrmDb.tx_commit()?
    done = true
    out
}
```

---

### 5. What I Didn't Get To

- Did not run a live **Litestream** process against `bsqlite` (replication + restore soak test).
- Did not run `blood test` on the full djugular test suite under Blood 0.0.21 (ran `blood check` only on a copy, which passed cleanly).
- Did not execute live end-to-end tests for Claim 10(b)–(f) (verified via source inspection; ran Claim 10(a) live) or test `Outcome.Pull`/`Outcome.Sse` streaming through `DirectWorkerLane`.
- Did not benchmark `DirectWorkerLane` on PostgreSQL under sustained HTTP load (only direct multi-task Postgres concurrency).
