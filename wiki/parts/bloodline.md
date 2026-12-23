# bloodline

Migrations, as Josh named and described it ([source](../sources/2026-12-23-josh-porting-django.md)). Everything below is an agent's research and proposals.

## In the framework today

Nothing is built yet.

## In Django

`makemigrations` rebuilds the models as the existing migrations leave them, compares those with the models in the code, and writes the difference as a list of operations. Migrations depend on each other across apps, can be reversed, and hand a data migration the models as they were at that point ([links](../raw/2026-12-02-django-6.1.4.md#migrations)).

## What Blood changes

- **Blood's `sql.migrate` is simpler.** It runs numbered SQL scripts forward, one after another, and refuses a number lower than one it has already run. Two branches that each add a migration would clash, where Django has a dependency graph and `makemigrations --merge`. bloodline needs its own plan and record of what ran.
- **Finding the models.** A derive sees one type at a time, so [something has to list a project's models](../blood.md#what-works-differently-from-python). Django's `INSTALLED_APPS` does that job.
- **Old versions of models.** Django makes them while running. In Blood a struct exists only if it was compiled, so a data migration needs plain rows or SQL, or a struct written out in the migration.

## In other ports

Both [Laravel for Rust](../raw/2026-12-22-laravel-rust.md#migrations) and [Artery](../raw/2026-12-23-artery-orm.md) only go forward. Artery can write a new table's SQL from its struct, but neither finds later changes to a model. Doing that would set bloodline apart.

## Open

- **Reversing:** support it as Django does, or only go forward as Blood and both ports do?
- **What a migration file is:** Blood code, SQL, or a data file the tool reads?
- **Listing the models:** by hand, or by a tool that reads the source?
