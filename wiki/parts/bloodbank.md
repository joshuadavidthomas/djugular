# bloodbank

The name for backups. An agent proposed it, and [Josh picked it](../sources/2026-12-24-josh-bloodbank.md): you make deposits, and a restore is a transfusion. As with [morgue](morgue.md), only the package has the name. Its commands are `backups` and `restore`. [The docs](../../docs/bloodbank.md) are an agent's proposal, and nothing is built.

Josh [agreed](../sources/2026-12-23-josh-backups.md) to build in what [Litestream](https://litestream.io) does, in Blood, once the server can do more than one thing at a time.

- **Litestream's own format,** [LTX](https://github.com/superfly/ltx), so that the real one can restore our backups. It's Apache-2.0, so what's ported keeps its license.
- **The first version** copies changes as they happen, takes full copies, cleans up old ones, and restores the latest or an earlier moment. It writes to a folder, or to storage that speaks S3.
- **`djugular.bloodbank.Backups` goes above `sql.sqlite.Open`** in `main`. It restores a missing file as it's provided, and after that it's too late, because opening the database creates an empty one.
- **It's safe beside Blood's SQLite,** in [a test](../sources/2026-12-24-backup-copying-test.md) where the real Litestream restored every copy.
- **hemorm holds writes** for a moment while the write-ahead log starts again, up to 36 ms in the test. Copying needs that, or it misses changes and has to start over with a full copy.
- **It's done when** Litestream restores our backups and we restore Litestream's, after the server has been killed mid-write many times.

## Open

- **The docs:** Josh picked the name, and hasn't said whether to build from [the page](../../docs/bloodbank.md) as it is.
- **A full copy at every start.** Blood empties the log when it starts again, so nothing says whether the file changed since the last copy. Comparing the checksum of every page could, by reading the whole file once.
- **When the backup's storage is gone for long,** the log grows until it's back. At some size it would be better to let it go, and make a full copy later.
- **Two computers copying to one place.** S3 can refuse to write over a file that's there, which would show it. Nobody has tried it in Blood.
