# djugular docs

> [!WARNING]
> These docs describe djugular as it should be. None of it is built yet.

- [templatelet](templatelet.md): templates
- [hemorm](hemorm.md): models and queries
- [bloodline](bloodline.md): migrations

For a whole app on one page, see the [README](../README.md#a-small-blog).

## Coming from Django

Most of what you know carries over. This is what looks different, and why.

| Django | djugular | Why |
|---|---|---|
| `class Post(models.Model)` | `@derive(hemorm.Model) struct Post` | Blood has structs, not classes. |
| `Post.objects.filter(title__icontains="x")` | `Post.objects().filter(Post.f().title.icontains("x"))` | Field names are checked when you compile, so a typo or a wrong type never reaches the database. |
| `post.author.name` runs a query | `post.author.get()?.name` | Blood functions say when they use the database. Nothing queries behind your back. |
| `F("votes") + 1` | `Post.f().votes.add(1)` | Blood has no operator overloading. |
| `render(request, "post.html", {"post": post})` | `djugular.render("post.html", PostDetail { .. })` | Blood can't look up a field by name at runtime, so a template's context is a struct that derives `templatelet.Context`. |
| `urlpatterns = [path(..), ..]` | A service that derives `http.Api` | A Blood list can't hold functions that use the database. |
| `settings.DATABASES`, `TEMPLATES` | `provide { hemorm.Sqlite(..), templatelet.Dir(..) }` | In a test, provide something else. There are no global settings to override. |
| `INSTALLED_APPS` | `djugular.manage([blog.app()])` | An app lists its own models and migrations. |
| `python manage.py migrate` | `blood run -- migrate` | Your program is its own `manage.py`. |
| Exceptions | `fails { hemorm.Error }`, and `?` to pass one on | A function's failures are part of its signature. |
