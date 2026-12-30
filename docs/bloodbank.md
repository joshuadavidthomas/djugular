# Backups

bloodbank is backups. It copies your SQLite database somewhere else, a second or two after anything changes. If the computer ends up at the bottom of the lake, start your site on another one, and it fetches the copy before it opens.

This is for [SQLite](sqlite.md). Whoever runs your PostgreSQL server should have backups of their own.

## Set it up

`djugular.bloodbank` is a package of its own, next to `djugular`. Add `Dep { name: "djugular.bloodbank", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` to `deps` in your site's `package.blood`, and `Dep { name: "djugular.storage", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` for the `djugular.storage.Bucket` it copies to.

Say where the copies go, with a [bucket](files.md#configure-stores) that has nothing else in it. Then provide `djugular.bloodbank.Backups` before the database, and `djugular.bloodbank.Copying` anywhere after it. Let `djugular.bloodbank.manage()` go first, so it can run its own commands:

```blood
fn boathouse() -> djugular.storage.Bucket needs { djugular.Host } fails { djugular.env.Error } {
    djugular.storage.Bucket {
        name: "redwater-backups"
        location: "us-east-1"
        key: djugular.env.get("S3_KEY")?
        secret_key: .Some(djugular.env.Secret.new(djugular.env.get("S3_SECRET")?))
        private: true
    }
}

pub fn main() needs { djugular.Host } fails { djugular.Error, djugular.env.Error, sql.Error } {
    let settings = settings()
    let place: djugular.bloodbank.Place = if settings.debug { .Nowhere } else { .S3(boathouse()?) }
    provide {
        tls.Unaudited
        djugular.Config(settings)
        djugular.Workers
        djugular.bloodbank.Backups("camp.db", to: place)
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        djugular.bloodbank.Copying
        djugular.templatelet.Dir("templates")
        visitors.Server
    } {
        if djugular.bloodbank.manage()? { return }
        djugular.manage()?
    }
}
```

| `to` | Where the copies go |
|---|---|
| `.S3(..)` | Amazon S3, or anything that speaks it, such as Cloudflare R2 |
| `.Folder("/mnt/spare/camp")` | A folder that's already there. If it's on the same disk as the database, they'll drown together |
| `.Nowhere` | No copies, and nothing is fetched |

`Backups` says where the copies go, and fetches the newest one if the database isn't there, so it has to come before `sql.sqlite.Open`. `Copying` does the copying, so it needs the database. It's what `runserver` runs beside your site (its `djugular.Background`): it starts with a full copy, then sends only what changed. When you stop the site, it copies the last of it before it leaves. If `main` has `Backups` and not `Copying`, `manage()` stops `runserver` from starting, instead of letting it run without copies.

`manage()` runs `backups` and `transfusion`, and says it did. For any other command it does nothing, and `djugular.manage()` runs it.

There's a new file next to the database, `camp.db-bloodbank`. It's empty, and it makes sure only one program copies at a time. When you put up a new version of your site, the old one can still be running, and the new one takes over the copying when it's gone.

> [!CAUTION]
> Only one site can use a place. Your own computer has the same `main` as the server, so give it `.Nowhere`, as above, or your test campers end up in the real camp's backups.

## What it keeps

Seven days, unless you say: `djugular.bloodbank.Backups("camp.db", to: place, keep_days: 30)`. The further back you go, the bigger the steps:

| How long ago | You can go back to |
|---|---|
| The last hour | Any second |
| The last day | Any half minute |
| Before that | Any five minutes |

There's a new full copy every day.

> [!NOTE]
> A row you delete stays in the backups until they're too old to keep. If somebody asks you to forget them, that's when you really have. The copies also hold everything else in the database, such as sessions and hashed passwords, so keep the bucket private.

## See what you have

```sh
./camp-site backups
```

```text
camp.db is copied to the bucket redwater-backups.

Newest: 2026-12-24 21:40:07 UTC, 2 seconds ago
Oldest: 2026-12-17 21:35:00 UTC
Full copies: 8
```

## Get it back

**On a new computer,** start your site as usual. If `camp.db` isn't there, `djugular.bloodbank.Backups` fetches the newest copy, whichever command you run first. If there's no copy either, this is a new camp, and it starts with an empty database.

**After a mistake,** such as deleting the whole cabin, give the database a transfusion from just before it:

```sh
./camp-site transfusion before.db --at "2026-12-24 21:39"
```

The time is in UTC, like the ones from `backups`. Leave out `--at` for the newest copy. `transfusion` (`restore` also works as an alias) never writes over a file, so you can look through `before.db` while the site runs. With `--if-missing`, a file that's there already is left as it is, and `transfusion` does nothing, with `--at` or without it.

To use it as your database, stop the site first. Then move the old files out of the way, and put the new one in their place:

```sh
mkdir buried
mv camp.db* buried/
mv before.db camp.db
```

Start the site, and it copies this one from now on. The backups from before are still there, in case you need to go back further.

> [!TIP]
> Try it before you need it. A backup nobody has restored is only a rumor.

## When something goes wrong

| If | Then |
|---|---|
| The computer dies | The new one has everything up to a second or two before |
| The place can't be reached while your site runs | Your site carries on, and prints that it can't copy. It catches up when it can |
| The place can't be reached, and there's no `camp.db` | Your program stops, instead of starting an empty camp on top of a real one |
| `camp.db` is there, but empty, and the copies aren't | Your program stops, and asks you to move it out of the way |
| Another site copies to the same place | The first one notices within a minute, stops copying, and says so. Its older copies are still there |
| A copy in the middle is missing | `transfusion` and the fetch on a new computer stop, and say which change is missing, instead of putting back the older part without a word. `--at` can still go back to before the gap |

## Use Litestream instead

The copies are in [Litestream](https://litestream.io)'s format, LTX. Its own program can restore them without djugular:

```sh
litestream restore -o camp.db s3://redwater-backups/camp.db
```

It can make them too. Leave out `djugular.bloodbank.Backups`, and start your site this way:

```sh
litestream restore -if-db-not-exists -if-replica-exists -o camp.db s3://redwater-backups/camp.db
./camp-site migrate
litestream replicate -exec "./camp-site runserver 8000" camp.db s3://redwater-backups/camp.db
```

The first line fetches the newest copy on a computer that doesn't have the file yet, and does nothing on one that does. The last starts your site, and copies until it stops. Don't use both at once.
