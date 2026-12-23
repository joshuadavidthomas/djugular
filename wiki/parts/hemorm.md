# hemorm

Josh named it ([source](../sources/2026-12-23-josh-porting-django.md)). Everything below is an agent's research and proposals.

## In the framework today

Built, and [the docs](../../docs/hemorm.md) describe it. It's in [src/hemorm/](../../src/hemorm), and the same tests run on SQLite and on PostgreSQL.

- **A query is data until the last moment.** `Query` holds conditions, joins and changes, and [sql.blood](../../src/hemorm/sql.blood) turns it into SQL for either database. A layer's `only` is kept as a rule for one table, and the writer applies it wherever that table comes up: the rows, `has`, `any`, `select_related`, `prefetch_related` and counts. It isn't applied inside another rule.
- **It uses Blood's database clients, not its `sql` package.** `sql` opens the database before anything asks for it, can't be wrapped in one layer that has a name, and drops the database's error message.
- **One connection for each database.** Blood's server answers one request at a time, so an open transaction belongs to whoever opened it. A program that queries from several tasks at once would share it by mistake.
- **A row in a template is more than a map.** It prints as its `display`, equals another row by table and id, and leaves out fields marked `secret`, such as a password's hash. templatelet has a kind of value for it.
- **Deleting is the database's job,** through `ON DELETE`. Django finds the rows itself. It's faster, but a layer doesn't see what goes along.
- **Speed,** on an M-series Mac in a release build: about 8 µs to insert a row in memory, 19 µs in a file, 6 µs to get one by its id, and 0.4 ms for 1,000 rows with their authors.

Not built: dates without times, decimals, JSON and UUIDs, more than one set of `unique_together`, and lookups across two foreign keys in `select_related`.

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
| Tidying a row before it's saved, or refusing it | [`before_save`](../../docs/hemorm.md#before-a-row-is-saved), which only has the row |
| Doing something after a save | [A layer](../../docs/hemorm.md#do-something-after-a-save) that reads `answer.created()` or `answer.saved()` |
| Anything that needs the database, mail or who's asking | [A layer around `hemorm.Db`](../../docs/hemorm.md#rules-for-every-query) |

**There's no `after_save`.** Josh [agreed to the split](../sources/2026-12-23-josh-save-hooks.md): what a model's hook can do ends where a service begins, because [a trait's function can't use one](../blood.md#what-works-differently-from-python), and everything people do after a save needs one.

Layers ask things of hemorm:

- **Everything goes through one function,** `run(query)`. With one for reads and another for writes, a rule could cover one and miss the other.
- **A query stays data until the innermost layer,** so that layers can read it and add to it. The layers of Blood's own `sql` see only finished SQL.
- **`only` has to reach every use of a model,** joins and `prefetch_related` included. If it misses one, people see rows they shouldn't. A test covers each of them.
- **The user has to be looked up once per request.** A rule asks on every query.
- **`id` stays written out,** because a derive can't add a field to a struct.

## In other ports

- [Artery's ORM](../raw/2026-12-23-artery-orm.md) sits on Blood's `sql` package: `query<Post>().preload(Post.author())`. Reading a relation that wasn't loaded is an error.
- [Laravel for Rust](../raw/2026-12-22-laravel-rust.md#models) has typed columns and never loads a relationship by itself.

## Open

- **`m2m_changed`:** a layer sees a many-to-many change, but nothing tells it which two rows it was about.
- **A rule that was forgotten:** an app mounted without its layer shows everything, and nothing complains. Could `check` list which apps have which rules, or could a model say it needs one?
- **What rules cost:** nobody has measured a stack of layers on a busy page.
- **More than one connection,** for a program with several tasks. Who a transaction belongs to has to be settled first.
- **The compiler bug around blocks:** a value that a block uses can't be given away afterwards, unless the method is `@inline`. hemorm's methods are, but [other people's won't be](../blood.md#before-relying-on-it). Nobody has reported it to Blood.
- **Lookup style:** typed columns, or something that reads more like Django's `title__contains`? Proposed in the docs: typed columns with Django's lookup names, `Post.objects().filter { p => p.title.icontains("x") }`.
- **Lazy relations:** is an unloaded relation an error, or does asking for it run a query? Proposed in the docs: `post.author.get()?` runs a query unless `select_related` loaded the row, and a template that reads an unloaded one fails.
- **Where the shared value type lives:** in templatelet, which hemorm would then depend on, or in a small package of its own? The stubs do the first.
- **Dates and decimals:** the docs have no field for a date without a time, a time alone, a decimal, JSON or a UUID. Django has them all. What are they in Blood?
