# Models and queries

> [!WARNING]
> This describes hemorm as it should be. None of it is built yet.

hemorm is the ORM. A struct is a table, a query is built a step at a time, and the compiler checks both.

## Define a model

```blood
@derive(Eq, Show, hemorm.Choices)
pub enum Status { Unexplained, Explained }

@derive(hemorm.Model)
pub struct Weapon {
    id: i64 = 0
    @hemorm.Model(max_length: 50, unique: true) name: str
}

@derive(hemorm.Model)
@hemorm.Model(ordering: "-explained_at", display: "title")
pub struct Incident {
    id: i64 = 0
    @hemorm.Model(max_length: 200) title: str
    @hemorm.Model(max_length: 200, unique: true, kind: .Slug) slug: str = ""
    report: str = ""
    status: Status = .Unexplained
    screams: i64 = 0
    explained_at: Option<std.time.Timestamp> = .None
    weapons: hemorm.ManyToMany<Weapon> = hemorm.many()
    @hemorm.Model(on_delete: .Cascade) reporter: hemorm.ForeignKey<User>
}
```

`id` is the primary key, and `0` means the row isn't saved yet. The table is named after the app and the model, so `Incident` in `camp` is `camp_incident`. A field with a default can be left out when you make one.

When you add or change a model, [make a migration](bloodline.md).

### Field types

| Type | Column |
|---|---|
| `str` | Text, or `varchar` with `max_length` |
| `i64`, `i32`, `i16` | Integer |
| `f64` | Floating point |
| `bool` | Boolean |
| `std.time.Timestamp` | Date and time |
| An enum that derives `hemorm.Choices` | The name, as text. This is Django's `choices` |
| `hemorm.ForeignKey<T>` | The other row's `id` |
| `hemorm.ManyToMany<T>` | A table of its own |
| `Option<T>` | Any of the others, allowing `NULL` |

For one-to-one, use a `ForeignKey` with `unique: true`.

### Field options

| Option | What it does |
|---|---|
| `max_length`, `unique`, `index`, `column` | As in Django. `column` is `db_column` |
| `on_delete` | Required on a `ForeignKey`: `.Cascade`, `.Protect`, `.Restrict`, `.SetNull` or `.DoNothing` |
| `kind` | `.Email`, `.Url`, `.Slug`, `.Image` or `.File`. Forms and the admin check the value and pick an input |
| `auto_now`, `auto_now_add` | Set the time on every save, or on the first |
| `label`, `help_text`, `blank`, `editable` | For forms and the admin. `label` is Django's `verbose_name` |

### Model options

These go above the struct, and do the job of Django's `class Meta`:

| Option | What it does |
|---|---|
| `ordering` | The order when a query doesn't say, such as `"-explained_at"` |
| `display` | The field that stands for the row in the admin and in menus. This is `__str__` |
| `table` | The table's name |
| `unique_together` | Fields that are unique as a set, such as `"reporter,slug"` |
| `plural` | The model's name for more than one |

A name that isn't one of the model's fields doesn't compile.

## Create, change and delete

```blood
let robin = User.objects().create(User { username: "robin", email: "robin@example.com" })?
let incident = Incident.objects().create(Incident { title: "Blood in the boathouse", report: "It isn't mine.", reporter: robin.key() })?

incident.title = "More blood in the boathouse"
incident.save()?

incident.delete()?
```

`create` gives you the saved row, with its `id`. `robin.key()` is a foreign key to Robin. If you only have an id, use `hemorm.key(id)`.

Saving doesn't check `max_length` and the like. As in Django, that's the job of [a form](intake.md).

```blood
let weapons = Weapon.objects().bulk_create([Weapon { name: "machete" }, Weapon { name: "canoe paddle" }])?
let (weapon, created) = Weapon.objects()
    .filter { w => w.name.eq("rope") }
    .get_or_create(Weapon { name: "rope" })?
```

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

Nothing runs until you ask for a result:

| To get | Call |
|---|---|
| Every row | `all()?` |
| The first or last row, if there is one | `first()?`, `last()?` |
| Exactly one row | `get()?` |
| One column | `values_list { i => i.title }?` |
| How many | `count()?` |
| Whether there are any | `exists()?` |

**Conditions** are methods on a field, named after Django's lookups: `eq`, `gt`, `gte`, `lt`, `lte`, `in_list`, `contains`, `icontains`, `startswith`, `is_null` and `is_not_null`. Combine them with `and`, `or` and `not`. On an `Option<T>` field they take a plain `T`.

A field knows its model and its type. These don't compile:

```text
Incident.objects().filter { i => i.titel.eq("Blood") }    // no such field
Incident.objects().filter { i => i.screams.eq("ten") }    // screams is a number
```

**In an `if`,** give the query a name first. Blood doesn't allow a block in a condition:

```blood
let taken = Incident.objects().filter { i => i.slug.eq("boathouse") }.exists()?
if taken { return }
```

## Name a query

A function that returns a query does the job of a custom manager. It can be narrowed further like any other:

```blood
pub fn Incident.explained() -> hemorm.QuerySet<Incident, Incident.Fields> {
    Incident.objects().filter { i => i.status.eq(.Explained) }
}

pub fn User.incidents(user: User) -> hemorm.QuerySet<Incident, Incident.Fields> {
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

`add` happens in the database, like Django's `F("screams") + 1`, so two screams at once both count.

## Transactions

```blood
hemorm.atomic(|| {
    let robin = User.objects().create(User { username: "robin", email: "robin@example.com" })?
    let _ = Incident.objects().create(Incident { title: "Blood in the boathouse", report: "It isn't mine.", reporter: robin.key() })?
})?
```

If anything in the block fails, none of it is saved. To lock rows until the end of the block, use `select_for_update()`.

## Write SQL

```blood
let long: i64 = 10000
let incidents: Vec<Incident> = hemorm.raw(
    "SELECT * FROM camp_incident WHERE length(report) > ?",
    [hemorm.value(long)],
)?
```

## Handle errors

Queries fail with a `hemorm.Error`:

```blood
let incident = try { Incident.objects().filter { i => i.id.eq(1) }.get()? } catch {
    hemorm.Error.DoesNotExist => return
    e => fail e
}
```

The others are `MultipleObjectsReturned`, from `get`; `IntegrityError`, when a constraint says no; and `DatabaseError`, for the rest.

## Connect to a database

Any function that queries says `needs { hemorm.Db }`. Provide it once, in `main`:

| Provide | For |
|---|---|
| `hemorm.Sqlite("camp.db")` | A SQLite file |
| `hemorm.Postgres("postgres://localhost/camp")` | PostgreSQL |
| `hemorm.Memory` | An empty SQLite database in memory, for tests |

```blood
fn loud_nights() -> u64 needs { hemorm.Db } fails { hemorm.Error } {
    Incident.objects().filter { i => i.screams.gte(10) }.count()?
}

test "the first night is quiet" {
    provide { hemorm.Memory } {
        hemorm.create_tables([User.model(), Weapon.model(), Incident.model()])?
        assert loud_nights()? == 0
    }
}
```

## Look at a model while running

`Incident.model()` describes the model: its name, and each field's name, type, label and options. Migrations, forms and [the admin](morgue.md) are built on it, and yours can be too:

```blood
let names = [f.name.clone() for f in Incident.model().fields]
```
