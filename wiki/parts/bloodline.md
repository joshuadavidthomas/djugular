# bloodline

Migrations, as Josh named and described it ([source](../sources/2026-12-23-josh-porting-django.md)). Everything below is an agent's research and proposals.

## In the framework today

Built, and [the docs](../../docs/bloodline.md) describe it. It's in [src/djugular.bloodline/](../../src/djugular.bloodline).

- **It compares tables, not operations.** [schema.blood](../../src/djugular.bloodline/schema.blood) works out the tables before and after an operation and writes the SQL between them, so undoing is the same code with the two swapped.
- **It shares hemorm's table code,** so migrations and `hemorm.create_tables` make the same tables. Indexes and keys have names of their own, so a later migration knows what to rename or drop.
- **All the changes go in one list first,** in an order that works for every app, and the list is cut into migrations. An app gets a second one only when two apps would need each other.
- **SQLite remakes a table** for most changes, as Django does. Unlike Django, it turns foreign keys off only for a migration that does that, so a `DELETE` in a `RunSql` cascades. Afterwards it looks for keys that point nowhere.
- **The main test** takes a set of models through seven versions and back, on SQLite and PostgreSQL. After each step the tables have to match ones made fresh from the models, and the rows have to still be there.
- **Checked against Django 6.1.4:** [31 saved autodetector scenarios](../../src/djugular.bloodline/cases/README.md) run in `blood test` (`src/djugular.bloodline/django_cases_tests.blood`), comparing autodetected operations and cross-app dependencies against Django 6.1.4 and executing every scenario forward and back to `zero` on SQLite. Five scenarios intentionally emit equivalent or simpler operation sequences (cycle-breaker choice on circular FKs, deleting child before parent directly, in-place `RenameField` constraint updates, and skipping non-schema default-only edits) while reaching the exact same schema.
- **An app that's for others to install says so,** with `installed: true`, and `makemigrations` in their projects stops instead of writing for it. djugular's own users app does.

- **Migration lock:** `migrate` and `migrate_all` take an exclusive lock (`pg_advisory_xact_lock` per migration inside its transaction on PostgreSQL so pooled connections can never strand a session lock; atomic `CREATE TABLE "djugular_migration_lock"` / `DROP TABLE IF EXISTS` on SQLite so no lock table remains in `sqlite_schema`, with `migrate --force-unlock` to clear a stale SQLite lock after a crash).

Not built: squashing, `--fake-initial`, and more than one `unique_together` on a model, which hemorm doesn't have either. A default, a label or a list of choices that changes doesn't make a migration.

## In Django

`makemigrations` rebuilds the models as the existing migrations leave them, compares those with the models in the code, and writes the difference as a list of operations. Migrations depend on each other across apps, can be reversed, and hand a data migration the models as they were at that point ([links](../raw/2026-12-02-django-6.1.4.md#migrations)).

## What Blood changes

- **Blood's `sql.migrate` is simpler.** It runs numbered SQL scripts forward, one after another, and refuses a number lower than one it has already run. Two branches that each add a migration would clash, where Django has a dependency graph and `makemigrations --merge`. bloodline needs its own plan and record of what ran.
- **Finding the models.** A derive sees one type at a time, so [something has to list a project's models](../blood.md#what-works-differently-from-python). Django's `INSTALLED_APPS` does that job.
- **Old versions of models.** Django makes them while running. In Blood a struct exists only if it was compiled, so a data migration needs plain rows or SQL, or a struct written out in the migration.

## In other ports

Both [Laravel for Rust](../raw/2026-12-22-laravel-rust.md#migrations) and [Artery](../raw/2026-12-23-artery-orm.md) only go forward. Artery can write a new table's SQL from its struct, but neither finds later changes to a model. Doing that would set bloodline apart.

## Open

- **Reversing:** support it as Django does, or only go forward as Blood and both ports do? Built both ways.
- **What a migration file is:** Blood code, SQL, or a data file the tool reads? Built as a Blood file holding a list of Django's operations, with `RunSql` and no `RunPython`.
- **Listing the models:** by hand, or by a tool that reads the source? Built by hand, in `djugular.App`.
