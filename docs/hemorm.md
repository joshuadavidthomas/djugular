# Models and queries

hemorm is the ORM. A struct is a table, a query is built a step at a time, and the compiler checks both.

## Define a model

```blood
@derive(Eq, Show, djugular.hemorm.Choices)
pub enum Status { Unexplained, Explained }

@derive(djugular.hemorm.Model)
pub struct Weapon {
    id: i64 = 0
    @djugular.hemorm.Model(max_length: 50, unique: true) name: str
}

@derive(djugular.hemorm.Model)
@djugular.hemorm.Model(ordering: "-explained_at", display: "title")
pub struct Incident {
    id: i64 = 0
    @djugular.hemorm.Model(max_length: 200) title: str
    @djugular.hemorm.Model(max_length: 200, unique: true, kind: .Slug) slug: str = ""
    report: str = ""
    status: Status = .Unexplained
    screams: i64 = 0
    explained_at: Option<std.time.Timestamp> = .None
    weapons: djugular.hemorm.ManyToMany<Weapon> = djugular.hemorm.many()
    @djugular.hemorm.Model(on_delete: .Cascade) reporter: djugular.hemorm.ForeignKey<User>
}
```

`id` is the primary key, and `0` means the row isn't saved yet. The table is named after the app and the model, so `Incident` in `camp` is `camp_incident`. The app is the last part of the model's namespace. A field with a default can be left out when you make one.

When you add or change a model, [make a migration](bloodline.md).

### Field types

| Type | Column |
|---|---|
| `str` | Text, or `varchar` with `max_length` |
| `i64`, `i32`, `i16` | Integer |
| `f64` | Floating point |
| `bool` | Boolean |
| `std.time.Timestamp` | Date and time |
| `djugular.hemorm.Date` | Calendar date (`YYYY-MM-DD`, `date` column) |
| `djugular.hemorm.Decimal` | Exact base-10 decimal, every digit kept as written, trailing zeros too (`text` on SQLite, `numeric` on PostgreSQL). SQLite compares and sorts it as text |
| `djugular.hemorm.Json` | Validated JSON document (`text` on SQLite, `jsonb` on PostgreSQL) |
| `djugular.hemorm.Uuid` | Canonical lowercase RFC 4122 UUID (`varchar(36)` on SQLite, `uuid` on PostgreSQL) |
| An enum that derives `djugular.hemorm.Choices` | The name, as text. This is Django's `choices` |
| `djugular.hemorm.ForeignKey<T>` | The other row's `id` |
| `djugular.hemorm.ManyToMany<T>` | A table of its own |
| `Option<T>` | Any of the others, allowing `NULL` |

For one-to-one, use a `ForeignKey` with `unique: true`.

### Field options

| Option | What it does |
|---|---|
| `max_length`, `unique`, `index`, `column` | As in Django. `column` is `db_column` |
| `on_delete` | Required on a `ForeignKey`: `.Cascade`, `.Protect`, `.Restrict`, `.SetNull` or `.DoNothing`. The database does it, so [a layer](#rules-for-every-query) doesn't see the rows that go along |
| `kind` | `.Email`, `.Url`, `.Slug`, `.Image` or `.File`. Forms and the admin check the value and pick an input |
| `auto_now`, `auto_now_add` | Set the time on every save, or on the first |
| `include` | Add [another struct's fields](#share-fields-between-models) to this model |
| `label`, `help_text`, `blank`, `editable` | For forms and the admin. `label` is Django's `verbose_name` |
| `secret` | Keep it out of templates, such as a password's hash |

### Model options

These go above the struct, and do the job of Django's `class Meta`:

| Option | What it does |
|---|---|
| `ordering` | The order when a query doesn't say, such as `"-explained_at"` |
| `display` | The field that stands for the row in the admin, in menus and in `{{ incident }}`. This is `__str__` |
| `table` | The table's name |
| `unique_together` | Fields that are unique as a set, such as `"reporter,slug"` |
| `plural` | The model's name for more than one |
| `hooks` | Run [`before_save`](#before-a-row-is-saved) |

A name that isn't one of the model's fields doesn't compile.

### Share fields between models

In Django you'd write an abstract model or a mixin. Here you put the fields in a struct, and include it:

```blood
@derive(djugular.hemorm.Mixin)
pub struct Stamps {
    @djugular.hemorm.Model(auto_now_add: true) created_at: Option<std.time.Timestamp> = .None
    @djugular.hemorm.Model(auto_now: true) updated_at: Option<std.time.Timestamp> = .None
}

pub fn Stamps.was_edited(s: Stamps) -> bool { s.created_at != s.updated_at }

@derive(djugular.hemorm.Model)
pub struct Rumor {
    id: i64 = 0
    text: str
    @djugular.hemorm.Model(include: true) stamps: Stamps = Stamps {}
}

fn latest() -> Option<Rumor> needs { djugular.hemorm.Db } fails { djugular.hemorm.Error } {
    Rumor.objects().order_by { r => [r.created_at.desc()] }.first()?
}
```

The options are still written `@djugular.hemorm.Model(..)`. `created_at` and `updated_at` are columns of the table like any other. Queries, templates, forms and the admin use those names. Only in Blood do you go through the struct: `rumor.stamps.created_at`, and `rumor.stamps.was_edited()`.

Include as many as you like. Two fields with the same name don't compile, so there's no order to remember.

### Add a method

A function named after the model is a method on it:

```blood
pub fn Incident.is_loud(incident: Incident) -> bool { incident.screams >= 10 }
```

## Create, change and delete

```blood
let robin = User.create(.{ username: "robin", email: "robin@example.com" })?
let incident = Incident.create(.{ title: "Blood in the boathouse", report: "It isn't mine.", reporter: robin.key() })?

incident.title = "More blood in the boathouse"
incident.save()?

incident.delete()?
```

`create` gives you the saved row, with its `id`. The `.{ .. }` is short for `Incident { .. }`, because Blood knows which struct goes there. `robin.key()` is a foreign key to Robin. If you only have an id, use `djugular.hemorm.key(id)`. If somebody else has deleted the row, `save` fails with `DoesNotExist`.

`save` writes every column, as in Django. If two people edit the same row, the later save undoes the earlier one, even in fields the second person didn't touch. To change one field and leave the rest alone, use [`update`](#change-many-rows).

Saving doesn't check `max_length` and the like. As in Django, that's the job of [a form](intake.md).

```blood
let weapons = Weapon.bulk_create([.{ name: "machete" }, .{ name: "canoe paddle" }])?
let (weapon, created) = Weapon.objects()
    .filter { w => w.name.eq("rope") }
    .get_or_create(.{ name: "rope" })?
```

`get_or_create` gives you the row that matches the filter. If there isn't one, it saves the row you gave it. It fails, and saves nothing, if the filter wouldn't find that row, because then every call would add another. It also fails without a filter.

### Before a row is saved

With `hooks: true`, hemorm calls your `before_save` each time it saves a row with `create`, `bulk_create` or `save`. It can tidy the row, or refuse it:

```blood
@derive(djugular.hemorm.Model)
@djugular.hemorm.Model(hooks: true)
pub struct Cabin { id: i64 = 0, name: str, slug: str = "" }

impl djugular.hemorm.Hooks for Cabin {
    fn before_save(mut row: Self) fails { djugular.hemorm.Error } {
        row.name = row.name.trim().clone()
        if row.name.is_empty() { fail djugular.hemorm.Error.Refused { message: "A cabin needs a name." } }
        if row.slug.is_empty() { row.slug = row.name.lower().replace(" ", "-") }
    }
}
```

A new row's `id` is still 0. If `before_save` refuses one row of a `bulk_create`, none are saved. It doesn't run for [`update`](#change-many-rows) or from [the admin](morgue.md#differences-from-django), which work without loading the struct. If a rule has to hold there too, put it in [a layer](#rules-for-every-query).

To tell somebody what they typed wrong, use [a form](intake.md). This is for what has to be true however the row got here.

`before_save` only has the row. There's no `after_save`, because what you'd do there needs the database, a queue or mail, and that's a job for [a layer](#do-something-after-a-save).

## Query

`Incident.objects()` is every incident, explained or not. Narrow it down with a block that gets the model's fields:

```blood
let loudest = Incident.objects()
    .filter { i => i.status.eq(.Explained) }
    .filter { i => i.title.icontains("blood").or(i.screams.gte(10)) }
    .exclude { i => i.explained_at.is_null() }
    .order_by { i => [i.screams.desc(), i.title.asc()] }
    .limit(10)
    .all()?
```

`.slice(20, 30)` is Django's `[20:30]`. It works inside a `limit` that's already there, so a slice of the ten loudest is never the eleventh.

Nothing runs until you ask for a result:

| To get | Call |
|---|---|
| Every row | `all()?` |
| The first or last row, if there is one | `first()?`, `last()?` |
| Exactly one row | `get()?` |
| One column of every row | `values_list { i => i.title }?` |
| How many | `count()?` |
| Whether there are any | `exists()?` |

**Conditions** are methods on a field, named after Django's lookups: `eq`, `gt`, `gte`, `lt`, `lte`, `in_list`, `iexact`, `contains`, `icontains`, `startswith`, and on an `Option` field `is_null` and `is_not_null`. Combine them with `and`, `or` and `not`. On an `Option<T>` field they take a plain `T`. `contains` and `startswith` care about capitals, on SQLite too.

A field knows its model, its type and whether it can be empty. These don't compile:

```text
Incident.objects().filter { i => i.titel.eq("Blood") }     // no such field
Incident.objects().filter { i => i.screams.eq("ten") }     // screams is a number
Incident.objects().filter { i => i.title.is_null() }       // every incident has a title
Incident.objects().update { i => [i.title.set(.None)] }    // and has to keep it
```

A column that can be empty comes back that way, with `.None` for each row that has nothing in it:

```blood
let titles: Vec<str> = Incident.objects().values_list { i => i.title }?
let explained: Vec<Option<std.time.Timestamp>> = Incident.objects().values_list { i => i.explained_at }?
```

**A query can't create a row.** `create` is on the model, so there's no `robin.incidents().create(..)`. In Django, `Incident.objects.filter(..).create(..)` runs and ignores the filter.

**Each step uses up the query it's called on.** To take one query two ways, `.clone()` it first.

**In an `if`,** give the query a name first. Blood doesn't allow a block in a condition:

```blood
let taken = Incident.objects().filter { i => i.slug.eq("boathouse") }.exists()?
if taken { return }
```

## Name a query

A function that returns a query does the job of a custom manager. It can be narrowed further like any other:

```blood
pub fn Incident.explained() -> djugular.hemorm.QuerySet<Incident, Incident.Fields> {
    Incident.objects().filter { i => i.status.eq(.Explained) }
}

pub fn User.incidents(user: User) -> djugular.hemorm.QuerySet<Incident, Incident.Fields> {
    Incident.objects().filter { i => i.reporter.eq(user.key()) }
}
```

`robin.incidents().limit(5).all()?` is how you go from a user to their incidents. Django makes `user.incident_set` for you. Here you write it, with the name you want.

## Follow a foreign key

`get` loads the row on the other side:

```blood
let incident = Incident.objects().get()?
let reporter = incident.reporter.get()?
```

That's one query each time. To load reporters along with the incidents, use `select_related`, and `get` won't need a query:

```blood
let bylines: Vec<str> = []
let incidents = Incident.objects().select_related { i => i.reporter }.all()?
for incident in incidents {
    let reporter = incident.reporter.get()?
    bylines.push("${incident.title} by ${reporter.username}")
}
```

A template can read `{{ incident.reporter.username }}` only if the reporter was loaded this way. Otherwise it's an error, so a page never runs a query for each row by accident.

Use `has` to filter on the other side. This is Django's `reporter__username="robin"`:

```blood
let by_robin = Incident.objects()
    .filter { i => i.reporter.has(User.fields().username.eq("robin")) }
    .all()?
```

## Many to many

```blood
let incident = Incident.objects().get()?
let paddle = Weapon.objects().filter { w => w.name.eq("canoe paddle") }.get()?

incident.weapons.add(paddle)?
let weapons = incident.weapons.all()?
incident.weapons.remove(paddle)?
incident.weapons.set([paddle])?

let paddled = Incident.objects()
    .filter { i => i.weapons.any(Weapon.fields().name.eq("canoe paddle")) }
    .prefetch_related { i => i.weapons }
    .all()?
```

A new row's many-to-many field can't hold anything until the row is saved; `add`, `remove`, `set` and `all` fail until then. `incident.weapons.is_saved()` says whether it can.

## Count and add up

```blood
let most: Option<i64> = Incident.objects().aggregate { i => i.screams.max() }?
let mean: Option<f64> = Incident.objects().aggregate { i => i.screams.avg() }?
```

There's `sum`, `avg`, `min` and `max`. The answer is `.None` when there are no rows.

To count the rows pointing at each row, use `with_count`:

```blood
let jumpiest: Vec<str> = []
for (user, incidents) in User.objects().with_count(Incident.fields().reporter.count())? {
    if incidents > 100 { jumpiest.push(user.username.clone()) }
}
```

## Change many rows

```blood
let changed = Incident.objects().filter { i => i.screams.lt(0) }.update { i => [i.screams.set(0)] }?
let _ = Incident.objects().filter { i => i.id.eq(1) }.update { i => [i.screams.add(1)] }?
let buried = Incident.objects().filter { i => i.status.eq(.Unexplained) }.delete()?
```

`set` takes what the field holds. For an `Option` field, that's `.Some(value)`, or `.None` to empty it:

```blood
let _ = Incident.objects().filter { i => i.id.eq(2) }.update { i => [i.explained_at.set(.None)] }?
```

`delete` fails without a `filter`, an `exclude` or a `limit`. If you do want to empty the table, say `Incident.objects().delete_all()?`.

`add` happens in the database, like Django's `F("screams") + 1`, so two screams at once both count.

## Transactions

```blood
djugular.hemorm.atomic(|| {
    let robin = User.create(.{ username: "robin", email: "robin@example.com" })?
    let _ = Incident.create(.{ title: "Blood in the boathouse", report: "It isn't mine.", reporter: robin.key() })?
})?
```

If anything in the block fails, none of it is saved. To lock rows until the end of the block, use `select_for_update()`.

- **One `atomic` inside another can fail by itself.** If you mean to catch a failed query and carry on, give the query an `atomic` of its own. Without one, PostgreSQL gives up on the whole block, and the outer `atomic` fails with a `DatabaseError` even though you caught it.
- **A transaction belongs to the task that started it.** A task you `fork` inside the block can't see what the block has changed, and what it saves isn't part of it.
- **On SQLite, only one block runs at a time.** [Don't hold up the others](sqlite.md#dont-hold-up-the-others).

## Rules for every query

Everything hemorm does goes through one function, `djugular.hemorm.Db.run`. Put a layer around it, and you have a rule nothing in your code can forget, whether it's reading, counting, changing or deleting. It's [middleware](middleware.md#see-every-request) for rows, and it does the job of Django's signals, of overriding `save()`, and of a custom default manager.

### Hide rows

People keep seeing something in the lake. When they delete a sighting, it stays in the table, and nobody sees it again:

```blood
@derive(djugular.hemorm.Model)
pub struct Sighting {
    id: i64 = 0
    what: str
    buried: bool = false
    @djugular.hemorm.Model(on_delete: .Cascade) reporter: djugular.hemorm.ForeignKey<djugular.auth.User>
}

pub layer Buried(): djugular.hemorm.Db needs { djugular.hemorm.Db } {
    fn run(query: djugular.hemorm.Query) -> djugular.hemorm.Answer fails { djugular.hemorm.Error } {
        if query.everything { return djugular.hemorm.Db.run(query)? }
        let query = query.clone()
        query.only(Sighting.fields().buried.eq(false))
        if query.is_for(Sighting.model()) && query.kind == .Delete {
            query.update_instead([Sighting.fields().buried.set(true)])
        }
        djugular.hemorm.Db.run(query)?
    }
}
```

`only` adds a condition for one model, wherever the query uses it: in a `filter`, inside `has`, or in rows loaded by `select_related`. It leaves other models alone.

To dig them up, ask for `Sighting.objects().everything()`. That does nothing by itself. It sets `query.everything`, and each layer decides whether to care.

Provide it after the database:

```blood
pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        tls.Unaudited
        djugular.Config(settings())
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        Buried()
        djugular.templatelet.Dir("templates")
        visitors.Server
    } {
        djugular.manage()?
    }
}
```

The last one is the outermost, and you always write the parentheses.

### Show people only what's theirs

A layer can ask who's logged in, if you provide it for each visitor instead of in `main`. This one shows them their own rows, and refuses to put somebody else's name on one, new or old:

```blood
pub layer OwnSightings(): djugular.hemorm.Db needs { djugular.hemorm.Db, djugular.Request, djugular.Configuration, djugular.auth.Config } {
    fn run(query: djugular.hemorm.Query) -> djugular.hemorm.Answer fails { djugular.hemorm.Error } {
        if djugular.auth.is_auth_query(query) { return djugular.hemorm.Db.run(query)? }
        let user = djugular.auth.user()? ?? fail djugular.hemorm.Error.Refused { message: "Log in first." }
        if user.is_superuser { return djugular.hemorm.Db.run(query)? }

        for reporter in query.written(Sighting.fields().reporter)? {
            if reporter != user.key() { fail djugular.hemorm.Error.Refused { message: "That isn't your name." } }
        }
        let query = query.clone()
        query.only(Sighting.fields().reporter.eq(user.key()))
        djugular.hemorm.Db.run(query)?
    }
}
```

`only` decides which rows a query can reach, and `written` says what it's about to put in them. A rule about who owns a row needs both: with `only` by itself, people could still add a sighting for somebody else, or give one of theirs away. Letting `Session` and `User` through keeps the app's own login page working before anybody has logged in. `written` gives you each value that an insert or an update puts in a field. For an `Option` field, that's `.None` when it's left empty. For a query that doesn't touch the field, it gives you nothing. It fails for an [`add`](#change-many-rows), because only the database knows what that comes to.

Put it where you [mount the app](views.md#mount-an-app), [as here](morgue.md#limit-who-sees-which-rows), so that it covers only that app. Around the whole site nobody could log in, because the login page has to look for a user first. Around the admin, it's what `get_queryset` does in Django. `Refused` is a 403.

> [!CAUTION]
> A layer doesn't see inside [SQL you write](#write-sql), and doesn't cover an app you mount without it. Adding to a many-to-many field changes neither model, so a rule for one of them doesn't stop it.

### Do something after a save

Run the query, then look at the answer. `created` gives you the rows it added, with their ids:

```blood
pub layer Alarm(): djugular.hemorm.Db needs { djugular.hemorm.Db, djugular.drip.Queue, djugular.telemetry.Telemetry } {
    fn run(query: djugular.hemorm.Query) -> djugular.hemorm.Answer fails { djugular.hemorm.Error } {
        if !query.is_for(Incident.model()) || query.kind != .Insert { return djugular.hemorm.Db.run(query)? }
        djugular.hemorm.atomic(|| {
            let answer = djugular.hemorm.Db.run(query)?
            let filed: Vec<Incident> = answer.created()?
            for incident in filed {
                try { let _ = djugular.drip.enqueue(SoundTheAlarm { incident_id: incident.id })? } catch {
                    _ => fail djugular.hemorm.Error.DatabaseError { message: "couldn't queue the alarm" }
                }
            }
            answer
        })?
    }
}
```

`atomic` saves the incident and queues the alarm, or does neither. Your views don't change, because they still only need `djugular.hemorm.Db`. Only `main` knows what else happens.

`answer.saved()?` also gives you the rows that `save` changed. Neither includes the rows of an [`update`](#change-many-rows), which the database changes without sending back.

**Queue a task,** rather than sending mail from the layer. A save isn't final until the whole transaction is. If that fails later, the row and the task both go, but mail can't be taken back.

A layer's own queries go to the layers inside it, so it never sets itself off.

### Coming from Django's signals

| Django | djugular |
|---|---|
| `pre_save`, or overriding `save()` | [`before_save`](#before-a-row-is-saved) for the row itself. In a layer, `query.new_rows()?` or `query.written(field)?` before you run the query |
| `post_save` with `created=True` | `answer.created()?` in a layer |
| `post_save` | `answer.saved()?` in a layer |
| `pre_delete`, `post_delete` | `djugular.hemorm.matching(query)?` in a layer, before you run the query. Keep the rows if you need them afterwards |
| `m2m_changed` | Nothing yet |
| `transaction.on_commit` | Queue [a task](drip.md) inside the transaction |

Unlike signals, `created` includes the rows of a `bulk_create`.

## Write SQL

```blood
let long: i64 = 10000
let incidents: Vec<Incident> = djugular.hemorm.raw(
    "SELECT * FROM camp_incident WHERE length(report) > ?",
    [djugular.hemorm.value(long)],
)?
```

The answer needs every one of the model's columns. For SQL that doesn't answer with rows, `djugular.hemorm.execute(sql, values)?` says how many it changed. Neither runs a `BEGIN`, a `COMMIT` or a `ROLLBACK`. Use [`atomic`](#transactions).

## Handle errors

Queries fail with a `djugular.hemorm.Error`:

```blood
let incident = try { Incident.objects().filter { i => i.id.eq(1) }.get()? } catch {
    djugular.hemorm.Error.DoesNotExist => return
    e => fail e
}
```

The others are `MultipleObjectsReturned`, from `get`; `IntegrityError`, when a constraint says no; `Refused`, from [a rule of yours](#rules-for-every-query); and `DatabaseError`, for the rest.

## Connect to a database

Any function that queries says `needs { djugular.hemorm.Db }`. Provide it once, in `main`:

| For | Provide |
|---|---|
| A SQLite file | `sql.sqlite.Open("camp.db", readers: 4)`, then `djugular.hemorm.Sql` |
| PostgreSQL | `djugular.hemorm.Postgres("postgres://camp@localhost/camp")` |
| Turso / libSQL over HTTP | `djugular.hemorm.Turso("libsql://...", auth_token)` (needs `http.Client`), then `djugular.hemorm.Sql` |
| Neon serverless Postgres over HTTP | `djugular.hemorm.NeonHttp("postgres://...")` (needs `http.Client`), then `djugular.hemorm.Sql` (single-statement HTTP: interactive `atomic()` fails closed, so migrations, M2M sync, admin saves, and DB-backed `drip` require `Postgres`, SQLite, or `Turso`) |
| An empty database in memory, for tests | `djugular.hemorm.Memory` |

**SQLite** is opened when your program starts, and created if it isn't there. Blood's own `sql` package does that, and `djugular.hemorm.Sql` goes on top. [SQLite in production](sqlite.md) has the options, and [backups](bloodbank.md) are built in.

**PostgreSQL** is connected to the first time something asks for a row. hemorm keeps up to 10 connections and shares them out.

**`djugular.hemorm.Memory`** is SQLite too. It's always noon on 23 December 2026 there, so a test sees the same `auto_now` on every run.

```blood
fn loud_nights() -> u64 needs { djugular.hemorm.Db } fails { djugular.hemorm.Error } {
    Incident.objects().filter { i => i.screams.gte(10) }.count()?
}

test "the first night is quiet" {
    provide { std.sys.Host, djugular.hemorm.Memory } {
        djugular.hemorm.create_tables([User.model(), Weapon.model(), Incident.model()])?
        assert loud_nights()? == 0
    }
}
```

## Look at a model while running

`Incident.model()` describes the model: its name, and each field's name, type, label and options. The type is an enum, `djugular.hemorm.FieldType`, so when you `match` on it, the compiler tells you which ones you forgot. Migrations, forms and [the admin](morgue.md) are built on it, and yours can be too:

```blood
let names = [f.name.clone() for f in Incident.model().fields]
```
