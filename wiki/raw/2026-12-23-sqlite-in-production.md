# SQLite in production: Adam Hill's advice, tried on Blood

An agent's notes from 2026-12-23, after [Josh pointed to](2026-12-23-josh-review-and-plan.md#sqlite-too) two things by Adam Hill: [The definitive guide to using Django with SQLite in production](https://dev.to/adamghill/the-definitive-guide-to-using-django-with-sqlite-in-production-2e9b) (18 January 2025) and [dj-lite](https://github.com/adamghill/dj-lite), a package that applies the same settings (MIT).

## What the guide says

- **Why:** no separate database, cache or queue to run, and no network in between. "*Especially* for side projects with limited traffic requirements".
- **The catch:** the file lives with the program, so there's one server. More containers can't easily share it.
- **Settings:** `transaction_mode` `IMMEDIATE`, a 5-second timeout, and on each connection `journal_mode=WAL`, `synchronous=NORMAL`, `mmap_size=134217728`, `journal_size_limit=27103364` and `cache_size=2000`. dj-lite adds `temp_store=MEMORY`. Django always turns `foreign_keys` on by itself.
- **The cache** can go in a second SQLite file, so that it isn't backed up along with the data.
- **Tasks** can be queued in the database.
- **Backups and deployment:** [Litestream](https://litestream.io/) copies each change to S3 or something like it. A new container restores the newest copy before it starts, then runs the web server under `litestream replicate -exec`. There's a short gap while one container takes over from the other.

## The same settings on Blood

Blood's SQLite is written in Blood. It isn't SQLite's own C code, so not every setting exists. Tried on 0.0.19 by an agent and by [both checkers](2026-12-23-database-check-astra.md#sqlite-compatibility-and-backup):

| Setting | On `sql.sqlite` |
|---|---|
| WAL, `synchronous=NORMAL`, a 5-second timeout, foreign keys | On unless you say otherwise |
| `IMMEDIATE` transactions | `sql.tx_write`, or `begin(.Immediate)`. Plain `sql.tx` is `DEFERRED` |
| `cache_size` | Works. 16 MiB to start with, 128 MiB at most |
| `wal_autocheckpoint` | Works |
| `mmap_size` | Accepted, and ignored |
| `temp_store=MEMORY`, `journal_size_limit` | Refused |

`synchronous=NORMAL` can lose the last few writes if the power goes out. It doesn't damage the file.

## Opening it

Django opens the file for each request. On Blood 0.0.19:

- Opening took 2 to 5 ms on a small file and 49 to 62 ms at 105 MB. A query on an open one took a few microseconds.
- With 8 at once, most opens failed with `Busy`, 313 of 320 in Astra's run. Opening doesn't wait its turn, as a query does.

So it has to be opened once and kept open. `sql.sqlite.Open` does that, with one connection for writing and as many as you ask for to read.

## Files it won't open

- An index on an expression, such as `lower(name)`. Still refused in 0.0.21.
- A default that's worked out, such as `DEFAULT (lower('ABC'))`. Refused in 0.0.19, fine in 0.0.21.
- Neon adds R-Tree tables, UTF-16 files and `auto_vacuum`, all on 0.0.19.

## Litestream

Version 0.5.21, copying to a folder on the same computer, with 1,200 rows written by Blood 0.0.19 and 0.0.21. Restoring gave back every row, and SQLite's own integrity check passed. Astra ran it first, and an agent ran it again. Nobody has tried it for longer or with S3. Neon expects it not to work on Windows, where Blood locks the whole file.
