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

- **[hemorm](docs/hemorm.md)**, the ORM: models, typed queries, relations, transactions and database layers, checked when you compile.
- **[bloodline](docs/bloodline.md)**, migrations: change a model, and it writes the migration.
- **[bloodbank](docs/bloodbank.md)**, backups: SQLite copied somewhere safe as it changes, in Litestream's format—with `transfusion` to restore.
- **[templatelet](docs/templatelet.md)**, templates: Jinja, without the Python, plus Django's filters, `{% cache %}` and `{% trans %}`.
- **[intake](docs/intake.md)**, forms and schemas: HTML forms and format-agnostic API validation (`intake.Schema`).
- **[Views](docs/views.md)**, **[middleware](docs/middleware.md)** and **[static files](docs/project.md#static-files)**, on Blood's own HTTP server.
- **[APIs](docs/api.md)**: format-agnostic REST (JSON, MessagePack, CBOR, NDJSON), `@derive(djugular.api.Scopes)` scoped/expiring Personal Access Tokens (`/accounts/tokens/`), OpenAPI 3.1 + Scalar and generated TypeScript clients.
- **[pulse](docs/pulse.md)**, real-time and streaming: typed Server-Sent Events (`Topic<T>`), NDJSON streams and WebSockets (`@derive(djugular.pulse.Socket)`).
- **[React, Vue and Svelte](docs/inertia.md)**, through Inertia and managed Vite: a component where the template was, and no API to write.
- **[Users, sessions, permissions, social login, two-factor auth, and account security](docs/auth.md)**, with login, logout, self-service & passkey-first signup, Conditional UI passkeys on `/accounts/login/` and `/admin/login/`, passwordless magic links & browser-bound 6-digit email OTP, progressive brute-force lockout (`unlock` CLI), indexed active sessions UI, post-commit security alert emails, verified email change, fresh-auth account deletion, `AccountHook`, read-only-default staff impersonation (`ImpersonationLog`, auto exit banner, `real_user()`), self-service scoped Personal Access Tokens (`/accounts/tokens/`), OAuth2/OIDC social login (`GitHub`, `Google`, `GitLab`, `Microsoft`, `Apple`, custom `OIDC`, `SocialHook`, `FakeSocial`), and two-factor auth (TOTP with inline SVG QR, WebAuthn passkeys, recovery codes, `admin_second_step`, `FakeAuthenticator`, and `reset2fa`).
- **[morgue](docs/morgue.md)**, the admin: built from your models, and staff only.
- **[drip](docs/drip.md)**, background tasks and cron schedules: a little at a time, after the response.
- **[vitals](docs/vitals.md)**, a server-side debug toolbar, request profiler and test query budgets: check it while the page is alive.
- **[Environment and secrets](docs/env.md)**: `@derive(djugular.Env)`, Varlock `@env-spec`, `djugular.Secret` and runtime Secret Guard.
- **[Caching](docs/cache.md)**: typed `@derive(djugular.cache.Key)`, atomic `Counters`, `Memory`, `Database`, `RespStore` (Valkey/Redis/Dragonfly), `Memcached`, `CloudflareKv`, `{% cache %}` and HTTP `page()`.
- **[Uploaded files and storage](docs/files.md)**: shared `djugular.storage` (`Local`, `S3`/R2, `Memory`), byte-safe multipart uploads, `@derive(djugular.files.Policy)`, staged cleanup and two-step direct uploads.
- **[capillary](docs/capillary.md)**, email and error reporting (`djugular.Coroner`): transactional SMTP/console/memory delivery with background outbox.
- **[tourniquet](docs/tourniquet.md)**, feature flags: `@derive(djugular.tourniquet.Flags)` unit enums, emergency kill-switch, user/group/staff/percentage rollouts, `morgue` admin, `vitals` notes, CLI, and deterministic `Rules(...)` test layer.
- **[specimens](docs/specimens.md)**, sample rows for tests: deterministic `M.specimen(n)`, local `Tray`, atomic recursive blank-FK creation with cycle detection, `share`/`share_column`, `attach`, and auth user helpers.
- **[ribosome](docs/ribosome.md)**, translation: `@derive(djugular.ribosome.Messages)` compile-time checked message enums, explicit `Locale`, pure-Blood GNU `.po`/`.mo` compiler & plural evaluator, Jinja `{% trans %}`/`_()`, automatic `{% cache %}`/`page()` language isolation, `/i18n/setlang/`, and `makemessages`/`compilemessages` CLI.
- **[Feeds and sitemaps](docs/feeds.md)**: RSS 2.0, Atom 1.0, JSON Feed 1.1, XML sitemaps with `hreflang` alternates and sitemap indexes, and `robots.txt` with deterministic `ETag` and `Last-Modified` headers.

Start with [the docs](docs/README.md), or go straight to [coming from Django](docs/README.md#coming-from-django).

## License

djugular is licensed under the MIT License. See the [LICENSE](./LICENSE) file for more information.

Anything copied or adapted from Django is under Django's BSD 3-Clause License, in [LICENSE-django](./LICENSE-django). bloodbank's file format is adapted from [ltx](https://github.com/superfly/ltx), under [its Apache License 2.0](./src/djugular/bloodbank/LICENSE-ltx). The [test cases](./src/templatelet/cases/README.md) from MiniJinja are under [its Apache License 2.0](./src/templatelet/cases/LICENSE-minijinja).

---

djugular is not associated with the Django Software Foundation.

Django is a registered trademark of the Django Software Foundation.
