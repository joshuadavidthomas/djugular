![A weary, bespectacled camp counselor peering in from the shadows at the left edge, a bloody machete against their shoulder, blood spraying from their neck to spell djugular](assets/banner.webp)

# djugular

An arteries included web framework written in [Blood](https://blood-lang.org).

> [!WARNING]
> **djugular is an experiment. It's written entirely by agents, and probably won't be maintained. Don't use it in production.**
>
> It's early pre-alpha. Everything in [What's included](#whats-included) is built, and any of it can change, with no backward compatibility.
>
> [Blood](https://github.com/anomalyco/blood) is early pre-alpha too. Its ownership checker has known gaps, and its cryptography and TLS are unaudited.

djugular is a port of [Django](https://www.djangoproject.com). If you know Django, you should feel at home: models, migrations, templates, forms, the admin, and one command to manage them. Don't mind the dripping. Where Python and Blood pull in different directions, djugular goes with Blood.

## A taste

Camp Redwater has a lake, eleven cabins and trouble keeping counselors. Management wants every incident logged.

A model is a struct:

```blood
@derive(hemorm.Model)
@hemorm.Model(ordering: "-explained_at", display: "title")
pub struct Incident {
    id: i64 = 0
    @hemorm.Model(max_length: 200) title: str
    report: str
    explained_at: Option<std.time.Timestamp> = .None
    @hemorm.Model(on_delete: .Cascade) reporter: hemorm.ForeignKey<djugular.auth.User>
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

URLs are a service, and views are what it does. These only show incidents that have been explained. Officially, there are no others:

```blood
@derive(djugular.Views)
pub service Incidents {
    @http.get(path: "/")
    fn index() -> http.Response fails { djugular.Error, hemorm.Error }

    @http.get(path: "/incidents/{id}/")
    fn incident_detail(id: i64) -> http.Response fails { djugular.Error, hemorm.Error }
}

@derive(templatelet.Context)
struct Index { incidents: Vec<Incident> }

@derive(templatelet.Context)
struct IncidentDetail { incident: Incident }

pub layer IncidentViews: Incidents needs { djugular.Web } {
    fn index() -> http.Response fails { djugular.Error, hemorm.Error } {
        let incidents = Incident.objects()
            .filter { i => i.explained_at.is_not_null() }
            .select_related { i => i.reporter }
            .limit(10)
            .all()?
        djugular.render("camp/index.html", Index { incidents })?
    }

    fn incident_detail(id: i64) -> http.Response fails { djugular.Error, hemorm.Error } {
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

[src/camp](src/camp) is a small Camp Redwater that uses only what's built: models, migrations, queries, templates, forms, views, logins, mail and the admin. You need [Blood](https://blood-lang.org) 0.0.21. From the top of this repository:

```sh
blood run src/camp -- migrate
blood run src/camp -- createsuperuser
blood run src/camp -- runserver
```

Then open <http://127.0.0.1:8000/camp/>, and log in to file an incident. Don't use a password you use anywhere else: nobody has audited the code that hashes it.

## What's included

- **[hemorm](docs/hemorm.md)**, the ORM: models, typed queries, relations and database layers, checked when you compile.
- **[bloodline](docs/bloodline.md)**, migrations: change a model, and it writes the migration.
- **[bloodbank](docs/bloodbank.md)**, backups: SQLite copied somewhere safe as it changes, in Litestream's format, with `transfusion` to bring it back.
- **[templatelet](docs/templatelet.md)**, templates: Jinja, without the Python, plus Django's filters.
- **[intake](docs/intake.md)**, forms and schemas: HTML forms and typed API input checking.
- **[Views](docs/views.md)**, **[middleware](docs/middleware.md)** and **[static files](docs/project.md#static-files)**, on Blood's own HTTP server.
- **[APIs](docs/api.md)**: JSON, MessagePack, CBOR and NDJSON, with OpenAPI docs, scoped access tokens and a generated TypeScript client.
- **[pulse](docs/pulse.md)**, real-time and streaming: typed Server-Sent Events, NDJSON streams and WebSockets.
- **[React, Vue and Svelte](docs/inertia.md)**, through Inertia and Vite: a component where the template was, and no API to write.
- **[Users, sessions and permissions](docs/auth.md)**: logins, passkeys, social sign-in, two-factor auth, magic links, lockout and staff impersonation.
- **[morgue](docs/morgue.md)**, the admin: built from your models, and staff only.
- **[drip](docs/drip.md)**, background tasks and schedules: a little at a time, after the response.
- **[vitals](docs/vitals.md)**, a debug toolbar and profiler: check it while the page is alive.
- **[Environment and secrets](docs/env.md)**: typed `.env` files, Varlock schemas, and a guard that stops secrets from leaving in a response.
- **[Caching](docs/cache.md)**: typed cache keys, tag invalidation, fragment and page caching, over memory, SQLite, Valkey/Redis, Memcached or Cloudflare KV.
- **[Uploaded files and storage](docs/files.md)**: upload policies checked by magic bytes, local or S3/R2 storage, and signed downloads.
- **[capillary](docs/capillary.md)**, email and error reporting: outbound mail with a database outbox, and `Coroner` when a page goes wrong.
- **[tourniquet](docs/tourniquet.md)**, feature flags: cut off a broken feature in an emergency, or roll it out a cabin at a time.
- **[specimens](docs/specimens.md)**, sample rows for tests: repeatable records that fill in their own parent rows.
- **[ribosome](docs/ribosome.md)**, translation: typed message enums, GNU `.po` and `.mo` catalogs, and `{% trans %}` in templates.
- **[Feeds and sitemaps](docs/feeds.md)**: RSS, Atom, JSON Feed, XML sitemaps and `robots.txt`.
- **[Deployment](docs/deploy.md)**: a plugin-based deploy CLI, health checks, single-binary supervision, AWS Lambda and Cloudflare Workers.

Start with [the docs](docs/README.md), or go straight to [coming from Django](docs/README.md#coming-from-django).

## License

djugular is licensed under the MIT License. See the [LICENSE](./LICENSE) file for more information.

Anything copied or adapted from Django is under Django's BSD 3-Clause License, in [LICENSE-django](./LICENSE-django). bloodbank's file format is adapted from [ltx](https://github.com/superfly/ltx), under [its Apache License 2.0](./src/djugular/bloodbank/LICENSE-ltx). The [test cases](./src/templatelet/cases/README.md) from MiniJinja are under [its Apache License 2.0](./src/templatelet/cases/LICENSE-minijinja).

---

djugular is not associated with the Django Software Foundation.

Django is a registered trademark of the Django Software Foundation.
