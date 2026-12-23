# Caching

> [!WARNING]
> This describes caching as it should be. None of it is built yet.

Keep the answer to something slow:

```blood
fn post_count() -> u64 needs { hemorm.Db, djugular.cache.Cache } fails { djugular.Error, hemorm.Error } {
    djugular.cache.get_or_set("post_count", 300, || { Post.objects().count()? })?
}
```

The block runs only when there's nothing in the cache, and the answer is kept for 300 seconds. You can keep anything that derives `std.Json`.

There's also `get`, `set` and `delete`:

```blood
fn forget() needs { djugular.cache.Cache } fails { djugular.Error } {
    djugular.cache.set("greeting", "Hello", 60)?
    let found: Option<str> = djugular.cache.get("greeting")?
    if found is .Some(_) { djugular.cache.delete("greeting")? }
}
```

In a template, keep part of a page with Django's tag:

```html
{% load cache %}
{% cache 300 sidebar user.id %} ... {% endcache %}
```

## Say where to keep it

| Provide | Kept in |
|---|---|
| `djugular.cache.Memory` | This program, until it stops |
| `djugular.cache.Database` | Your database |
| `djugular.cache.Redis("redis://localhost")` | Redis, shared by every copy of your program |
