# SQLite in production

> [!WARNING]
> `runserver` answers one request at a time, so more `readers` don't help yet. The rest of this page works.

SQLite is a file. There's no database server to run, and a query doesn't cross a network. For one camp with one office, that's plenty.

If you've read Adam Hill's [guide to SQLite with Django](https://dev.to/adamghill/the-definitive-guide-to-using-django-with-sqlite-in-production-2e9b), most of its settings are [already on](#whats-already-set).

## When to choose PostgreSQL

- **Your site runs on more than one computer.** They can't share the file.
- **Many people save things at the same moment.** SQLite writes for one of them at a time. Reading doesn't wait.
- **You can't lose the last few writes if the power goes out.** The file will be fine, but they might not be in it.

## Set it up

```blood
fn serve() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        djugular.Config(settings())
        djugular.Request.Current
        sql.sqlite.Open("camp.db", readers: 4)
        hemorm.Sql
        templatelet.Dir("templates")
        Urls
        Site.App
    } {
        djugular.manage()?
    }
}
```

`sql.sqlite.Open` comes with Blood. It opens the file when your program starts, creates it if it isn't there, and keeps it open. One connection writes, and the readers can read at the same time.

| Option | Default | |
|---|---|---|
| `readers` | `0` | How many connections only read. With none, reading waits for writing |
| `busy_ms` | `5000` | How long to wait for somebody else's write before giving up |
| `trusted` | `false` | Skips checking the file as it opens, which takes longer the bigger it is. Only for a file that nobody else could have changed |

Give it at least one option, or `.{}` for none.

## What's already set

| In Django's settings | Here |
|---|---|
| `journal_mode=WAL` | Always on |
| `synchronous=NORMAL` | Always on |
| `transaction_mode: IMMEDIATE` | Every `atomic` |
| `timeout: 5` | `busy_ms` |
| `cache_size` | 16 MiB for each connection |
| `mmap_size`, `temp_store`, `journal_size_limit` | Blood's SQLite doesn't have them |

## Don't hold up the others

An [`atomic`](hemorm.md#transactions) on SQLite is the only thing that can write until its block ends. Everybody else who wants to save something waits. After `busy_ms` they get a `DatabaseError` that says the database is locked.

So keep anything slow out of the block, such as hashing a password or asking another website.

## Look after the file

- **Keep it out of the folder you deploy to,** so a new version doesn't replace it.
- **Keep it on the computer's own disk,** not a network drive.
- **`camp.db-wal` and `camp.db-shm` belong to it.** The newest rows can be in there. Don't delete them, and don't back up `camp.db` by copying it while the site runs.
- **Stop the site before you `migrate`.** The old version doesn't expect the new tables.

## Back it up

[Litestream](https://litestream.io) copies every change to S3, or somewhere like it, moments after it happens. Start your site this way:

```sh
litestream restore -if-db-not-exists -if-replica-exists -o camp.db s3://redwater/camp.db
./camp-site migrate
litestream replicate -exec "./camp-site runserver 8000" camp.db s3://redwater/camp.db
```

The first line fetches the newest copy on a computer that doesn't have the file yet, and does nothing on one that does. The last starts your site, and copies until it stops.

> [!CAUTION]
> Blood's SQLite is new, and so is using Litestream with it. It's been tried with Litestream 0.5.21, copying to a folder on the same computer and back. Restore a copy of yours, and look at it, before you need to.

## Use a file from somewhere else

Blood's SQLite is written in Blood, and can't open every file that the usual one can. These stop it:

- an index on an expression, such as `lower(title)`
- R-Tree tables
- `auto_vacuum`
- text stored as UTF-16

If the file won't open, your program stops as it starts, and doesn't say much:

| It prints | Look for |
|---|---|
| `blood failure: Usage` | One of the first three above |
| `blood failure: Internal` | UTF-16, or a file that isn't a SQLite database |
| `blood failure: Connection` | A file you aren't allowed to write to, or a folder |
