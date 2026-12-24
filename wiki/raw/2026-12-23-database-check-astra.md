# GPT 6.3 Astra's check of the database plan

Written on 2026-12-23 by GPT 6.3 Astra, one of two models that [Josh asked](2026-12-23-josh-review-and-plan.md#the-double-check) to check an agent's plan for moving the databases onto Blood's `sql` package. The claims it numbers are that agent's. Security was left out of its brief, because of the filter that stopped its review. The text is unchanged, except that links to files on the reviewer's computer are now plain text.

**Verdict — Yes, with changes.** Move both databases to Blood’s `sql` package, upgrade to 0.0.21 first, and separate the database migration from the concurrent server work. I built a working hemorm adapter for both databases. The proposed HTTP hand-off still needs design work.

## Claims

| # | Verdict | Independent evidence |
|---|---|---|
| 1 | OVERSTATED | Eight forked tasks shared one SQLite `Open`. Transactions worked with separate request state. Safety under arbitrary request failures remains unproven. |
| 2 | OVERSTATED | Both compilers rejected `WorkerHandler needs { sql.Db }`. The hand-off works, but disconnected and timed-out requests can still commit. |
| 3 | CONFIRMED | 313/320 concurrent opens failed in one run. A separate instrumented run found 318 failures during `open_rw` and zero during setup. |
| 4 | OVERSTATED | I reproduced successful concurrent reads and writes, including another SQLite process. The original benchmark doesn't exercise transactions or real application requests. |
| 5 | OVERSTATED | My adapter passed nested transactions, row rules and migrations on both databases. PostgreSQL aggregates and SQLite time required additional work. |
| 6 | OVERSTATED | PRAGMA results matched. Immediate transactions require explicitly choosing `.Immediate`. Litestream successfully restored both test databases. |
| 7 | CONFIRMED | Both existing hemorm and `sql.sqlite` refused the computed default on 0.0.19. On 0.0.21 it opened and evaluated correctly. |
| 8 | CONFIRMED | Named layer started with zero connections and reached three simultaneous PostgreSQL backend processes. Concurrent errors shared one diagnostic. |
| 9 | CONFIRMED | Existing `atomic` returned `Ok` with zero rows saved. `sql.pg` returned `Error.Transaction` with zero rows saved. |
| 10 | CONFIRMED | Reproduced the UTF-8 trap, both migration bugs, ownership transfer, incorrect pagination and missing optional foreign-key ID. |
| 11 | OVERSTATED | The sequence misses the compiler upgrade, compatibility tests and isolation of request state before enabling concurrency. |
| 12 | CONFIRMED | Ran SHA256-verified 0.0.21 against both databases. It fixes the clock and computed default. The worker restriction and PostgreSQL transaction behavior remain. |

## Findings that change the plan

### SQLite and workers

Opening, querying and closing took 5.3 ms on the small file and 62.4 ms on the large one in my first run. A persistent connection took 6.4 µs per lookup. These numbers vary with machine load and database state.

The lock explanation is substantially right. `open_rw` precedes `set_busy_timeout`. Holding an exclusive rollback-journal lock caused ten immediate failures in under 6 ms total. A WAL writer holding `BEGIN IMMEDIATE` allowed all ten opens. The contention depends on the lock and journal state.

My eight-client rerun of the supplied shared-Open server achieved approximately 24,600 reads/s, or 12,100 reads and 6,900 writes/s together, with zero errors. These are short local measurements. The supplied server has two application tasks and two HTTP workers, recompiles routes per request, ignores the completed body and returns only ordinary responses. Its read always returned `49`, including after inserts.

I separately ran 1,200 transactions with read-your-own-write assertions, concurrent readers, 100 external `sqlite3` inserts and a pinned external read snapshot. Final count was 1,300, checkpoint succeeded and `integrity_check` returned `ok`.

**The hand-off has a consequential failure mode.** With the supplied server, I disconnected one writer while holding SQLite’s write lock, then submitted ten more writes. All eleven committed. In my bounded variant with a 200 ms reply deadline, ten clients received 503, yet the database grew from 1,001 to 1,004 rows.

A reply timeout doesn't cancel database work. Retrying those writes can duplicate them.

The original `jobs.send` blocks, as does waiting for a reply. Shutdown joins HTTP workers before closing the application queue. A hung view can prevent completion indefinitely. A trap can terminate the process. Streaming needs the HTTP reactor’s lifecycle hooks and appropriate `Outcome` handling.

This machine reported 286 carrier threads and a maximum of 214 HTTP workers per pool. That limit doesn't account for the additional application tasks. The supplied server permits only two simultaneous application requests.

### ORM compatibility

I adapted the actual hemorm SQL generator and `Db` service in a scratch copy. Two concurrent request tasks each ran 50 outer transactions with deliberately failed inner savepoints. Both databases printed:

```text
Result.Ok ... Result.Ok ...
total 100
refused true updated 50 left 0
```

The final line also demonstrates the ownership bug. My equivalent of the documented rule refused another owner's insert, then allowed all 50 owned rows to be transferred.

The existing PostgreSQL integration test initially failed with:

```text
adding_up: Error.DatabaseError
expected a number in a column, and found Val.Text { value: 3.0000000000000000 }
```

`sql.pg` converts PostgreSQL `NUMERIC` and temporal text-format results into `Text`, losing their original type distinction. Casting `AVG` to `double precision` fixed the integration test. Raw results, timestamp handling, UTC session configuration, binary values and error messages still need explicit compatibility decisions.

A second regression is **frozen SQL time on 0.0.19**. `CURRENT_TIMESTAMP` repeatedly returned `2026-12-15 16:00:00` on December 24 UTC. Existing hemorm updates the connection clock. The 0.0.20 source adds clock stamping, and 0.0.21 returned live time.

Both seven-version bloodline migration tests passed through my adapter on PostgreSQL and SQLite, including file-backed SQLite on 0.0.21. Run migrations exclusively with zero readers. Foreign-key configuration belongs to the writer connection and must be restored and verified.

### Existing bugs

- Non-ASCII timestamp input in a fork produced `blood trap: utf8_boundary` and process exit 101.
- A cross-app migration left a boat referencing a deleted lake.
- A migration containing `COMMIT` preserved an inserted row despite reporting nothing was kept. Both SQL package versions also accepted a raw `COMMIT` inside a managed transaction, then rejected the outer commit and rollback. Hiding public transaction helpers alone won't fix this.
- Pagination returned `Heron Newt 1/1 2 1-2` instead of `Otter 1/1 1 1-1`.
- An optional witness with ID 2 rendered an empty `witness_id`.

### SQLite compatibility and backup

The 0.0.19 schema parser rejects unsupported default expressions. I reproduced failures with arithmetic, `lower`, `datetime` and `random` defaults and an expression index. Existing hemorm reported `Error.Unsupported`, which `sql.sqlite` maps to `Error.Usage`.

On 0.0.21, inserting into the supplied computed-default table produced a 100-character result. The expression index still failed.

Compared with [dj-lite](https://github.com/adamghill/dj-lite), I verified WAL, synchronous 1, timeout 5000, foreign keys 1, configurable cache, mmap remaining zero, and refusal of the two unsupported settings. NORMAL permits recent writes to be lost on power failure.

I ran [Litestream](https://litestream.io/how-it-works/) 0.5.21 against both versions using local file replicas. Both restores contained 1,200 rows, identical ID sums of 18,179,400 and successful integrity checks. This establishes basic interoperability.

## Design I'd use

Keep the server serial initially. This compiled and served a real request on 0.0.21 inside an `http.Exchange` implementation:

```blood
provide { hemorm.Bridge } { http.Outcome.Reply(view_rows()) }
```

For concurrency, PostgreSQL can use its public borrowed `Pooled` layer directly inside a worker. SQLite still lacks that public API. Prefer an upstream equivalent. Otherwise use bounded request tasks inside one `Open`, explicit admission and shutdown, and distinguish rejected work from writes with unknown outcomes.

My compiled adapter keeps the transaction ID and depth per request, beneath the existing query-rewriting layers:

```blood
let tx: sql.TxScope = if x.depth==0 { .Auto } else { .In(x.id) }
```

```blood
if x.depth==0 { x.id=sql.Db.begin(.Immediate)? }
else { sql.Db.run_savepoint(x.id,.Save,x.depth)? }
x.depth+=1
```

Rollback to a nested savepoint also releases it. Production code needs rollback-failure handling and protection against transaction-control SQL.

## Order and remaining work

Upgrade to [0.0.21](https://github.com/anomalyco/blood/releases/tag/v0.0.21), fix the reproduced bugs, establish backend compatibility tests, migrate the databases, centralize request setup, then enable concurrency. Typed fields can proceed independently. Mail and admin can follow.

I inspected [0.0.20](https://github.com/anomalyco/blood/releases/tag/v0.0.20) source without running that compiler. I didn't test prolonged saturation, graceful shutdown of a permanently hung view, streaming integration, crash recovery or remote replicas. My adapter is a prototype with simplified error mapping and a fixed ORM test clock.

The repository remains unchanged. I stopped my PostgreSQL container.
