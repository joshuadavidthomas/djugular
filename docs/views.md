# Views

An app's URLs are a service that derives `djugular.Views`. Its views are a layer that does the work.

```blood
@derive(djugular.Views)
pub service Incidents {
    @http.get(path: "/")
    fn index() -> http.Response fails { djugular.Error, djugular.hemorm.Error }

    @http.get(path: "/incidents/{id}/")
    fn detail(id: i64) -> http.Response fails { djugular.Error, djugular.hemorm.Error }
}

@derive(djugular.templatelet.Context)
struct IndexPage { incidents: djugular.Page<Incident>, search: str }

@derive(djugular.templatelet.Context)
struct DetailPage { incident: Incident }

pub layer IncidentViews: Incidents needs { djugular.Web } {
    fn index() -> http.Response fails { djugular.Error, djugular.hemorm.Error } {
        let search = djugular.Request.get("q") ?? ""
        let found = Incident.objects().filter { i => i.title.icontains(search) }
        djugular.render("camp/index.html", IndexPage { incidents: djugular.paginate(found, 20)?, search })?
    }

    fn detail(id: i64) -> http.Response fails { djugular.Error, djugular.hemorm.Error } {
        let incident = djugular.get_object_or_404(Incident.objects().filter { i => i.id.eq(id) })?
        djugular.render("camp/detail.html", DetailPage { incident })?
    }
}
```

`{id}` in a path becomes the argument with that name. Its type is checked, so `/incidents/abc/` is a 404.

`needs { djugular.Web }` gives a view the request, the database, templates and settings. A view that also sends mail says `needs { djugular.Web, djugular.capillary.Mailer }`.

## Read the request

`djugular.Request` is the request being answered. Any function a view calls can use it.

| Django | djugular |
|---|---|
| `request.method`, `request.path` | `djugular.Request.method()`, `.path()` |
| `request.GET.get("q")` | `djugular.Request.get("q")` |
| `request.GET.getlist("weapon")` | `djugular.Request.get_all("weapon")` |
| `request.POST` | `djugular.Request.post()`, for [a form](intake.md) |
| `request.POST.get("title")` | `djugular.Request.post_value("title")` |
| `request.POST.getlist("weapon")` | `djugular.Request.post_all("weapon")` |
| `request.FILES["photo"]` | `djugular.Request.file("photo")`, see [uploaded files](files.md) |
| `request.headers["Accept"]` | `djugular.Request.header("Accept")` |
| `request.COOKIES["theme"]` | `djugular.Request.cookie("theme")` |
| `request.user` | [`djugular.auth.user()?`](auth.md) |
| `request.session["bag"]` | [`djugular.session.get("bag")?`](auth.md#sessions) |

The ones that might not be there give you an `Option`.

## Answer it

A view returns an `http.Response`:

```blood
@derive(std.Json)
struct HeadCount { expected: i64, found: i64 }

fn answers(move incident: Incident) -> Vec<http.Response> needs { djugular.Web } fails { djugular.Error, djugular.hemorm.Error } {
    [
        djugular.render("camp/detail.html", DetailPage { incident })?
        djugular.redirect("/run/")
        djugular.json(HeadCount { expected: 12, found: 11 })
        http.Response.text(200, "Stay in your cabin.")
        http.Response.status(204).with_header("X-Reason", "nobody left to answer")
    ]
}
```

For React, Vue or Svelte, `djugular.inertia.render` answers with [a component](inertia.md) instead of a template.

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
fn explained(id: i64) -> Incident needs { djugular.Web } fails { djugular.Error, djugular.hemorm.Error } {
    let incident = djugular.get_object_or_404(Incident.objects().filter { i => i.id.eq(id) })?
    if incident.explained_at is .None { fail djugular.Error.NotFound }
    incident
}
```

An address with something of the wrong type in it is a 404 too.

A view that gives back [data](api.md) fails with RFC 9457 Problem Details (in JSON or the negotiated format), and every other view with a page. If your view makes its own response, djugular leaves it alone, whatever its status.

A `djugular.hemorm.Error` that reaches the end of a view is a 500. With `debug` on you get the autopsy, a page with the error, the request that caused it, and [what the page did before it died](vitals.md#read-it). Otherwise people get your own `500.html`. Add `404.html`, `403.html` and `400.html` for the others.

Why a page was a 500 is also printed in the terminal, or wherever your server keeps what a program prints, whether `debug` is on or not. To send it somewhere else too, see [Hear about errors](capillary.md#hear-about-errors).

Your own errors can have answers too:

```blood
pub enum CampError { LakeClosed }

impl djugular.Failure for CampError {
    fn answer(_e: Self) -> http.Response { http.Response.text(409, "The lake is closed. They're still dragging it.") }
}
```

A view that lists an error with no answer doesn't compile.

## Link to a view

`Incidents.Http.Url` has a function for each view, so a link to a view that isn't there doesn't compile:

```blood
fn after_saving(incident: Incident) -> http.Response {
    djugular.redirect(Incidents.Http.Url { prefix: "/camp" }.detail(incident.id))
}
```

`prefix` is where the app is mounted. Leave it out for an app at `/`. In a template, use `url` and leave the prefix to djugular:

```html
<a href="{{ url("camp:detail", incident.id) }}">{{ incident.title }}</a>
```

## Mount an app

The project's URLs say where each app goes, like `include` in Django:

```blood
@derive(djugular.Views)
pub service Site {
    @http.mount(path: "/camp")
    fn camp(mut r: http.At<Incidents.Http.Routes>) -> http.Response
}

layer Urls: Site needs { djugular.Web } {
    fn camp(mut r: http.At<Incidents.Http.Routes>) -> http.Response { provide { IncidentViews } { Incidents.Http.handle(mut r) } }
}
```

The name of the function, `camp`, is the name `url` uses. What you `provide` there is only for that app, such as [a rule about its rows](hemorm.md#show-people-only-whats-theirs). Code you write there runs around that app's views, and no others:

```blood
layer CounselorsOnly: Site needs { djugular.Web, djugular.auth.Config } {
    fn camp(mut r: http.At<Incidents.Http.Routes>) -> http.Response {
        if djugular.auth.turned_away() is .Some(answer) { return answer }
        provide { IncidentViews } { Incidents.Http.handle(mut r) }
    }
}
```

Then write the function that answers your visitors. This one only passes them on to your URLs:

```blood
@derive(djugular.Serve)
fn visitors(mut req: http.Request) -> http.Response needs { djugular.Web } {
    provide { Urls, Site.Http.App } { http.App.handle(mut req) }
}
```

`Site.Http.urls()` goes in your [settings](project.md#settings), and `visitors.Server` in [`main`](project.md). Code that should run around every view goes in `visitors`: see [middleware](middleware.md).

## Split into pages

`djugular.paginate(incidents, 20)?` reads `?page=` and fetches that page. In the template it works as Django's `page_obj` does: loop over it, and use `has_next`, `has_previous`, `number` and `paginator.num_pages`. If the query has a `limit`, the pages end there.

## Do two things at once

If a page needs several slow things that don't depend on each other, do them in `all`:

```blood
@derive(djugular.Views)
pub service Coroner {
    @http.get(path: "/")
    fn index() -> http.Response fails { djugular.Error, djugular.hemorm.Error }
}

fn how_many(status: Status) -> u64 needs { djugular.hemorm.Db } fails { djugular.hemorm.Error } {
    Incident.objects().filter { i => i.status.eq(status) }.count()?
}

layer ReportViews: Coroner needs { djugular.Web, djugular.Workers } {
    fn index() -> http.Response fails { djugular.Error, djugular.hemorm.Error } {
        let (open, closed) = all { how_many(.Unexplained)?, how_many(.Explained)? }
        http.Response.ok("$open unexplained, $closed explained away")
    }
}
```

It carries on when both are done. `all` is [Blood's own](https://blood-lang.org), and so are `scope` and `fork`, for when you don't know how many there'll be. A view that uses them needs `djugular.Workers`, and so do your `Urls` and `visitors`.

Each one has the same request and the same user, but isn't part of the view's [transaction](hemorm.md#transactions). If one fails, so does the view.

## Answer htmx

[htmx](https://htmx.org) asks for a piece of a page instead of the whole thing. Any `{% block %}` can be that piece:

```html
{% block noticeboard %}
<ul>{% for incident in incidents %}<li>{{ incident.title }}</li>{% endfor %}</ul>
{% endblock %}
```

Answer with only that block by adding `#` and its name:

```blood
fn noticeboard(page: IndexPage) -> http.Response needs { djugular.Web } fails { djugular.Error, djugular.hemorm.Error } {
    let template = if djugular.Request.htmx() is .Some(_) { "camp/index.html#noticeboard" } else { "camp/index.html" }
    djugular.render(template, page)?
}
```

`djugular.Request.htmx()` also says what htmx sent: `target`, `trigger`, `current_url` and `boosted`. djugular adds `Vary: HX-Request` once you ask, so a cache keeps the two apart.
