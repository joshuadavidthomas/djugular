# hemorm

Josh named it ([source](../sources/2026-12-23-josh-porting-django.md)). Everything below is an agent's research and proposals.

## In the framework today

Nothing is built yet. [docs/hemorm.md](../../docs/hemorm.md) drafts the API.

## In Django

A model class describes a table, and a `QuerySet` builds a query a step at a time and runs it only when its results are needed. `django/db` is 54,928 lines with migrations and four database backends, so hemorm is by far the largest of the three parts ([links](../raw/2026-12-02-django-6.1.4.md#orm)).

## What Blood changes

- **Models.** Django builds a model from a class with a metaclass. Here it would be a struct with a [derive](../blood.md#what-it-gives-djugular). One that makes `Post.fields()`, `Post.objects()` and `post.save()` [works with 0.0.19](../raw/2026-12-23-blood-api-probes.md#the-model-deriver).
- **Lookups.** `filter(title__contains="x")` spells the lookup inside an argument's name, which Blood can't do. Both other ports use typed columns, which also catch a wrong type when compiling. A closure can receive them, `.filter { p => .. }`, [with two costs](../raw/2026-12-23-blood-api-probes-2.md#results): `QuerySet` has a second type parameter, and a query can't sit in an `if` condition.
- **Lazy relations.** Reading `post.author` in Django can quietly run a query. In Blood a function that uses the database [has to say so](../blood.md#what-it-gives-djugular), and reading a field isn't a function call, so a relation would be loaded ahead or asked for by a call.
- **Expressions.** `F("votes") + 1` needs methods instead of operators.
- **Templates.** A model can be a template's value, so hemorm has to know templatelet's value type.
- **Transactions.** `transaction.atomic()` becomes a function that takes a block. A layer [can't do it](../raw/2026-12-23-blood-api-probes.md#the-transaction-as-a-layer), and queries in the block still go to the database outside it, so hemorm's own database layer has to know a transaction is open.
- **Databases.** SQLite and PostgreSQL only, unless djugular writes an adapter.

## What replaces inheritance

Django models get their behavior from `models.Model`, mixins and abstract classes. Blood has none of those. [Josh asked](../sources/2026-12-23-josh-inheritance.md) what does the job, and whether dependency injection could. What came out of it, and [how it was tested](../sources/2026-12-23-row-layers.md):

| For | Use |
|---|---|
| Methods every model has | The derive |
| Shared fields | [A struct you include](../../docs/hemorm.md#share-fields-between-models), with its fields in the same table |
| Tidying a row before it's saved | [`before_save`](../../docs/hemorm.md#tidy-a-row-before-its-saved), which can only change the row |
| Anything that needs the database, mail or who's asking | [A layer around `hemorm.Db`](../../docs/hemorm.md#rules-for-every-query) |

The last one asks things of hemorm:

- **Everything goes through one function,** `run(query)`. With one for reads and another for writes, a rule could cover one and miss the other.
- **A query stays data until the innermost layer,** so that layers can read it and add to it. That sits on top of Blood's `sql`, whose own layers see only finished SQL.
- **`only` has to reach every use of a model,** joins and `prefetch_related` included. Tested for conditions and for `has`, not for joins. If it misses one, people see rows they shouldn't.
- **The user has to be looked up once per request.** A rule asks on every query.
- **`id` stays written out,** because a derive can't add a field to a struct.

## In other ports

- [Artery's ORM](../raw/2026-12-23-artery-orm.md) sits on Blood's `sql` package: `query<Post>().preload(Post.author())`. Reading a relation that wasn't loaded is an error.
- [Laravel for Rust](../raw/2026-12-22-laravel-rust.md#models) has typed columns and never loads a relationship by itself.

## Open

- **A rule that was forgotten:** an app mounted without its layer shows everything, and nothing complains. Could `check` list which apps have which rules, or could a model say it needs one?
- **What rules cost:** nobody has measured a stack of layers on a busy page.
- **On Blood's `sql` package or not:** building on it brings adapters, transactions and typed columns. Its interface is also changing from day to day. Proposed: build on it.
- **Lookup style:** typed columns, or something that reads more like Django's `title__contains`? Proposed in the docs: typed columns with Django's lookup names, `Post.objects().filter { p => p.title.icontains("x") }`.
- **Lazy relations:** is an unloaded relation an error, or does asking for it run a query? Proposed in the docs: `post.author.get()?` runs a query unless `select_related` loaded the row, and a template that reads an unloaded one fails.
- **Where the shared value type lives:** in templatelet, which hemorm would then depend on, or in a small package of its own? The stubs do the first.
- **Dates and decimals:** the docs have no field for a date without a time, a time alone, a decimal, JSON or a UUID. Django has them all. What are they in Blood?
