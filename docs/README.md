# djugular docs

> [!WARNING]
> These docs describe djugular as it should be. None of it is built yet.

New here? Start with [the tutorial](tutorial.md).

**The basics**

- [Project](project.md): settings, apps, commands, static files and deployment
- [Models and queries](hemorm.md), with hemorm
- [Migrations](bloodline.md), with bloodline
- [Views](views.md): URLs, requests and responses
- [Templates](templatelet.md), with templatelet
- [Forms](intake.md), with intake
- [Testing](testing.md)

**People and security**

- [Middleware](middleware.md), with CSRF and security headers
- [Users, sessions and permissions](auth.md)
- [The admin](admin.md)

**When you need them**

- [Email](email.md)
- [Caching](cache.md)
- [Background tasks](tasks.md)
- [Uploaded files](files.md)
- [Translation](i18n.md)
- [Feeds and sitemaps](feeds.md)

## Coming from Django

Most of what you know carries over. This is what looks different, and why.

| Django | djugular | Why |
|---|---|---|
| `class Post(models.Model)` | `@derive(hemorm.Model) struct Post` | Blood has structs, not classes. |
| `class Meta` | `@hemorm.Model(..)` above the struct | |
| `Post.objects.filter(title__icontains="x")` | `Post.objects().filter { p => p.title.icontains("x") }` | Field names and types are checked when you compile. |
| `F("votes") + 1` | `p.votes.add(1)` | Blood has no operator overloading. |
| `post.author.name` runs a query | `post.author.get()?.name` | Blood functions say when they use the database. Nothing queries behind your back. |
| `urlpatterns` and view functions | A service that derives `djugular.Views`, and a layer with the views | A Blood list can't hold functions that use the database. |
| `if request.method == "POST"` | A view for `GET` and another for `POST`, on the same path | Each route has one method. |
| `def view(request, id)` | `djugular.Request.get("page")`, from anywhere a view calls | A view says `needs { djugular.Web }` instead of taking `request`. |
| `request.user` | `djugular.auth.user()?` | It can query, so it's a call. |
| `@login_required` | `djugular.auth.login_required()?` | Blood has no decorators. |
| `render(request, "post.html", {"post": post})` | `djugular.render("post.html", PostDetail { post })?` | Blood can't look up a field by name while running, so a template's context is a struct. |
| `class PostForm(ModelForm)` | `@derive(intake.Form) struct PostForm` | |
| `form.is_valid()` and `form.cleaned_data["title"]` | `match form.clean()` and `data.title` | You can't read the data without checking the form. |
| `admin.site.register(Post, PostAdmin)` | A `djugular.admin.ModelAdmin` in the app's `admin` list | |
| `settings.py` | A function that returns `djugular.Settings` | |
| `DATABASES`, `EMAIL_BACKEND`, `CACHES` | `provide { hemorm.Sqlite(..), djugular.mail.Smtp(..) }` | In a test, provide something else. |
| `python manage.py migrate` | `blood run -- migrate` | Your program is its own `manage.py`. |
| Exceptions | `fails { hemorm.Error }`, and `?` to pass one on | A function's failures are part of its signature. |

## Not included

- **Signals.** Blood can't keep a list of functions that use the database. Call the function yourself where you save the row, or [queue a task](tasks.md).
- **Class-based views.** Blood has no inheritance. Write a function and call it from each view that needs it.
- **`RunPython` in migrations.** See [changing data](bloodline.md#change-data).
- **MySQL and Oracle.** Blood has no driver for either.
- **GeoDjango, `flatpages`, `redirects`, `sites`, `contenttypes` and `admindocs`.**
