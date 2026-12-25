# Testing bloodbank against the real Litestream

Tests by an agent on 2026-12-24, with Blood 0.0.21 and Litestream 0.5.21, on one Mac and in a Linux container on it. The S3 store was SeaweedFS 4.58, in another container. The site was a copy of the example camp, with `djugular.bloodbank.Backups` in its `main`.

## Killing the server

Four visitors saved incidents through the site's own form, as fast as they could, while `sqlite3` added rows and ran checkpoints. After 1.5 to 4 seconds the server got `kill -9`. Then the real Litestream and `restore` each rebuilt the newest copy. Every other round, the database was moved away as well, so the next start had to fetch it.

A round is good if both rebuilt databases are the same, `integrity_check` says `ok`, and the rows are the live database's first rows with none missing in between.

| Where | Kept in | Rounds | Good | Longest before the kill that a lost row was saved |
|---|---|---|---|---|
| Mac | A folder | 16 | 16 | 1.85 s |
| Mac | S3 | 17 | 17 | 1.48 s |
| Linux | A folder | 7 | 7 | 0.94 s |
| Linux | S3 | 8 | 8 | 1.61 s |

Five more rounds on S3, on the Mac, with lists of two files at a time, were good as well.

Two other S3 runs don't count. In one the test store was full. In the other, the Mac and Linux had picked the same bucket name, so two sites wrote to one place. Eight of their rounds were bad, which is what the docs warn about.

## Other checks

- **Litestream restored our copies, and `restore` rebuilt Litestream's,** from a folder and from S3. Taking turns at one folder, twice each, lost nothing.
- **The folder went away for six seconds** while 36 MB of rows were saved. Copying went on by itself when it came back.
- **Two sites at one place:** the first stopped within 64 seconds and said so.
- **Two programs with one database:** the second waited, and took over when the first stopped.
- **An empty database, one that's missing with its log still there, a wrong key, a bucket that doesn't exist, and nobody answering** each stopped the program with a message that says what to do.
- **100 random histories** of a few days each came back at every point that was tried, and 45 more after the last change to how the log is read.

## A big database

945 MB, with four visitors saving all the time:

| | Without backups | With backups |
|---|---|---|
| The slowest 1% of saves, on the Mac | over 20 ms | over 13 ms |
| The slowest 1% of saves, on Linux | over 16 ms | over 6 ms |
| Memory, on Linux | 57 MB | 87 MB |

- The full copy took about a second, to a folder on the same disk. Rebuilding it took about 1.4 seconds.
- On the Mac the program seems to use 200 to 700 MB. That's freed memory macOS holds on to: with `MallocLargeCache=0` it was 50 MB.

## What went wrong on the way

| Found | Fixed by |
|---|---|
| Litestream names files `camp.db/ltx/0/` in a folder, and `camp.db/0000/` on S3 | Doing the same |
| Every save waited about 100 ms, once a second, with the big database. When another connection starts the log again, Blood's SQLite looks through the whole file before the next write | Starting it again on the site's own connection |
| On Linux, `SIGTERM` ended the program at once, so the last changes weren't copied. A thread that starts before anybody listens for signals doesn't leave them alone | Listening before the copying starts |
| A full copy said it was from when it was made, and not from the last change in it | Using the time of the change |
| Changes from before and after a pause were merged into one file, so there was no going back to between them | Merging by the clock |

## Not tested

Amazon's own S3, Cloudflare R2, a power cut, a slow or faraway store with a big database, and running for days.
