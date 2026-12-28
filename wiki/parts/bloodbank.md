# bloodbank

The name for backups. An agent proposed it, and [Josh picked it](../sources/2026-12-24-josh-bloodbank.md): you make deposits, and a restore is a transfusion. Its commands are `backups` and `transfusion` (with `restore` kept as an alias; [source](../sources/2026-12-28-josh-naming.md)).

Josh [agreed](../sources/2026-12-23-josh-backups.md) to build in what [Litestream](https://litestream.io) does, in Blood, once the server can do more than one thing at a time.

- **Litestream's own format,** [LTX](https://github.com/superfly/ltx), so that the real one can restore our backups. It's Apache-2.0, so what's ported keeps its license.
- **The first version** copies changes as they happen, takes full copies, cleans up old ones, and restores the latest or an earlier moment. It writes to a folder, or to storage that speaks S3.
- **`djugular.bloodbank.Backups` goes above `sql.sqlite.Open`** in `main`. It restores a missing file as it's provided, and after that it's too late, because opening the database creates an empty one.
- **It's safe beside Blood's SQLite,** in [a test](../sources/2026-12-24-backup-copying-test.md) where the real Litestream restored every copy.
- **hemorm holds writes** for a moment while the write-ahead log starts again, up to 36 ms in the test. Copying needs that, or it misses changes and has to start over with a full copy.
- **It's done when** Litestream restores our backups and we restore Litestream's, after the server has been killed mid-write many times. [It passed](../sources/2026-12-24-bloodbank-tests.md).

## In djugular today

All of [the page](../../docs/bloodbank.md) works. The code is in `src/djugular/bloodbank/`, with Litestream's license next to it.

- **Every start of a site numbers its copies from the next multiple of 2³².** Copies from two sites at one place can't be taken for each other's, and the older site stops when it sees a newer full copy. It looks once a minute.
- **A save only waits while the log is read into memory.** Sending comes after, so slow storage doesn't slow the site.
- **If the storage is away and the log passes 256 MB,** bloodbank lets go of it, and makes a full copy once the storage is back.
- **Full copies go in pieces of 8 MB,** at the start and once a day. Changes are merged by the clock: every half minute, five minutes and hour.
- **`hemorm.hold_writes`** keeps every other write out while its block runs.
- **`transfusion --at` (alias `restore --at`) and `backups` use UTC,** because `time_zone` isn't built.

## Open

- **A full copy at every start.** Blood empties the log when it starts again, so nothing says whether the file changed since the last copy. Comparing the checksum of every page could, by reading the whole file once.
- **Amazon's own S3 and Cloudflare R2.** It has only been tried with SeaweedFS.
- **Which time zone `restore --at` should read,** once there's a `time_zone` setting.
