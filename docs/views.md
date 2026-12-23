# Views

> [!WARNING]
> Views, the request, templates, errors and links work. What needs a [database](hemorm.md), such as `get_object_or_404` and `paginate`, isn't built, and neither are logins, sessions, uploads and Inertia. Until they are, leave out `hemorm.Error`, as [the example site](../src/camp/views.blood) does.

An app's URLs are a service that derives `djugular.Views`. Its views are a layer that does the work.

```blood
@derive(djugular.Views)
pub service Incidents {
    @http.get(path: "/")
    fn index() -> http.Response fails { djugular.Error, hemorm.Error }

    @http.get(path: "/incidents/{id}/")
    fn detail(id: i64) -> http.Response fails { djugular.Error, hemorm.Error }
}

@derive(templatelet.Context)
struct IndexPage { incidents: djugular.Page<Incident>, search: str }

@derive(templatelet.Context)
struct DetailPage { incident: Incident }

pub layer IncidentViews: Incidents needs { djugular.Web } {
    fn index() -> http.Response fails { djugular.Error, hemorm.Error } {
        let search = djugular.Request.get("q") ?? ""
        let found = Incident.objects().filter { i => i.title.icontains(search) }
        djugular.render("camp/index.html", IndexPage { incidents: djugular.paginate(found, 20)?, search })?
    }

    fn detail(id: i64) -> http.Response fails { djugular.Error, hemorm.Error } {
        let incident = djugular.get_object_or_404(Incident.objects().filter { i => i.id.eq(id) })?
        djugular.render("camp/detail.html", DetailPage { incident })?
    }
}
```

`{id}` in a path becomes the argument with that name. Its type is checked, so `/incidents/abc/` is a 404.

`needs { djugular.Web }` gives a view the request, the database, templates and settings. A view that also sends mail says `needs { djugular.Web, djugular.mail.Mailer }`.

## Read the request

`djugular.Request` is the request being answered. Any function a view calls can use it.

| Django | djugular |
|---|---|
| `request.method`, `request.path` | `djugular.Request.method()`, `.path()` |
| `request.GET.get("q")` | `djugular.Request.get("q")` |
| `request.GET.getlist("weapon")` | `djugular.Request.get_all("weapon")` |
| `request.POST` | `djugular.Request.post()`, for [a form](intake.md) |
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

fn answers(move incident: Incident) -> Vec<http.Response> needs { djugular.Web } fails { djugular.Error, hemorm.Error } {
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
fn explained(id: i64) -> Incident needs { djugular.Web } fails { djugular.Error, hemorm.Error } {
    let incident = djugular.get_object_or_404(Incident.objects().filter { i => i.id.eq(id) })?
    if incident.explained_at is .None { fail djugular.Error.NotFound }
    incident
}
```

A `hemorm.Error` that reaches the end of a view is a 500. With `debug` on you get the autopsy, a page with the error, the request that caused it, and [what the page did before it died](vitals.md#read-it). Otherwise people get your own `500.html`. Add `404.html`, `403.html` and `400.html` for the others.

Your own errors can have answers too:

```blood
pub enum CampError { LakeClosed }

impl djugular.Failure for CampError {
    fn answer(_e: Self) -> http.Response { http.Response.text(409, "The lake is closed. They're still dragging it.") }
}
```

A view that lists an error with no answer doesn't compile.

## Link to a view

`Incidents.Url` has a function for each view, so a link to a view that isn't there doesn't compile:

```blood
fn after_saving(incident: Incident) -> http.Response {
    djugular.redirect(Incidents.Url { prefix: "/camp" }.detail(incident.id))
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
    fn camp(mut r: http.At<Incidents.Routes>) -> http.Response
}

layer Urls: Site needs { djugular.Project } {
    fn camp(mut r: http.At<Incidents.Routes>) -> http.Response {
        provide { djugular.Request.Of(djugular.incoming(r)), IncidentViews } {
            djugular.finish(Incidents.handle(mut r))
        }
    }
}
```

The name of the function, `camp`, is the name `url` uses.

## Split into pages

`djugular.paginate(incidents, 20)?` reads `?page=` and fetches that page. In the template it works as Django's `page_obj` does: loop over it, and use `has_next`, `has_previous`, `number` and `paginator.num_pages`.

## Answer htmx

[htmx](https://htmx.org) asks for a piece of a page instead of the whole thing. Any `{% block %}` can be that piece:

```html
{% block noticeboard %}
<ul>{% for incident in incidents %}<li>{{ incident.title }}</li>{% endfor %}</ul>
{% endblock %}
```

Answer with only that block by adding `#` and its name:

```blood
fn noticeboard(page: IndexPage) -> http.Response needs { djugular.Web } fails { djugular.Error, hemorm.Error } {
    let template = if djugular.Request.htmx() is .Some(_) { "camp/index.html#noticeboard" } else { "camp/index.html" }
    djugular.render(template, page)?
}
```

`djugular.Request.htmx()` also says what htmx sent: `target`, `trigger`, `current_url` and `boosted`. djugular adds `Vary: HX-Request` to every page, so a cache keeps the two apart.
