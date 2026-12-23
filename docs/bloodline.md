# bloodline

> [!WARNING]
> This describes bloodline as it should be. None of it is built yet.

bloodline is migrations. Change a model, and it works out what changed, writes a migration, and applies it.

## List your models

bloodline compares your models with your migrations, so an app lists both:

```blood
pub fn app() -> djugular.App {
    djugular.App {
        name: "camp"
        models: [Weapon.model(), Incident.model()]
        migrations: camp.migrations.all()
    }
}
```

`makemigrations` keeps `camp.migrations.all()` up to date. You keep `models` up to date, and `makemigrations` warns you when a foreign key points at a model that isn't listed.

## Make and apply migrations

| Command | What it does |
|---|---|
| `blood run -- makemigrations` | Writes a migration for whatever changed |
| `blood run -- migrate` | Applies the ones that haven't run |
| `blood run -- migrate camp 0001` | Goes to that migration, forward or back |
| `blood run -- showmigrations` | Lists them, and which have run |
| `blood run -- sqlmigrate camp 0001` | Prints a migration's SQL |

They take the options Django's do, such as `makemigrations --check` in CI and `makemigrations --merge` when two branches each added one. When bloodline can't tell a rename from a removal, it asks.

## Read a migration

A migration is a Blood file you commit. This is `camp/migrations/m0001_initial.blood`:

```blood
namespace camp.migrations

pub fn m0001_initial() -> bloodline.Migration {
    bloodline.Migration {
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

The operations are Django's: `CreateModel`, `DeleteModel`, `RenameModel`, `AddField`, `RemoveField`, `AlterField`, `RenameField`, `AddIndex`, `RemoveIndex`, `AddConstraint`, `RemoveConstraint` and `RunSql`.

A migration that needs another to run first names it:

```blood
pub fn m0002_incident_screams() -> bloodline.Migration {
    bloodline.Migration {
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

Use `RunSql`, with the SQL that undoes it if there is any:

```blood
pub fn m0003_reset_screams() -> bloodline.Migration {
    bloodline.Migration {
        app: "camp"
        name: "0003_reset_screams"
        dependencies: [("camp", "0002_incident_screams")]
        operations: [
            .RunSql { sql: "UPDATE camp_incident SET screams = 0 WHERE screams < 0", reverse: .None }
        ]
    }
}
```

There's no `RunPython`. A migration is plain data, and Blood data can't hold a function that uses the database.

## Go back

`migrate camp 0001` undoes everything after `0001`, newest first. An operation that can't be undone, such as `RunSql` without `reverse`, stops it before anything changes.
