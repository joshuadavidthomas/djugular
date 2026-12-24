# Copying a SQLite database while the site writes to it

Tests by an agent on 2026-12-24, with Blood 0.0.21, Litestream 0.5.21, its LTX library 0.5.3 and SQLite 3.54.0, on one Mac. They were to find out whether [backups](2026-12-23-josh-backups.md) can be built at all, before writing their docs.

## What was tested

A Blood program with six tasks that write and two that read, all through `sql.sqlite.Open`, and one that copies. Each write moves money between two accounts, counts itself, adds a line of up to 120 KB and sometimes deletes old ones. One in 15 is rolled back. The copier looks every 100 ms, writes LTX files to a folder, and starts SQLite's write-ahead log (WAL) again once it has 150 frames.

Then the real `litestream restore -txid` restored the copy at 10 to 15 points, and the real `sqlite3` checked each one: `integrity_check`, the same total of money, and twice as many moves as transfers. The newest was compared with the live database, row by row.

## Results

The last version:

| Run | Saved | Restore points | Checked, all sound | Log restarts | Full copies | Newest is the same as live |
|---|---|---|---|---|---|---|
| 12 seconds, tasks resting about 3 ms | 12,192 | 177 | 11 | 88 | 1 | Yes |
| The same, while `sqlite3` adds rows and runs `PASSIVE`, `RESTART` and `TRUNCATE` checkpoints | 931 | 24 | 12 | 8 | 2 | Yes |
| `kill -9` after 0.35 to 0.94 seconds, 14 times, then a clean second | 2,250 in the last run | 147 | 15 | 7 in the last run | 15, one for each start | Yes |

- Writers waited at most 36 ms for the log to start again.
- With `sqlite3` there too, one change that slipped in was found and copied, and once the copier noticed a gap and made a full copy.
- An earlier version, with nobody resting, saved about 4,500 a second for 6 seconds. All 13 restore points were sound.

## What didn't work

| Tried | Result |
|---|---|
| Starting the log again from the copier's own connection, while others write | Nearly always refused as busy. A Blood connection that waits its turn to write also keeps its place in the log |
| Holding the pool's writer still with `begin(.Deferred)` meanwhile | Refused as busy. Blood's `BEGIN` takes a place in the log at once, and SQLite's doesn't |
| Restarting on the pool's own writer, with `exec_script`, and reading the end of the old log afterwards | The next writer had often emptied the file already. SQLite writes over it instead |
| One token that every write takes, and the copier too while it restarts the log | Works. SQLite lets only one connection write at a time anyway |
| A bundle with arguments, `bundle BackedUp(path: str) = { .. }` | Refused: a syntax error |

## Not tested

- Cutting the power, which can lose the last commits from the log.
- S3.
- Restoring in Blood, and restoring what Litestream made.
- A database over a few megabytes, or longer than 12 seconds.

## How it copies

1. A reader stays open, so nobody can start the log again.
2. Each look reads the frames after the last one copied, checks their running checksum, and stops at the last commit. The newest version of each page goes into one LTX file.
3. Once the log is long, the copier takes the token, copies the rest, lets go of the reader, and runs a `PASSIVE` and a `RESTART` checkpoint. Then it reads any frames another program added, and opens the reader again.
4. A new log follows the old one if its sequence number and first salt are each one higher and everything in the old one was copied. Otherwise, the next copy is a full one.

### `ltx.blood`

```blood
namespace spike

// The parts of LTX, Litestream's format, that a backup writes.

fn crc_table() -> Vec<u64> {
    let t: Vec<u64> = []
    for i in 0..256 {
        let c: u64 = i
        for _ in 0..8 { c = if c & 1 == 1 { (c >> 1) ^ 0xD800000000000000 } else { c >> 1 } }
        t.push(c)
    }
    t
}
fn crc(t: Vec<u64>, start: u64, b: [u8]) -> u64 {
    let c = start
    for x in b { c = t[(c ^ x.to_u64()) & 0xff] ^ (c >> 8) }
    c
}

struct Page { number: u32, at: u64 }

/// `pages` are in order, and `at` is where each one's bytes start in `from`.
fn ltx_file(t: Vec<u64>, page: u64, commit: u32, min: u64, max: u64, ms: i64, wal: (u64, u64, u32, u32), pages: Vec<Page>, from: [u8], mut scratch: lz4.CompressScratch) -> std.bytes.Bytes fails { lz4.Error } {
    let out = std.bytes.Bytes.new()
    out.push_str("LTX1")
    out.push_u32_be(2)
    out.push_u32_be(page.to_u32())
    out.push_u32_be(commit)
    out.push_u64_be(min)
    out.push_u64_be(max)
    out.push_u64_be(ms.to_u64())
    out.push_u64_be(0)
    out.push_u64_be(wal.0)
    out.push_u64_be(wal.1)
    out.push_u32_be(wal.2)
    out.push_u32_be(wal.3)
    out.push_u64_be(0)
    while out.len() < 100 { out.push_byte(0) }
    let sum = crc(t, std.u64.MAX, out.view_of())
    let index = std.bytes.Bytes.new()
    for p in pages {
        let start = out.len()
        let packed: Vec<u8> = []
        let raw = from[p.at..p.at + page]
        let _ = lz4.compress_block_into(raw, mut scratch, mut packed)?
        out.push_u32_be(p.number)
        out.push_u16_be(1)
        out.push_u32_be(packed.len().to_u32())
        sum = crc(t, sum, out.view_range(start, out.len()))
        sum = crc(t, sum, raw)
        out.push_bytes(packed.view_of())
        varint(mut index, p.number.to_u64())
        varint(mut index, start)
        varint(mut index, out.len() - start)
    }
    varint(mut index, 0)
    let tail = out.len()
    for _ in 0..6 { out.push_byte(0) }
    out.push_bytes(index.view_of())
    out.push_u64_be(index.len())
    out.push_u64_be(0)
    sum = crc(t, sum, out.view_range(tail, out.len()))
    out.push_u64_be((sum ^ std.u64.MAX) | 0x8000000000000000)
    out
}
fn varint(mut b: std.bytes.Bytes, n: u64) {
    let v = n
    while v >= 128 { b.push_byte(((v & 127) | 128).to_u8()); v >>= 7 }
    b.push_byte(v.to_u8())
}
fn hex16(n: u64) -> str { let b = std.bytes.Bytes.new(); b.push_hex(n, 16, .Lower); b.to_str() catch { std.Malformed { .. } => "" } }
```

### `copy.blood`

```blood
namespace spike

fn be32(b: [u8], i: u64) -> u32 { (b[i].to_u32() << 24) | (b[i + 1].to_u32() << 16) | (b[i + 2].to_u32() << 8) | b[i + 3].to_u32() }
fn le32(b: [u8], i: u64) -> u32 { (b[i + 3].to_u32() << 24) | (b[i + 2].to_u32() << 16) | (b[i + 1].to_u32() << 8) | b[i].to_u32() }

@derive(Copy)
struct Sum { a: u32, b: u32 }
fn wal_sum(start: Sum, x: [u8], big: bool) -> Sum {
    let a = start.a
    let b = start.b
    let i: u64 = 0
    while i < x.len {
        let (p, q) = if big { (be32(x, i), be32(x, i + 4)) } else { (le32(x, i), le32(x, i + 4)) }
        a = a.wrapping_add(p).wrapping_add(b)
        b = b.wrapping_add(q).wrapping_add(a)
        i += 8
    }
    Sum { a, b }
}

@derive(Copy)
struct WalHead { page: u64, seq: u32, salt1: u32, salt2: u32, big: bool, sum: Sum }

fn read_head(fd: std.os.Fd) -> Option<WalHead> needs { std.sys.Fs } fails { std.sys.IoError } {
    let b = std.bytes.Bytes.new()
    if std.sys.Fs.read_at(fd, 0, 32, mut b)? < 32 { return .None }
    let v = b.view_of()
    let magic = be32(v, 0)
    if magic != 0x377f0682 && magic != 0x377f0683 { return .None }
    let big = magic == 0x377f0683
    let sum = wal_sum(Sum { a: 0, b: 0 }, v[0..24], big)
    if sum.a != be32(v, 24) || sum.b != be32(v, 28) { return .None }
    .Some(WalHead { page: be32(v, 8).to_u64(), seq: be32(v, 12), salt1: be32(v, 16), salt2: be32(v, 20), big, sum })
}

/// Whole transactions found after a position.
struct Found { bytes: std.bytes.Bytes, pages: Map<u32, u64>, commit: u32, end: u64, sum: Sum }

/// Reads the log from `at`, up to the last commit there. `at` is where a frame starts.
fn read_frames(fd: std.os.Fd, h: WalHead, at: u64, sum: Sum) -> Found needs { std.sys.Fs } fails { std.sys.IoError } {
    let size = std.sys.Fs.size(fd)?
    let out = Found { bytes: std.bytes.Bytes.new(), pages: Map.new(), commit: 0, end: at, sum }
    if size <= at { return out }
    let _ = std.sys.Fs.read_at(fd, at, size - at, mut out.bytes)?
    let step = h.page + 24
    let v = out.bytes.view_of()
    let i: u64 = 0
    let running = sum
    let waiting: Vec<(u32, u64)> = []
    while i + step <= v.len {
        if be32(v, i + 8) != h.salt1 || be32(v, i + 12) != h.salt2 { break }
        running = wal_sum(running, v[i..i + 8], h.big)
        running = wal_sum(running, v[i + 24..i + step], h.big)
        if running.a != be32(v, i + 16) || running.b != be32(v, i + 20) { break }
        let number = be32(v, i)
        let commit = be32(v, i + 4)
        waiting.push((number, i + 24))
        i += step
        if commit != 0 {
            for w in waiting { out.pages.insert(w.0, w.1) }
            waiting.clear()
            out.commit = commit
            out.end = at + i
            out.sum = running
        }
    }
    out
}

struct Copier {
    path: str
    to: str
    table: Vec<u64>
    txid: u64
    page: u64
    commit: u32
    /// The log we're in, and how far. `None` means the next copy has to be a full one.
    head: Option<WalHead>
    at: u64
    sum: Sum
    fulls: u64
    parts: u64
    recycled: u64
    missed: u64
    busy: u64
    late: u64
    held: u64
    /// The log has been started again, and we have all of it.
    sealed: bool
    behind: u64
}

fn now_ms() -> i64 needs { std.sys.Clock } { std.sys.Clock.wall().ns / 1_000_000 }

fn put(c: Copier, level: u64, min: u64, max: u64, b: std.bytes.Bytes) needs { std.sys.Fs } fails { std.sys.IoError } {
    let dir = "${c.to}/ltx/$level"
    std.sys.Fs.make_dir_all(dir)?
    std.sys.Fs.write_atomic("$dir/${hex16(min)}-${hex16(max)}.ltx", b.view_of())?
}

fn in_order(m: Map<u32, u64>, commit: u32) -> Vec<Page> {
    let out: Vec<Page> = []
    m.for_each() { k, v => if k <= commit { out.push(Page { number: k, at: v }) } }
    out.sort_by_key() { p => p.number }
    out
}

/// How far the log goes that starts at the top of the file, finished or not.
fn extent(fd: std.os.Fd, h: WalHead, upto: u64) -> u64 needs { std.sys.Fs } fails { std.sys.IoError } {
    let at: u64 = 32
    let b = std.bytes.Bytes.new()
    loop {
        if at > upto { return at }
        b.clear()
        if std.sys.Fs.read_at(fd, at, 24, mut b)? < 24 { return at }
        if be32(b.view_of(), 8) != h.salt1 || be32(b.view_of(), 12) != h.salt2 { return at }
        at += h.page + 24
    }
}

/// Copies the end of a log that nobody will add to again. False if the next one may have covered some of it.
fn seal(mut c: Copier, fd: std.os.Fd, old: WalHead, mut scratch: lz4.CompressScratch) -> bool needs { std.sys.Fs, std.sys.Clock } fails { std.sys.IoError, lz4.Error } {
    if std.sys.Fs.size(fd)? < c.at { return false }
    let rest = read_frames(fd, old, c.at, c.sum)?
    if read_head(fd)? is .Some(h) && h.salt1 != old.salt1 && extent(fd, h, c.at)? > c.at { return false }
    if rest.end > c.at { c.late += (rest.end - c.at) / (c.page + 24); part(mut c, old, rest, mut scratch)? }
    true
}

/// Copies whatever has been saved since last time.
fn sync(mut c: Copier, guard: Guard, mut scratch: lz4.CompressScratch) -> bool needs { std.sys.Fs, std.sys.Clock } fails { std.sys.IoError, lz4.Error, bsqlite.Error } {
    let fd = try { std.sys.Fs.open("${c.path}-wal", .Read)? } catch { std.sys.IoError { .. } => return false }
    defer std.sys.Fs.close_quiet(move fd)
    let head = read_head(fd)?
    // The next writer empties the file before it starts again.
    if head is .None && c.head is .Some(_) { return false }
    if c.head is .Some(old) && (head is .None || head is .Some(h) && (h.salt1 != old.salt1 || h.salt2 != old.salt2)) {
        // The log started again, from the top of the same file. What we hadn't copied is still further down, unless the
        // new one has got that far.
        guard.renew()?
        let ok = false
        if head is .Some(h) && h.seq == old.seq.wrapping_add(1) && h.salt1 == old.salt1.wrapping_add(1) && (c.sealed || seal(mut c, fd, old, mut scratch)?) {
            // Only one log has started since.
            if read_head(fd)? is .Some(now) && now.salt1 == h.salt1 && now.salt2 == h.salt2 {
                ok = true
                c.recycled += 1
                c.head = .Some(h)
                c.at = 32
                c.sum = h.sum
            }
        }
        c.sealed = false
        if !ok { c.missed += 1; c.head = .None }
    }
    if c.head is .None { return full(mut c, guard, fd, mut scratch)? }
    let .Some(h) = c.head else { return false }
    let found = read_frames(fd, h, c.at, c.sum)?
    if found.end == c.at { return false }
    part(mut c, h, found, mut scratch)?
    true
}

fn part(mut c: Copier, h: WalHead, found: Found, mut scratch: lz4.CompressScratch) needs { std.sys.Fs, std.sys.Clock } fails { std.sys.IoError, lz4.Error } {
    let pages = in_order(found.pages, found.commit)
    let n = c.txid + 1
    let b = ltx_file(c.table, c.page, found.commit, n, n, now_ms(), (c.at, found.end - c.at, h.salt1, h.salt2), pages, found.bytes.view_of(), mut scratch)?
    put(c, 0, n, n, b)?
    c.txid = n
    c.commit = found.commit
    c.at = found.end
    c.sum = found.sum
    c.parts += 1
}

/// Copies the whole database.
fn full(mut c: Copier, guard: Guard, fd: std.os.Fd, mut scratch: lz4.CompressScratch) -> bool needs { std.sys.Fs, std.sys.Clock } fails { std.sys.IoError, lz4.Error, bsqlite.Error } {
    guard.renew()?
    let main = std.sys.Fs.open(c.path, .Read)?
    defer std.sys.Fs.close_quiet(move main)
    let head = read_head(fd)?
    let all = std.bytes.Bytes.new()
    let size = std.sys.Fs.size(main)?
    let start = std.bytes.Bytes.new()
    let _ = std.sys.Fs.read_at(main, 0, 100, mut start)?
    let raw = be32(start.view_of(), 16) >> 16
    let page: u64 = if raw == 1 { 65536 } else { raw.to_u64() }
    c.page = page
    let commit = (size / page).to_u32()
    let spot: Map<u32, u64> = Map.new()
    let end: u64 = 32
    let sum = Sum { a: 0, b: 0 }
    let wal: (u64, u64, u32, u32) = (0, 0, 0, 0)
    // The log first: what's in it wins, and the guard stops anything newer reaching the main file.
    if head is .Some(h) {
        let found = read_frames(fd, h, 32, h.sum)?
        end = found.end
        sum = found.sum
        if found.commit > 0 { commit = found.commit }
        all.push_bytes(found.bytes.view_of())
        found.pages.for_each() { k, v => spot.insert(k, v) }
        wal = (32, end - 32, h.salt1, h.salt2)
    }
    let base = all.len()
    let rest = std.bytes.Bytes.new()
    let _ = std.sys.Fs.read_at(main, 0, size, mut rest)?
    all.push_bytes(rest.view_of())
    let pages: Vec<Page> = []
    let lock = (0x40000000 / page + 1).to_u32()
    for i in 1..commit + 1 {
        if i == lock { continue }
        let at = spot.lookup(i) ?? base + (i.to_u64() - 1) * page
        pages.push(Page { number: i, at })
    }
    let n = c.txid + 1
    let b = ltx_file(c.table, page, commit, 1, n, now_ms(), wal, pages, all.view_of(), mut scratch)?
    put(c, 9, 1, n, b)?
    c.txid = n
    c.commit = commit
    c.head = head
    c.at = end
    c.sum = sum
    c.sealed = false
    c.fulls += 1
    true
}

/// A reader that stays open, so that nobody can reset the log before we've copied it.
linear struct Guard { db: std.sync.Mutex<bsqlite.Database> }
fn Guard.open(path: str) -> Guard needs { std.sys.Fs } fails { bsqlite.Error } {
    let db = bsqlite.Database.open(path)?
    db.set_busy_timeout(std.time.millis(1000))
    Guard { db: std.sync.Mutex.new(move db) }
}
fn Guard.let_go(g: Guard) needs { std.sys.Fs } fails { bsqlite.Error } {
    std.sync.Mutex.with(g.db) { mut db => if db.is_in_transaction() { let _ = db.exec("ROLLBACK")? } }
}
fn Guard.renew(g: Guard) needs { std.sys.Fs } fails { bsqlite.Error } {
    g.let_go()?
    std.sync.Mutex.with(g.db) { mut db =>
        let _ = db.exec("BEGIN")?
        let _ = db.query("SELECT count(*) FROM sqlite_schema")?
    }
}
fn Guard.close(move g: Guard) needs { std.sys.Fs } { let Guard { db } = move g; bsqlite.Database.close(std.sync.Mutex.into_inner(move db)) }

/// Starts the log again, while nobody on this site can write.
fn recycle(mut c: Copier, guard: Guard, mut other: bsqlite.Database, token: std.sync.Shared<Token>, mut scratch: lz4.CompressScratch) needs { std.sys.Fs, std.sys.Clock } fails { sql.Error, bsqlite.Error, std.sys.IoError, lz4.Error } {
    // As much as possible before anybody has to wait.
    let _ = other.query("PRAGMA wal_checkpoint(PASSIVE)")?
    take(token, 0)?
    let before = std.sys.Clock.now()
    defer { give(token, 0) }
    let _ = sync(mut c, guard, mut scratch)?
    let .Some(old) = c.head else { return }
    if c.sealed { return }
    guard.let_go()?
    let _ = other.query("PRAGMA wal_checkpoint(PASSIVE)")?
    let answer = try { other.query("PRAGMA wal_checkpoint(RESTART)")? }
    let done = answer is .Ok(rows) && rows.cell(0, 0) is .Some(b) && b is .Int(0)
    if !done { c.busy += 1; guard.renew()?; return }
    // Another program may have written something since.
    let fd = std.sys.Fs.open("${c.path}-wal", .Read)?
    defer std.sys.Fs.close_quiet(move fd)
    c.sealed = seal(mut c, fd, old, mut scratch)?
    guard.renew()?
    let took = std.sys.Clock.now() - before
    if took > c.held { c.held = took }
}

/// Whoever has this can write. SQLite only lets one connection write at a time anyway.
struct Token { free: std.sync.Channel<u64>, holder: std.sync.Atomic<u64> }
fn new_token() -> std.sync.Shared<Token> {
    let free = std.sync.Channel.new<u64>(1)
    let _ = free.try_send(1)
    std.sync.Shared.new(Token { free: move free, holder: std.sync.Atomic.new<u64>(0) })
}
fn take(t: std.sync.Shared<Token>, _who: u64) fails { sql.Error } {
    let ok = std.sync.Shared.with(t) { x => x.free.recv_timeout(5_000_000_000) is .Ok(_) }
    if !ok { fail sql.Error.Busy }
}
fn give(t: std.sync.Shared<Token>, _who: u64) { std.sync.Shared.with(t) { x => let _ = x.free.try_send(1) } }
fn hold(t: std.sync.Shared<Token>, tx: u64) { std.sync.Shared.with(t) { x => std.sync.Atomic.store(x.holder, tx, .Release) } }
fn finish(t: std.sync.Shared<Token>, tx: u64) {
    let mine = std.sync.Shared.with(t) { x => { let (_, ok) = std.sync.Atomic.compare_exchange(x.holder, tx, 0, .AcqRel, .Acquire); ok } }
    if mine { give(t, 0) }
}

layer Gated(token: std.sync.Shared<Token>): sql.Db needs { sql.Db } {
    fn dialect() -> sql.Dialect { .Sqlite }
    fn run(tx: sql.TxScope, kind: sql.BatchKind, s: str, params: [sql.Val], stmt_id: u64) -> sql.BatchOut fails { sql.Error } {
        if tx is .In(_) || kind is .Query { return sql.Db.run(tx, kind, s, params, stmt_id)? }
        take(token, 0)?
        defer give(token, 0)
        sql.Db.run(tx, kind, s, params, stmt_id)?
    }
    fn run_batch(tx: sql.TxScope, ops: [sql.BatchOp]) -> Vec<sql.BatchOut> fails { sql.Error } {
        if tx is .In(_) { return sql.Db.run_batch(tx, ops)? }
        take(token, 0)?
        defer give(token, 0)
        sql.Db.run_batch(tx, ops)?
    }
    fn exec_script(s: str) fails { sql.Error } {
        take(token, 0)?
        defer give(token, 0)
        sql.Db.exec_script(s)?
    }
    fn begin(mode: sql.TxMode) -> u64 fails { sql.Error } {
        take(token, 0)?
        errdefer give(token, 0)
        let id = sql.Db.begin(mode)?
        hold(token, id)
        id
    }
    fn commit(tx_id: u64) fails { sql.Error } { sql.Db.commit(tx_id)?; finish(token, tx_id) }
    fn rollback(tx_id: u64) fails { sql.Error } { defer finish(token, tx_id); sql.Db.rollback(tx_id)? }
}

fn drop_token(move t: std.sync.Shared<Token>) {
    std.sync.Shared.release_with(move t, |move last: Token| { let Token { free, .. } = move last; free.close_drain(|move _n: u64| { () }) })
}
```

### `main.blood`

```blood
namespace spike

@derive(Copy)
struct Rng { s: u64 }
fn Rng.next(mut r: Rng, n: u64) -> u64 { r.s = r.s.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407); (r.s >> 33) % n }

fn one(q: str) needs { sql.Db } fails { sql.Error } { let _ = sql.Db.run(.Auto, .Exec, q, [], 0)? }

/// Moves money between two accounts, and writes a line about it.
fn transfer(mut r: Rng) needs { sql.Db } fails { sql.Error } {
    let tx = sql.Db.begin(.Immediate)?
    errdefer { let _ = try sql.Db.rollback(tx) }
    let a = r.next(200) + 1
    let b = r.next(200) + 1
    let n = r.next(50)
    let size = if r.next(20) == 0 { r.next(60000) } else { r.next(400) }
    let _ = sql.Db.run(.In(tx), .Exec, "UPDATE account SET money = money - $n, moves = moves + 1 WHERE id = $a", [], 0)?
    let _ = sql.Db.run(.In(tx), .Exec, "UPDATE account SET money = money + $n, moves = moves + 1 WHERE id = $b", [], 0)?
    let _ = sql.Db.run(.In(tx), .Exec, "UPDATE total SET n = n + 1", [], 0)?
    let _ = sql.Db.run(.In(tx), .Exec, "INSERT INTO line (note) VALUES (hex(zeroblob($size)))", [], 0)?
    if r.next(10) == 0 { let _ = sql.Db.run(.In(tx), .Exec, "DELETE FROM line WHERE id % 7 = ${r.next(7)} AND id < (SELECT max(id) FROM line) - 300", [], 0)? }
    if r.next(15) == 0 { sql.Db.rollback(tx)? } else { sql.Db.commit(tx)? }
}

struct Tally { wrote: std.sync.Atomic<u64>, failed: std.sync.Atomic<u64>, stop: std.sync.Atomic<u64>, done: std.sync.Atomic<u64> }

fn stopped(t: std.sync.Shared<Tally>) -> bool { std.sync.Shared.with(t) { x => std.sync.Atomic.load(x.stop, .Acquire) == 1 } }

fn writer(t: std.sync.Shared<Tally>, seed: u64, pause: u64) needs { sql.Db, std.sys.Clock } {
    let r = Rng { s: seed }
    loop {
        if pause > 0 { std.sys.Clock.sleep(std.time.Duration { ns: (r.next(pause * 2)).to_i64() * 1000 }) }
        let stop = stopped(t)
        let ok = (try transfer(mut r)) is .Ok(_)
        if stop { break }
        std.sync.Shared.with(t) { x => if ok { let _ = std.sync.Atomic.fetch_add(x.wrote, 1, .Relaxed) } else { let _ = std.sync.Atomic.fetch_add(x.failed, 1, .Relaxed) } }
    }
}
fn reader(t: std.sync.Shared<Tally>, pause: u64) needs { sql.Db, std.sys.Clock } {
    loop {
        if pause > 0 { std.sys.Clock.sleep(std.time.Duration { ns: (pause).to_i64() * 1000 }) }
        if stopped(t) { break }
        let got = try { sql.Db.run(.Auto, .Query, "SELECT sum(money), count(*) FROM account", [], 0)? }
        let good = match got { .Ok(.Rows { rows }) => rows.items[0].vals[0] is .Int(200000), _ => false }
        if !good { std.sync.Shared.with(t) { x => let _ = std.sync.Atomic.fetch_add(x.failed, 1, .Relaxed) } }
    }
}

/// Every 100 ms, copies. Every so many pages, starts the log again.
fn copying(t: std.sync.Shared<Tally>, path: str, to: str, first: u64, limit: u64, token: std.sync.Shared<Token>) needs { std.sys.Fs, std.sys.Clock, std.sys.Stdio } fails { std.sys.IoError, lz4.Error, bsqlite.Error, sql.Error } {
    let guard = Guard.open(path)?
    defer guard.close()
    let other = bsqlite.Database.open_rw_trusted(path)?
    defer bsqlite.Database.close(move other)
    other.set_busy_timeout(std.time.millis(100))
    let _ = other.exec("PRAGMA wal_autocheckpoint = 0")?
    let scratch = lz4.CompressScratch.new()
    let c = Copier { path: path.clone(), to: to.clone(), table: crc_table(), txid: first, page: 0, commit: 0, head: .None, at: 32, sum: Sum { a: 0, b: 0 }, fulls: 0, parts: 0, recycled: 0, missed: 0, busy: 0, late: 0, behind: 0, sealed: false, held: 0 }
    let biggest: u64 = 0
    let skipped: u64 = 0
    loop {
        let stop = std.sync.Shared.with(t) { x => std.sync.Atomic.load(x.done, .Acquire) == 1 }
        let before = std.sys.Clock.now()
        try {
            let _ = sync(mut c, guard, mut scratch)?
            if !c.sealed && c.page > 0 && (c.at - 32) / (c.page + 24) > limit { recycle(mut c, guard, mut other, token, mut scratch)?; let _ = sync(mut c, guard, mut scratch)? }
        } catch {
            bsqlite.Error.Busy => skipped += 1
            sql.Error.Busy => skipped += 1
            _ => ?
        }
        let took = std.sys.Clock.now() - before
        if took > biggest { biggest = took }
        if stop { break }
        std.sys.Clock.sleep(std.time.millis(100))
    }
    let _ = sync(mut c, guard, mut scratch)?
    std.sys.Stdio.write_out(std.bytes.of_str("copies ${c.parts} full ${c.fulls} recycled ${c.recycled} missed ${c.missed} busy ${c.busy} behind ${c.behind} late ${c.late} skipped $skipped held ${c.held / 1_000_000} last ${hex16(c.txid)} slowest ${biggest / 1_000_000} ms\n"))?
}

fn copy_or_say(t: std.sync.Shared<Tally>, path: str, to: str, first: u64, limit: u64, token: std.sync.Shared<Token>) needs { std.sys.Fs, std.sys.Clock, std.sys.Stdio } {
    let why = try { copying(t, path, to, first, limit, token)?; return } catch {
        std.sys.IoError { kind, path } => "disk $kind $path"
        bsqlite.Error.Busy => "sqlite busy"
        bsqlite.Error.Corrupt => "sqlite corrupt"
        bsqlite.Error.Io => "sqlite io"
        bsqlite.Error.Transaction => "sqlite transaction"
        sql.Error.Busy => "sql busy"
        sql.Error.Transaction => "sql transaction"
        _ => "something else"
    }
    std.sys.Stdio.eprintln("the copier failed: $why")
}

fn last_id(to: str) -> u64 needs { std.sys.Fs } {
    let best: u64 = 0
    for level in ["0", "9"] {
        let files = try { std.sys.Fs.list("$to/ltx/$level")? } catch { std.sys.IoError { .. } => [] }
        for f in files {
            if !f.name.ends_with(".ltx") { continue }
            let n: u64 = 0
            for ch in std.bytes.of_str(f.name[17..33]) { n = n * 16 + (if ch >= 97 { ch - 87 } else { ch - 48 }).to_u64() }
            if n > best { best = n }
        }
    }
    best
}

fn run(path: str, to: str, seconds: u64, limit: u64, seed: u64, pause: u64) needs { std.sys.Fs, std.sys.Clock, std.sys.Stdio, std.tasks.Tasks } fails { sql.Error, std.sys.IoError } {
    let t = std.sync.Shared.new(Tally { wrote: std.sync.Atomic.new<u64>(0), failed: std.sync.Atomic.new<u64>(0), stop: std.sync.Atomic.new<u64>(0), done: std.sync.Atomic.new<u64>(0) })
    defer std.sync.Shared.release(move t)
    let token = new_token()
    defer drop_token(move token)
    provide { sql.sqlite.Open(path, readers: 4) } {
        sql.sqlite.Sqlite.pragma_exec("wal_autocheckpoint = 0")?
        one("CREATE TABLE IF NOT EXISTS account (id INTEGER PRIMARY KEY, money INTEGER, moves INTEGER)")?
        one("CREATE TABLE IF NOT EXISTS line (id INTEGER PRIMARY KEY, note TEXT)")?
        one("CREATE TABLE IF NOT EXISTS total (n INTEGER)")?
        for i in 1..201 { one("INSERT OR IGNORE INTO account VALUES ($i, 1000, 0)")? }
        one("INSERT INTO total SELECT 0 WHERE NOT EXISTS (SELECT 1 FROM total)")?
        let first = last_id(to)
        scope {
            let all: Vec<std.tasks.Task<(), std.tasks.NoError>> = Vec.new_linear()
            for i in 0..6 { all.push_linear(fork { provide { Gated(token) } { writer(t, seed * 100 + i, pause) } }) }
            for _ in 0..2 { all.push_linear(fork { reader(t, pause) }) }
            let c = fork {
                copy_or_say(t, path, to, first, limit, token)
            }
            std.sys.Clock.sleep(std.time.seconds(seconds.to_i64()))
            std.sync.Shared.with(t) { x => std.sync.Atomic.store(x.stop, 1, .Release) }
            for one in move all { std.tasks.Task.join_ok(move one) }
            std.sync.Shared.with(t) { x => std.sync.Atomic.store(x.done, 1, .Release) }
            std.tasks.Task.join_ok(move c)
        }
    }
    let (w, f) = std.sync.Shared.with(t) { x => (std.sync.Atomic.load(x.wrote, .Acquire), std.sync.Atomic.load(x.failed, .Acquire)) }
    std.sys.Stdio.write_out(std.bytes.of_str("wrote $w failed $f\n"))?
}

fn number(s: str) -> u64 { std.num.parse_u64(s) catch { _ => 0 } }

pub fn main() needs { std.sys.Host } fails { sql.Error, std.sys.IoError } {
    let a = std.os.args()
    provide { std.tasks.PoolTasks } { run(a[0], a[1], number(a[2]), number(a[3]), number(a[4]), number(a[5]))? }
}
```

