![A weary, bespectacled camp counselor peering in from the shadows at the left edge, a bloody machete against their shoulder, blood spraying from their neck to spell djugular](assets/banner.webp)

# djugular

An arteries included web framework written in [Blood](https://blood-lang.org).

> [!WARNING]
> **djugular is an experiment. It's written entirely by agents, and probably won't be maintained. Don't use it in production.**
>
> It's early pre-alpha. Everything in [the docs](docs/README.md) is built, though the [deploy targets](docs/deploy.md#current-limitations) haven't been tried against a live cloud and the Cloudflare Workers one is only scaffolding. Any of it can change, with no backward compatibility.
>
> [Blood](https://github.com/anomalyco/blood) is early pre-alpha too. Its ownership checker has known gaps, and its cryptography and TLS are unaudited.

djugular is a port of [Django](https://www.djangoproject.com). If you know Django, you should feel at home: models, migrations, templates, forms, the admin, and one command to manage them. Don't mind the dripping. Where Python and Blood pull in different directions, djugular goes with Blood.

## Give it to your agent

Paste one line into your agent and let it figure the rest out:

```text
Clone https://github.com/joshuadavidthomas/djugular, read llms.txt and skills/djugular/SKILL.md, and build a djugular app in Blood.
```

Or install the [djugular skill](skills/djugular/SKILL.md) directly:

```sh
npx @sentry/dotagents add joshuadavidthomas/djugular djugular
# or: npx skills add joshuadavidthomas/djugular
```

## A taste

Camp Redwater has a lake, eleven cabins and trouble keeping counselors. Management wants every incident logged.

A model is a struct:

```blood
@derive(djugular.hemorm.Model)
@djugular.hemorm.Model(ordering: "-explained_at", display: "title")
pub struct Incident {
    id: i64 = 0
    @djugular.hemorm.Model(max_length: 200) title: str
    report: str
    explained_at: Option<std.time.Timestamp> = .None
    @djugular.hemorm.Model(on_delete: .Cascade) reporter: djugular.hemorm.ForeignKey<djugular.auth.User>
}
```

A few lines put it in the admin:

```blood
pub fn incident_admin() -> djugular.morgue.ModelAdmin {
    let i = Incident.fields()
    djugular.morgue.ModelAdmin {
        model: Incident.model()
        list_display: [i.title.name(), i.reporter.name(), i.explained_at.name()]
        search_fields: [i.title.name(), i.report.name()]
    }
}
```

`djugular.morgue.Registered([incident_admin()])` in `main` puts it there.

URLs are a service, and views are what it does. These only show incidents that have been explained. Officially, there are no others:

```blood
@derive(djugular.Views)
pub service Incidents {
    @http.get(path: "/")
    fn index() -> http.Response fails { djugular.Error, djugular.hemorm.Error }

    @http.get(path: "/incidents/{id}/")
    fn incident_detail(id: i64) -> http.Response fails { djugular.Error, djugular.hemorm.Error }
}

@derive(djugular.templatelet.Context)
struct Index { incidents: Vec<Incident> }

@derive(djugular.templatelet.Context)
struct IncidentDetail { incident: Incident }

pub layer IncidentViews: Incidents needs { djugular.Web } {
    fn index() -> http.Response fails { djugular.Error, djugular.hemorm.Error } {
        let incidents = Incident.objects()
            .filter { i => i.explained_at.is_not_null() }
            .select_related { i => i.reporter }
            .limit(10)
            .all()?
        djugular.render("camp/index.html", Index { incidents })?
    }

    fn incident_detail(id: i64) -> http.Response fails { djugular.Error, djugular.hemorm.Error } {
        let incident = djugular.get_object_or_404(
            Incident.objects()
                .filter { i => i.id.eq(id).and(i.explained_at.is_not_null()) }
                .select_related { i => i.reporter },
        )?
        djugular.render("camp/incident_detail.html", IncidentDetail { incident })?
    }
}
```

Templates are [Jinja](https://jinja.palletsprojects.com/en/stable/templates/), with the filters you'd miss from Django:

```html
{% extends "base.html" %}

{% block content %}
  <h1>{{ incident.title }}</h1>
  <p>Reported by {{ incident.reporter.username }}. Explained {{ incident.explained_at|date("j F Y") }}.</p>
  {{ incident.report|linebreaks }}
{% endblock %}
```

The commands are Django's:

```sh
blood run -- makemigrations
blood run -- migrate
blood run -- createsuperuser
blood run -- runserver
```

[The tutorial](docs/tutorial.md) builds the rest of the incident log: the project around it, logging in, and filing and editing reports.

## Try it

[examples/camp](examples/camp) is a small Camp Redwater you can run: models, migrations, queries, templates, forms, views, logins, mail, the admin, error tracking and a WebSocket. You need [Blood](https://blood-lang.org) 0.0.21. From the top of this repository:

```sh
blood run examples/camp -- migrate && \
  blood run examples/camp -- createsuperuser && \
  blood run examples/camp -- runserver
```

Then open <http://127.0.0.1:8000/camp/>, and log in to file an incident. Don't use a password you use anywhere else: nobody has audited the code that hashes it.

## What got out of hand

Somebody built an experimental, agent-first programming language and called it Blood. Naturally, the next step was to port Django and the best parts of its ecosystem into it, to see whether a strict, effect-typed language can make a full-stack web framework that agents don't trip over.

It's a strange way to spend a week in 2026: steering agents through something far more ambitious than you'd ever type out by hand, delighted when it works, mildly horrified when it misses the room, and quietly wondering whether this is the future of software or a pile of cognitive debt you won't be able to read when the bubble bursts. Either way, the engineering is played straight.

Instead of `settings.py` strings and signals firing behind your back, everything is a Blood layer wired in `main`. Swap SQLite for Postgres, SMTP for an in-memory mailbox, or S3 for local disk in one place; forget to provide something a view needs and the program doesn't compile. Queries, relations, forms, API schemas, feature flags, cache keys and translations are checked at build time, and an unloaded relation in a template fails loudly instead of firing a query per row.

Somewhere along the way the joke acquired a full stack: a staff-only admin ([morgue](docs/morgue.md)), continuous Litestream-format SQLite backups ([bloodbank](docs/bloodbank.md), restored with `transfusion`), background jobs ([drip](docs/drip.md)), email ([capillary](docs/capillary.md)), feature flags ([tourniquet](docs/tourniquet.md)), a query profiler ([vitals](docs/vitals.md)), error tracking ([coroner](docs/coroner.md)), translation ([ribosome](docs/ribosome.md)), [passkeys](docs/mfa.md) and [social auth](docs/social.md), [Inertia with Vite](docs/inertia.md), [OpenAPI and generated TypeScript clients](docs/api.md), [Server-Sent Events and WebSockets](docs/pulse.md), and a [deploy CLI](docs/deploy.md) (experimental: its eight targets generate configs but haven't been verified in live cloud deployments yet). `runserver` is a single native binary.

Read [the docs](docs/README.md) for the full inventory, or start at [coming from Django](docs/README.md#coming-from-django).

## License

djugular is licensed under the MIT License. See the [LICENSE](./LICENSE) file for more information.

Anything copied or adapted from Django is under Django's BSD 3-Clause License, in [LICENSE-django](./LICENSE-django). bloodbank's file format is adapted from [ltx](https://github.com/superfly/ltx), under [its Apache License 2.0](./src/djugular.bloodbank/LICENSE-ltx). The [test cases](./src/djugular.templatelet/cases/README.md) from MiniJinja are under [its Apache License 2.0](./src/djugular.templatelet/cases/LICENSE-minijinja).

---

djugular is not associated with the Django Software Foundation.

Django is a registered trademark of the Django Software Foundation.
