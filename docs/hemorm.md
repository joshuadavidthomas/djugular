# Models and queries

> [!WARNING]
> This describes hemorm as it should be. None of it is built yet.

hemorm is the ORM. A struct is a table, a query is built a step at a time, and the compiler checks both.

## Define a model

```blood
@derive(Eq, Show, hemorm.Choices)
pub enum Status { Draft, Published }

@derive(hemorm.Model)
pub struct Tag {
    id: i64 = 0
    @hemorm.Model(max_length: 50, unique: true) name: str
}

@derive(hemorm.Model)
@hemorm.Model(ordering: "-published_at", display: "title")
pub struct Post {
    id: i64 = 0
    @hemorm.Model(max_length: 200) title: str
    @hemorm.Model(max_length: 200, unique: true, kind: .Slug) slug: str = ""
    body: str = ""
    status: Status = .Draft
    votes: i64 = 0
    published_at: Option<std.time.Timestamp> = .None
    tags: hemorm.ManyToMany<Tag> = hemorm.many()
    @hemorm.Model(on_delete: .Cascade) author: hemorm.ForeignKey<User>
}
```

`id` is the primary key, and `0` means the row isn't saved yet. The table is named after the app and the model, so `Post` in `blog` is `blog_post`. A field with a default can be left out when you make one.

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
| `ordering` | The order when a query doesn't say, such as `"-published_at"` |
| `display` | The field that stands for the row in the admin and in menus. This is `__str__` |
| `table` | The table's name |
| `unique_together` | Fields that are unique as a set, such as `"author,slug"` |
| `plural` | The model's name for more than one |

A name that isn't one of the model's fields doesn't compile.

## Create, change and delete

```blood
let ada = User.objects().create(User { username: "ada", email: "ada@example.com" })?
let post = Post.objects().create(Post { title: "Hello", author: ada.key() })?

post.title = "Hello, Blood"
post.save()?

post.delete()?
```

`create` gives you the saved row, with its `id`. `ada.key()` is a foreign key to Ada. If you only have an id, use `hemorm.key(id)`.

Saving doesn't check `max_length` and the like. As in Django, that's the job of [a form](intake.md).

```blood
let tags = Tag.objects().bulk_create([Tag { name: "blood" }, Tag { name: "web" }])?
let (tag, created) = Tag.objects()
    .filter { t => t.name.eq("orm") }
    .get_or_create(Tag { name: "orm" })?
```

## Query

`Post.objects()` is every post. Narrow it down with a block that gets the model's fields:

```blood
let popular = Post.objects()
    .filter { p => p.status.eq(.Published) }
    .filter { p => p.title.icontains("blood").or(p.votes.gte(10)) }
    .exclude { p => p.published_at.is_null() }
    .order_by { p => [p.votes.desc(), p.title.asc()] }
    .limit(10)
    .all()?
```

Nothing runs until you ask for a result:

| To get | Call |
|---|---|
| Every row | `all()?` |
| The first or last row, if there is one | `first()?`, `last()?` |
| Exactly one row | `get()?` |
| One column | `values_list { p => p.title }?` |
| How many | `count()?` |
| Whether there are any | `exists()?` |

**Conditions** are methods on a field, named after Django's lookups: `eq`, `gt`, `gte`, `lt`, `lte`, `in_list`, `contains`, `icontains`, `startswith`, `is_null` and `is_not_null`. Combine them with `and`, `or` and `not`. On an `Option<T>` field they take a plain `T`.

A field knows its model and its type. These don't compile:

```text
Post.objects().filter { p => p.titel.eq("Hello") }   // no such field
Post.objects().filter { p => p.votes.eq("ten") }     // votes is a number
```

**In an `if`,** give the query a name first. Blood doesn't allow a block in a condition:

```blood
let taken = Post.objects().filter { p => p.slug.eq("hello") }.exists()?
if taken { return }
```

## Name a query

A function that returns a query does the job of a custom manager. It can be narrowed further like any other:

```blood
pub fn Post.published() -> hemorm.QuerySet<Post, Post.Fields> {
    Post.objects().filter { p => p.status.eq(.Published) }
}

pub fn User.posts(user: User) -> hemorm.QuerySet<Post, Post.Fields> {
    Post.objects().filter { p => p.author.eq(user.key()) }
}
```

`ada.posts().limit(5).all()?` is how you go from a user to their posts. Django makes `user.post_set` for you. Here you write it, with the name you want.

## Follow a foreign key

`get` loads the row on the other side:

```blood
let post = Post.objects().get()?
let author = post.author.get()?
```

That's one query each time. To load authors along with the posts, use `select_related`, and `get` won't need a query:

```blood
let bylines: Vec<str> = []
let posts = Post.objects().select_related { p => p.author }.all()?
for post in posts {
    let author = post.author.get()?
    bylines.push("${post.title} by ${author.username}")
}
```

A template can read `{{ post.author.username }}` only if the author was loaded this way. Otherwise it's an error, so a page never runs a query for each row by accident.

Use `has` to filter on the other side. This is Django's `author__username="ada"`:

```blood
let by_ada = Post.objects()
    .filter { p => p.author.has(User.fields().username.eq("ada")) }
    .all()?
```

## Many to many

```blood
let post = Post.objects().get()?
let blood = Tag.objects().filter { t => t.name.eq("blood") }.get()?

post.tags.add(blood)?
let tags = post.tags.all()?
post.tags.remove(blood)?
post.tags.set([blood])?

let tagged = Post.objects()
    .filter { p => p.tags.any(Tag.fields().name.eq("blood")) }
    .prefetch_related { p => p.tags }
    .all()?
```

## Count and add up

```blood
let most: Option<i64> = Post.objects().aggregate { p => p.votes.max() }?
let mean: Option<f64> = Post.objects().aggregate { p => p.votes.avg() }?
```

There's `sum`, `avg`, `min` and `max`. The answer is `.None` when there are no rows.

To count the rows pointing at each row, use `with_count`:

```blood
let busiest: Vec<str> = []
for (user, posts) in User.objects().with_count(Post.fields().author.count())? {
    if posts > 100 { busiest.push(user.username.clone()) }
}
```

## Change many rows

```blood
let changed = Post.objects().filter { p => p.votes.lt(0) }.update { p => [p.votes.set(0)] }?
let _ = Post.objects().filter { p => p.id.eq(1) }.update { p => [p.votes.add(1)] }?
let gone = Post.objects().filter { p => p.status.eq(.Draft) }.delete()?
```

`add` happens in the database, like Django's `F("votes") + 1`, so two requests at once both count.

## Transactions

```blood
hemorm.atomic(|| {
    let ada = User.objects().create(User { username: "ada", email: "ada@example.com" })?
    let _ = Post.objects().create(Post { title: "Hello", author: ada.key() })?
})?
```

If anything in the block fails, none of it is saved. To lock rows until the end of the block, use `select_for_update()`.

## Write SQL

```blood
let long: i64 = 1000
let posts: Vec<Post> = hemorm.raw(
    "SELECT * FROM blog_post WHERE length(body) > ?",
    [hemorm.value(long)],
)?
```

## Handle errors

Queries fail with a `hemorm.Error`:

```blood
let post = try { Post.objects().filter { p => p.id.eq(1) }.get()? } catch {
    hemorm.Error.DoesNotExist => return
    e => fail e
}
```

The others are `MultipleObjectsReturned`, from `get`; `IntegrityError`, when a constraint says no; and `DatabaseError`, for the rest.

## Connect to a database

Any function that queries says `needs { hemorm.Db }`. Provide it once, in `main`:

| Provide | For |
|---|---|
| `hemorm.Sqlite("blog.db")` | A SQLite file |
| `hemorm.Postgres("postgres://localhost/blog")` | PostgreSQL |
| `hemorm.Memory` | An empty SQLite database in memory, for tests |

```blood
fn popular_count() -> u64 needs { hemorm.Db } fails { hemorm.Error } {
    Post.objects().filter { p => p.votes.gte(10) }.count()?
}

test "nothing is popular at first" {
    provide { hemorm.Memory } {
        hemorm.create_tables([User.model(), Tag.model(), Post.model()])?
        assert popular_count()? == 0
    }
}
```

## Look at a model while running

`Post.model()` describes the model: its name, and each field's name, type, label and options. Migrations, forms and [the admin](admin.md) are built on it, and yours can be too:

```blood
let names = [f.name.clone() for f in Post.model().fields]
```
