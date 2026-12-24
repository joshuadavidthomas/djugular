# Source: SQLite in production (2026-12-23)

What Adam Hill advises for Django on SQLite, and which parts of it work on Blood.

- **Raw:** [raw/2026-12-23-sqlite-in-production.md](../raw/2026-12-23-sqlite-in-production.md)
- **Whose:** Adam Hill's guide and dj-lite, and an agent's tests of the same things on Blood 0.0.19 and 0.0.21.

## What came out of it

- **Blood's `sql.sqlite` already has the settings that matter:** WAL, `synchronous=NORMAL`, a 5-second timeout and foreign keys. A transaction has to ask to be `IMMEDIATE`. [hemorm](../parts/hemorm.md#moving-to-bloods-sql)
- **The file has to be opened once and kept open.** Django opens it for each request. Here that's slow on a big file, and fails when several happen at once. [hemorm](../parts/hemorm.md#moving-to-bloods-sql)
- **Blood can't open every SQLite file.** [Blood](../blood.md#before-relying-on-it)
- **Litestream copied and restored a database Blood wrote,** in a short test on one computer.
- **For later:** a cache and background tasks can both live in SQLite, with the cache in a file of its own so that it isn't backed up.
