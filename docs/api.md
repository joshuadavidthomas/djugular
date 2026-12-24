# JSON APIs

> [!WARNING]
> JSON APIs aren't built yet. This page describes the plan.

Some of the people asking about Camp Redwater are programs. A view for them takes a struct and gives one back, and djugular does the JSON.

## Write one

It's the same as [any other view](views.md), with structs where the responses were:

```blood
/// What the camp says about an incident.
@derive(std.Json)
pub struct IncidentOut { id: i64, title: str, screams: i64 }

/// What somebody may report.
@derive(std.Json, intake.Data)
pub struct IncidentIn {
    @intake.Data(min_length: 1, max_length: 200) title: str
    report: str = ""
    @intake.Data(min: 0) screams: i64 = 0
}

@derive(djugular.Views)
pub service IncidentApi {
    @http.get(path: "/incidents/")
    fn list() -> djugular.api.Listing<IncidentOut> fails { djugular.Error, hemorm.Error }

    @http.get(path: "/incidents/{id}/")
    fn detail(id: i64) -> IncidentOut fails { djugular.Error, hemorm.Error }

    @http.post(path: "/incidents/", status: 201)
    @http.body(data)
    fn report(data: IncidentIn) -> IncidentOut fails { djugular.Error, hemorm.Error }
}

fn shown(incident: Incident) -> IncidentOut {
    IncidentOut { id: incident.id, title: incident.title.clone(), screams: incident.screams }
}

pub layer IncidentApiViews: IncidentApi needs { djugular.Web } {
    fn list() -> djugular.api.Listing<IncidentOut> fails { djugular.Error, hemorm.Error } {
        let page = djugular.paginate(Incident.objects().order_by { i => [i.id.desc()] }, 50)?
        djugular.api.listing(page, { i => shown(i) })
    }

    fn detail(id: i64) -> IncidentOut fails { djugular.Error, hemorm.Error } {
        shown(djugular.get_object_or_404(Incident.objects().filter { i => i.id.eq(id) })?)
    }

    fn report(data: IncidentIn) -> IncidentOut fails { djugular.Error, hemorm.Error } {
        let user = djugular.api.login_required()?
        shown(Incident.objects().create(Incident { title: data.title.clone(), report: data.report.clone(), screams: data.screams, reporter: user.key() })?)
    }
}
```

[Mount it](views.md#mount-an-app) at a path of its own, such as `/api`.

There's no way to ask for every field, coming or going. When you add `killer` to `Incident`, nobody can see it until you put it in `IncidentOut`.

## Check what comes in

`intake.Data` takes the same options as [a form's fields](intake.md#define-a-form): `min_length`, `max_length`, `min`, `max` and `kind`. A field can also be another struct that derives it, or a `Vec` of them.

By the time a view runs, the data is right. When it isn't, the answer is a 422 with everything that's wrong and where:

```json
{
  "errors": [
    {"field": "title", "message": "This field is required."},
    {"field": "witnesses.2.name", "message": "Ensure this value has at most 100 characters (it has 113)."}
  ]
}
```

It works away from views too, for a webhook, a file or another site's answer:

```blood
fn read_report(text: str) -> Option<IncidentIn> needs { std.sys.Stdio } {
    match intake.read_json<IncidentIn>(text) {
        .Right { data } => .Some(data)
        .Wrong { errors } => {
            for e in errors { std.sys.Stdio.eprintln("${e.field}: ${e.message}") }
            .None
        }
    }
}
```

## When it fails

Fail with a `djugular.Error`, [as in any view](views.md#stop-early). Because this one gives back data, so does its error:

```json
{"detail": "Not Found"}
```

With `debug` on, `detail` says what happened. An address that no view has is still a page.

## Say who is asking

`djugular.api.login_required()?` gives you the user, or answers 401. It takes either of these:

| From | How |
|---|---|
| Your own pages | The session they already have. Changes need [a CSRF token](middleware.md#csrf) |
| Another program | A token, in an `Authorization: Bearer` header. No CSRF token |

Make a token for a user:

```blood
fn new_token(user: djugular.auth.User) -> str needs { djugular.Web } fails { hemorm.Error } {
    djugular.api.create_token(user, "the canoe tracker")?
}
```

That's the only time you see it. The database keeps a hash, and the admin can take a token away.

[Permissions](auth.md#permissions) work as they do anywhere else.

## Let other sites in

A browser won't let another site's scripts read your answers unless you say so. See [CORS](middleware.md#let-other-sites-in).

## Describe it

`/openapi.json` is an OpenAPI document of every view that takes or gives a struct, with its fields, their rules and its errors. Add `djugular.api.app()` to `apps` to have it. With `debug` on, `/docs/` shows it as a page where you can try each one.

## Test it

A service that derives `djugular.Views` has a client with a function for each view:

```blood
fn first_title() -> str needs { http.Call } fails { http.ClientError } {
    let camp = IncidentApi.Client { base: "http://localhost:8000/api" }
    camp.detail(1)?.title.clone()
}
```

In a test, provide `http.Call.Loopback` and it calls your views without a network. Another Blood program can use the same client for the real thing.
