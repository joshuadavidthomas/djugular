# Josh on building Litestream in

Said in a Claude Code session on 2026-12-23, after reading that a site on SQLite would be started with `litestream replicate -exec`.

## Josh

> Can we build litestream in?

## The agent's answer

Yes, written in Blood instead of bundling the Go program, and saving in Litestream's own file format, so the real `litestream` can restore the backups.

- **What's there:** the format, [LTX](https://github.com/superfly/ltx), is documented, and both it and [Litestream](https://github.com/benbjohnson/litestream) are Apache-2.0. Blood 0.0.21 has LZ4, HMAC-SHA256 and an HTTP client, and `sql.sqlite` can turn off automatic checkpoints and run one when asked. Nothing in it speaks S3.
- **The first version:** copies changes continuously, takes regular full copies, cleans up old ones, and restores the latest or an earlier moment, to S3-compatible storage or a folder. Not Litestream's other storage services, nor its live read-only copies.
- **Names, as placeholders:** a `djugular.Backup` that says where to, `restore_if_missing` before `main`'s `provide`, and a `djugular.Backups` layer. The restore has to come first, because opening the database creates an empty file.
- **The risk:** a backup that looks fine and isn't. Before it's done, Litestream has to restore ours, and ours Litestream's, with the server killed mid-write many times. Whether copying is safe alongside Blood's SQLite is the least certain part.
- **When:** right after step 5, before mail and the admin, because it has to run while the site serves pages.

It asked whether to put that on the roadmap, and for answers on building step 3 from the drafted docs and on pushing.

## Josh, answering

> Yes
