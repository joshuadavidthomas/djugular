# Views

> [!WARNING]
> This describes views as they should be. None of it is built yet.

An app's URLs are a service that derives `djugular.Views`. Its views are a layer that does the work.

```blood
@derive(djugular.Views)
pub service Blog {
    @http.get(path: "/")
    fn index() -> http.Response fails { djugular.Error, hemorm.Error }

    @http.get(path: "/posts/{id}/")
    fn detail(id: i64) -> http.Response fails { djugular.Error, hemorm.Error }
}

@derive(templatelet.Context)
struct IndexPage { posts: djugular.Page<Post>, search: str }

@derive(templatelet.Context)
struct DetailPage { post: Post }

pub layer BlogViews: Blog needs { djugular.Web } {
    fn index() -> http.Response fails { djugular.Error, hemorm.Error } {
        let search = djugular.Request.get("q") ?? ""
        let found = Post.objects().filter { p => p.title.icontains(search) }
        djugular.render("blog/index.html", IndexPage { posts: djugular.paginate(found, 20)?, search })?
    }

    fn detail(id: i64) -> http.Response fails { djugular.Error, hemorm.Error } {
        let post = djugular.get_object_or_404(Post.objects().filter { p => p.id.eq(id) })?
        djugular.render("blog/detail.html", DetailPage { post })?
    }
}
```

`{id}` in a path becomes the argument with that name. Its type is checked, so `/posts/abc/` is a 404.

`needs { djugular.Web }` gives a view the request, the database, templates and settings. A view that also sends mail says `needs { djugular.Web, djugular.mail.Mailer }`.

## Read the request

`djugular.Request` is the request being answered. Any function a view calls can use it.

| Django | djugular |
|---|---|
| `request.method`, `request.path` | `djugular.Request.method()`, `.path()` |
| `request.GET.get("q")` | `djugular.Request.get("q")` |
| `request.GET.getlist("tag")` | `djugular.Request.get_all("tag")` |
| `request.POST` | `djugular.Request.post()`, for [a form](intake.md) |
| `request.FILES["photo"]` | `djugular.Request.file("photo")`, see [uploaded files](files.md) |
| `request.headers["Accept"]` | `djugular.Request.header("Accept")` |
| `request.COOKIES["theme"]` | `djugular.Request.cookie("theme")` |
| `request.user` | [`djugular.auth.user()?`](auth.md) |
| `request.session["cart"]` | [`djugular.session.get("cart")?`](auth.md#sessions) |

The ones that might not be there give you an `Option`.

## Answer it

A view returns an `http.Response`:

```blood
@derive(std.Json)
struct Votes { up: i64, down: i64 }

fn answers(move post: Post) -> Vec<http.Response> needs { djugular.Web } fails { djugular.Error, hemorm.Error } {
    [
        djugular.render("blog/detail.html", DetailPage { post })?
        djugular.redirect("/thanks/")
        djugular.json(Votes { up: 3, down: 1 })
        http.Response.text(200, "Plain text")
        http.Response.status(204).with_header("X-Reason", "nothing to say")
    ]
}
```

`render` also gives the template `user`, `messages`, the CSRF token, and [anything your project adds](middleware.md#give-every-template-a-value).

## Stop early

Fail with a `djugular.Error`, from the view or from anything it calls:

| Error | Answer |
|---|---|
| `.NotFound` | 404 |
| `.PermissionDenied` | 403 |
| `.BadRequest` | 400 |
| `.Answered { response }` | That response, such as a redirect |

```blood
fn published(id: i64) -> Post needs { djugular.Web } fails { djugular.Error, hemorm.Error } {
    let post = djugular.get_object_or_404(Post.objects().filter { p => p.id.eq(id) })?
    if post.published_at is .None { fail djugular.Error.NotFound }
    post
}
```

A `hemorm.Error` that reaches the end of a view is a 500. With `debug` on you get the autopsy, a page with the error and the request that caused it. Otherwise people get your own `500.html`. Add `404.html`, `403.html` and `400.html` for the others.

Your own errors can have answers too:

```blood
pub enum ShopError { SoldOut }

impl djugular.Failure for ShopError {
    fn answer(_e: Self) -> http.Response { http.Response.text(409, "Sold out") }
}
```

A view that lists an error with no answer doesn't compile.

## Link to a view

`Blog.Url` has a function for each view, so a link to a view that isn't there doesn't compile:

```blood
fn after_saving(post: Post) -> http.Response {
    djugular.redirect(Blog.Url { prefix: "/blog" }.detail(post.id))
}
```

`prefix` is where the app is mounted. Leave it out for an app at `/`. In a template, use Django's tag and leave the prefix to djugular:

```html
<a href="{% url "blog:detail" post.id %}">{{ post.title }}</a>
```

## Mount an app

The project's URLs say where each app goes, like `include` in Django:

```blood
@derive(http.Api)
pub service Site {
    @http.mount(path: "/blog")
    fn blog(mut r: http.At<Blog.Routes>) -> http.Response
}

layer Urls: Site needs { djugular.Project } {
    fn blog(mut r: http.At<Blog.Routes>) -> http.Response {
        provide { djugular.Request.Of(djugular.incoming(r)), BlogViews } {
            djugular.finish(Blog.handle(mut r))
        }
    }
}
```

The name of the function, `blog`, is the name `{% url %}` uses.

## Split into pages

`djugular.paginate(posts, 20)?` reads `?page=` and fetches that page. In the template it works as Django's `page_obj` does: loop over it, and use `has_next`, `has_previous`, `number` and `paginator.num_pages`.
