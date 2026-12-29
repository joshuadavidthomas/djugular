# bloodline

bloodline is migrations. Change a model, and it works out what changed, writes a migration, and applies it.

## Set it up

Migrations go in your app's `migrations` folder. Start it with one file, `migrations/all.blood`:

```blood
namespace camp.migrations

pub fn all() -> Vec<djugular.bloodline.Migration> { [] }
```

Then have your app list its models and its migrations:

```blood
pub fn app() -> djugular.App {
    djugular.App {
        name: "camp"
        models: [Weapon.model(), Incident.model()]
        migrations: camp.migrations.all()
    }
}
```

`makemigrations` keeps `all` up to date. You keep `models` up to date. If a foreign key points at a model that isn't in any app's list, `makemigrations` stops and says so.

It looks for the `migrations` folder in a folder with the app's name, and otherwise in the one you run it from. If yours is somewhere else, give the app a `folder`, such as `folder: "src/camp"`.

## Make and apply migrations

| Command | What it does |
|---|---|
| `blood run -- makemigrations` | Writes a migration for whatever changed |
| `blood run -- migrate` | Applies the ones that haven't run |
| `blood run -- migrate camp 0001` | Goes to that migration, forward or back. `zero` undoes them all |
| `blood run -- showmigrations` | Lists them, and which have run |
| `blood run -- sqlmigrate camp 0001` | Prints a migration's SQL, without running it |

These options work as in Django:

| Command | Options |
|---|---|
| `makemigrations` | App names, `--check`, `--dry-run`, `--empty`, `--merge`, `--name`, `--noinput` |
| `migrate` | `--fake`, `--plan`, `--force-unlock` (migrations take an exclusive lock automatically, so two servers can't migrate concurrently. On PostgreSQL each migration takes `pg_advisory_xact_lock` in its own transaction, so the lock ends with it and can't be left behind. On SQLite it's the `djugular_migration_lock` table, which `--force-unlock` clears after a crash) |
| `sqlmigrate` | `--backwards` |

`makemigrations` asks when it can't tell:

- **Was it renamed?** When one field goes and another of the same type appears, it asks whether they're the same field.
- **What goes in the rows you already have?** A new field that can't be empty needs a value for them. It uses the field's default, and asks if there isn't one.

With `--noinput` it doesn't ask. A rename becomes a removal and an addition, and a field with no value to use stops it.

Only what changes a table makes a migration. A new default, label or choice doesn't.

Each migration runs in a transaction. If any of it fails, none of it is kept, and the ones before it stay.

On SQLite, run `migrate` (or `djugular.bloodline.migrate_all`) outside `djugular.hemorm.atomic`. Some changes make a table again, which needs foreign keys turned off, and SQLite won't turn them off inside a transaction. Rather than let `DROP TABLE` delete the rows that point at the table, such a migration stops before it changes anything.

## Read a migration

A migration is a Blood file you commit. This is `camp/migrations/m0001_initial.blood`:

```blood
namespace camp.migrations

pub fn m0001_initial() -> djugular.bloodline.Migration {
    djugular.bloodline.Migration {
        app: "camp"
        name: "0001_initial"
        dependencies: [("auth", "0001_initial")]
        operations: [
            .CreateModel {
                name: "Weapon"
                fields: [
                    .{ name: "id", kind: .BigAuto }
                    .{ name: "name", kind: .Char { max_length: 50 } }
                ]
            }
            .CreateModel {
                name: "Incident"
                fields: [
                    .{ name: "id", kind: .BigAuto }
                    .{ name: "title", kind: .Char { max_length: 200 } }
                    .{ name: "reporter", kind: .ForeignKey { to: "auth.User", on_delete: .Cascade } }
                ]
            }
        ]
    }
}
```

The operations are Django's:

| For | Operations |
|---|---|
| Models | `CreateModel`, `DeleteModel`, `RenameModel`, `AlterTable` |
| Fields | `AddField`, `RemoveField`, `AlterField`, `RenameField` |
| Indexes, and fields that are unique as a set | `AddIndex`, `RemoveIndex`, `AddConstraint`, `RemoveConstraint` |
| Anything else | `RunSql` |

You can edit a migration before you apply it. An `AddIndex` you write yourself is kept, though a model has nowhere to mention it.

A migration that needs another to run first names it. `default` is what the rows you already have get:

```blood
pub fn m0002_incident_screams() -> djugular.bloodline.Migration {
    djugular.bloodline.Migration {
        app: "camp"
        name: "0002_incident_screams"
        dependencies: [("camp", "0001_initial")]
        operations: [
            .AddField { model: "Incident", field: .{ name: "screams", kind: .BigInt, default: .Some("0") } }
        ]
    }
}
```

## Change data

Run `makemigrations camp --empty`, and use `RunSql`. Give it the SQL that undoes it, if there is any:

```blood
pub fn m0003_reset_screams() -> djugular.bloodline.Migration {
    djugular.bloodline.Migration {
        app: "camp"
        name: "0003_reset_screams"
        dependencies: [("camp", "0002_incident_screams")]
        operations: [
            .RunSql { sql: "UPDATE camp_incident SET screams = 0 WHERE screams < 0", reverse: .None }
        ]
    }
}
```

Keep it in a migration of its own. SQLite can't change most things about a column, so bloodline makes the table again, and foreign keys are off while it does. Rows you delete in the same migration wouldn't take the ones that point at them. If that leaves a row in any app pointing at nothing, the migration fails and nothing is kept.

All of a migration is saved, or none of it, so it can't have a `BEGIN`, a `COMMIT` or a `ROLLBACK` of its own. `migrate` says so before it changes anything.

There's no `RunPython`. A migration is plain data, and Blood data can't hold a function that uses the database.

## Go back

`migrate camp 0001` undoes everything after `0001`, newest first, in other apps too if they depend on it. An operation that can't be undone, such as `RunSql` without `reverse`, stops it before anything changes.

Undoing a `RemoveField` brings back the field, but not what was in it.

## When two branches add one each

Both migrations come after the same one, and bloodline doesn't know which goes first. `migrate` stops and says so. Run `makemigrations --merge`, which writes a migration that comes after both. Check first that they don't change the same thing.
