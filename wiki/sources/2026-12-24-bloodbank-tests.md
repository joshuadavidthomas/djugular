# Source: testing bloodbank against the real Litestream (2026-12-24)

Whether the backups that were built can be trusted. In 48 kills of a busy server, nothing older than two seconds was lost, and Litestream agreed every time.

- **Raw:** [raw/2026-12-24-bloodbank-tests.md](../raw/2026-12-24-bloodbank-tests.md)
- **Whose:** an agent's tests, on one Mac and in a Linux container.

## What came out of it

- **The bar was met:** Litestream restores our backups and we restore Litestream's, after the server has been killed mid-write many times. [bloodbank](../parts/bloodbank.md)
- **Visitors don't notice it,** even with a database of almost 1 GB. [bloodbank](../parts/bloodbank.md)
- **Blood's SQLite looks through the whole file** when another connection starts its log again. [Blood](../blood.md#before-relying-on-it)
- **On Linux, listen for signals before starting a thread.** [Blood](../blood.md#before-relying-on-it)
- **Not tested:** Amazon's own S3, R2, a power cut, a faraway store, and running for days.
