# Source: copying SQLite while the site writes to it (2026-12-24)

Whether a Blood program can do Litestream's job beside Blood's SQLite. It can.

- **Raw:** [raw/2026-12-24-backup-copying-test.md](../raw/2026-12-24-backup-copying-test.md), with the program
- **Whose:** an agent's tests, with Blood 0.0.21 and Litestream 0.5.21 on one Mac.

## What came out of it

- **Copying is safe beside Blood's SQLite,** with eight tasks at work, `sqlite3` interfering, and the program killed 14 times. The real Litestream restored every point that was tried. [hemorm](../parts/hemorm.md#backups)
- **Writes have to stop while the log starts again,** for up to 36 ms in the test. hemorm can see to that. [hemorm](../parts/hemorm.md#backups)
- **Where Blood's log differs from SQLite's:** waiting to write and `BEGIN` both hold a place in it, and starting it again empties the file. [Blood](../blood.md#before-relying-on-it)
- **Not tested:** a power cut, S3, a big database, and restoring in Blood.
