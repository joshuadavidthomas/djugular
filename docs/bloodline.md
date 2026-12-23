# bloodline

> [!WARNING]
> This describes bloodline as it should be. None of it is built yet.

bloodline is migrations. Change a model, and it works out what changed, writes a migration, and applies it.

## List your models

bloodline compares your models with your migrations, so an app lists both:

```blood
pub fn app() -> djugular.App {
    djugular.App {
        name: "blog"
        models: [Tag.model(), Post.model()]
        migrations: blog.migrations.all()
    }
}
```

`makemigrations` keeps `blog.migrations.all()` up to date. You keep `models` up to date, and `makemigrations` warns you when a foreign key points at a model that isn't listed.

## Make and apply migrations

| Command | What it does |
|---|---|
| `blood run -- makemigrations` | Writes a migration for whatever changed |
| `blood run -- migrate` | Applies the ones that haven't run |
| `blood run -- migrate blog 0001` | Goes to that migration, forward or back |
| `blood run -- showmigrations` | Lists them, and which have run |
| `blood run -- sqlmigrate blog 0001` | Prints a migration's SQL |

They take the options Django's do, such as `makemigrations --check` in CI and `makemigrations --merge` when two branches each added one. When bloodline can't tell a rename from a removal, it asks.

## Read a migration

A migration is a Blood file you commit. This is `blog/migrations/m0001_initial.blood`:

```blood
namespace blog.migrations

pub fn m0001_initial() -> bloodline.Migration {
    bloodline.Migration {
        app: "blog"
        name: "0001_initial"
        dependencies: [("auth", "0001_initial")]
        operations: [
            .CreateModel {
                name: "Tag"
                fields: [
                    .{ name: "id", kind: .BigAuto }
                    .{ name: "name", kind: .Char { max_length: 50 } }
                ]
            }
            .CreateModel {
                name: "Post"
                fields: [
                    .{ name: "id", kind: .BigAuto }
                    .{ name: "title", kind: .Char { max_length: 200 } }
                    .{ name: "author", kind: .ForeignKey { to: "auth.User", on_delete: .Cascade } }
                ]
            }
        ]
    }
}
```

The operations are Django's: `CreateModel`, `DeleteModel`, `RenameModel`, `AddField`, `RemoveField`, `AlterField`, `RenameField`, `AddIndex`, `RemoveIndex`, `AddConstraint`, `RemoveConstraint` and `RunSql`.

A migration that needs another to run first names it:

```blood
pub fn m0002_post_votes() -> bloodline.Migration {
    bloodline.Migration {
        app: "blog"
        name: "0002_post_votes"
        dependencies: [("blog", "0001_initial")]
        operations: [
            .AddField { model: "Post", field: .{ name: "votes", kind: .BigInt, default: .Some("0") } }
        ]
    }
}
```

## Change data

Use `RunSql`, with the SQL that undoes it if there is any:

```blood
pub fn m0003_reset_votes() -> bloodline.Migration {
    bloodline.Migration {
        app: "blog"
        name: "0003_reset_votes"
        dependencies: [("blog", "0002_post_votes")]
        operations: [
            .RunSql { sql: "UPDATE blog_post SET votes = 0 WHERE votes < 0", reverse: .None }
        ]
    }
}
```

There's no `RunPython`. A migration is plain data, and Blood data can't hold a function that uses the database.

## Go back

`migrate blog 0001` undoes everything after `0001`, newest first. An operation that can't be undone, such as `RunSql` without `reverse`, stops it before anything changes.
