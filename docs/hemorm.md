# hemorm

> [!WARNING]
> This describes hemorm as it should be. None of it is built yet.

hemorm is the ORM. A struct is a table, a query is built a step at a time, and the compiler checks both.

## Define a model

```blood
@derive(hemorm.Model)
pub struct User {
    id: i64 = 0
    name: str
    @hemorm.Model(unique: true) email: str
}

@derive(hemorm.Model)
pub struct Post {
    id: i64 = 0
    @hemorm.Model(max_length: 200) title: str
    body: str = ""
    votes: i64 = 0
    published_at: Option<std.time.Timestamp> = .None
    @hemorm.Model(on_delete: .Cascade) author: hemorm.ForeignKey<User>
}
```

`id` is the primary key, and `0` means the row isn't saved yet. The table is named after the app and the model, so `Post` in `blog` is `blog_post`.

| Field type | Column |
|---|---|
| `str` | Text, or `varchar` with `max_length` |
| `i64`, `i32`, `i16` | Integer |
| `f64` | Floating point |
| `bool` | Boolean |
| `std.time.Timestamp` | Date and time |
| `hemorm.ForeignKey<T>` | The other row's `id`. `on_delete` is required, as in Django |
| `Option<T>` | Any of these, allowing `NULL` |

Options go in `@hemorm.Model(..)` on the field: `max_length`, `unique`, `index`, `column` and `on_delete`.

When you add or change a model, [make a migration](bloodline.md).

## Create, change and delete

```blood
let ada = User.objects().create(User { name: "Ada", email: "ada@example.com" })?
let post = Post.objects().create(Post { title: "Hello", author: hemorm.key(ada.id) })?

post.title = "Hello, Blood"
post.save()?

post.delete()?
```

`create` gives you the saved row, with its `id`.

## Query

`Post.objects()` is every post. `Post.f()` is the model's fields, for saying which ones you want:

```blood
let p = Post.f()
let popular = Post.objects()
    .filter(p.published_at.is_not_null())
    .filter(p.title.icontains("blood").or(p.votes.gte(10)))
    .exclude(p.votes.lt(0))
    .order_by(p.votes.desc())
    .limit(10)
    .all()?
```

Nothing runs until you ask for a result:

| To get | Call |
|---|---|
| Every row | `all()?` |
| The first row, if there is one | `first()?` |
| Exactly one row | `get()?` |
| How many | `count()?` |
| Whether there are any | `exists()?` |

Conditions are methods on a field, named after Django's lookups: `eq`, `gt`, `gte`, `lt`, `lte`, `in_list`, `contains`, `icontains`, `startswith`, `is_null`, `is_not_null`. Combine them with `and`, `or` and `not`. On an `Option<T>` field they take a plain `T`.

A field knows its model and its type. These don't compile:

```text
Post.objects().filter(User.f().name.eq("Ada"))   // a User's field, in a query for Posts
Post.objects().filter(Post.f().votes.eq("ten"))  // votes is a number
```

## Follow a foreign key

`get` loads the row on the other side:

```blood
let post = Post.objects().get()?
let author = post.author.get()?
```

That's one query each time. To load authors along with the posts, use `select_related`, and `get` won't need a query:

```blood
let bylines: Vec<str> = []
let posts = Post.objects().select_related(Post.f().author).all()?
for post in posts {
    let author = post.author.get()?
    bylines.push("${post.title} by ${author.name}")
}
```

Use `has` to filter on the other side. This is Django's `author__name="Ada"`:

```blood
let by_ada = Post.objects().filter(Post.f().author.has(User.f().name.eq("Ada"))).all()?
```

To go the other way, from a user to their posts, filter by the key:

```blood
let ada = User.objects().filter(User.f().name.eq("Ada")).get()?
let hers = Post.objects().filter(Post.f().author.eq(hemorm.key(ada.id))).all()?
```

## Change many rows

```blood
let p = Post.f()
let changed = Post.objects().filter(p.votes.lt(0)).update([p.votes.set(0)])?
let _ = Post.objects().filter(p.id.eq(1)).update([p.votes.add(1)])?
```

`add` happens in the database, like Django's `F("votes") + 1`, so two requests at once both count.

## Transactions

```blood
hemorm.atomic(|| {
    let ada = User.objects().create(User { name: "Ada", email: "ada@example.com" })?
    let _ = Post.objects().create(Post { title: "Hello", author: hemorm.key(ada.id) })?
})?
```

If anything in the block fails, none of it is saved.

## Handle errors

Queries fail with a `hemorm.Error`:

```blood
let post = try { Post.objects().filter(Post.f().id.eq(1)).get()? } catch {
    hemorm.Error.DoesNotExist => return
    e => fail e
}
```

The others are `MultipleObjectsReturned`, from `get`; `IntegrityError`, when a constraint says no; and `DatabaseError`, for the rest. A view that lets one through answers with a 500.

## Connect to a database

Any function that queries says `needs { hemorm.Db }`. Provide it once, in `main`:

| Provide | For |
|---|---|
| `hemorm.Sqlite("blog.db")` | A SQLite file |
| `hemorm.Postgres("postgres://localhost/blog")` | PostgreSQL |
| `hemorm.Memory` | An empty SQLite database in memory, for tests |

```blood
fn popular_count() -> u64 needs { hemorm.Db } fails { hemorm.Error } {
    Post.objects().filter(Post.f().votes.gte(10)).count()?
}

test "nothing is popular at first" {
    provide { hemorm.Memory } {
        hemorm.create_tables([User.model(), Post.model()])?
        assert popular_count()? == 0
    }
}
```
