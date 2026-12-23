# hemorm

Josh named it ([source](../sources/2026-12-23-josh-porting-django.md)). Everything below is an agent's research and proposals.

## In the framework today

Nothing is built yet.

## In Django

A model class describes a table, and a `QuerySet` builds a query a step at a time and runs it only when its results are needed. `django/db` is 54,928 lines with migrations and four database backends, so hemorm is by far the largest of the three parts ([links](../raw/2026-12-02-django-6.1.4.md#orm)).

## What Blood changes

- **Models.** Django builds a model from a class with a metaclass. Here it would be a struct with a [derive](../blood.md#what-it-gives-djugular).
- **Lookups.** `filter(title__contains="x")` spells the lookup inside an argument's name, which Blood can't do. Both other ports use typed columns, which also catch a wrong type when compiling.
- **Lazy relations.** Reading `post.author` in Django can quietly run a query. In Blood a function that uses the database [has to say so](../blood.md#what-it-gives-djugular), and reading a field isn't a function call, so a relation would be loaded ahead or asked for by a call.
- **Expressions.** `F("votes") + 1` needs methods instead of operators.
- **Databases.** SQLite and PostgreSQL only, unless djugular writes an adapter.

## In other ports

- [Artery's ORM](../raw/2026-12-23-artery-orm.md) sits on Blood's `sql` package: `query<Post>().preload(Post.author())`. Reading a relation that wasn't loaded is an error.
- [Laravel for Rust](../raw/2026-12-22-laravel-rust.md#models) has typed columns and never loads a relationship by itself.

## Open

- **On Blood's `sql` package or not:** building on it brings adapters, transactions and typed columns. Its interface is also changing from day to day. Proposed: build on it.
- **Lookup style:** typed columns, or something that reads more like Django's `title__contains`?
- **Lazy relations:** is an unloaded relation an error, or does asking for it run a query?
