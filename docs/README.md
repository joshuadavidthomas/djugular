# djugular docs

> [!WARNING]
> djugular is [an experiment](../README.md), and early pre-alpha. Everything documented here is built, and any of it can change without backward compatibility.

New here? Start with [the tutorial](tutorial.md), and bring a flashlight. The examples on the other pages come from the same summer camp.

**The basics**

- [Project](project.md): settings, apps, commands and static files
- [Deployment](deploy.md): platform plugins, health checks, single-binary supervision, Lambda and Cloudflare Workers
- [Environment and secrets](env.md): typed `.env` files, Varlock schemas and the runtime leak guard
- [Models and queries](hemorm.md), with hemorm
- [Migrations](bloodline.md), with bloodline
- [SQLite in production](sqlite.md)
- [Backups](bloodbank.md), with bloodbank
- [Views](views.md): URLs, requests and responses
- [APIs](api.md): JSON, MessagePack, CBOR, OpenAPI and TypeScript clients
- [Real-time and streaming](pulse.md), with pulse: SSE, NDJSON streams and WebSockets
- [Templates](templatelet.md), in Jinja, with templatelet
- [UI components](ui.md), with `djugular.ui`
- [React, Vue and Svelte pages](inertia.md), with Inertia
- [Forms](intake.md), with intake
- [Testing](testing.md), and [sample rows](specimens.md), with specimens
- [Debug toolbar](vitals.md), with vitals
- [Error tracking](coroner.md), with coroner

**People and security**

- [Middleware](middleware.md), with CSRF and security headers
- [Users, sessions and permissions](auth.md)
- [Log in with another site](social.md), with auth.social
- [Two-factor auth and passkeys](mfa.md), with auth.mfa
- [The admin](morgue.md), with morgue

**When you need them**

- [Email](capillary.md), with capillary
- [Caching](cache.md)
- [Background tasks](drip.md), with drip
- [Feature flags](tourniquet.md), with tourniquet
- [Uploaded files](files.md)
- [Translation](ribosome.md), with ribosome
- [Feeds and sitemaps](feeds.md)

## Coming from Django

Most of what you know carries over. This is what looks different, and why.

| Django | djugular | Why |
|---|---|---|
| `class Incident(models.Model)` | `@derive(djugular.hemorm.Model) struct Incident` | Blood has structs, not classes. |
| `class Meta` | `@djugular.hemorm.Model(..)` above the struct | |
| `Incident.objects.filter(title__icontains="x")` | `Incident.objects().filter { i => i.title.icontains("x") }` | Field names and types are checked when you compile. |
| An abstract model, or a mixin | A struct that you [include](hemorm.md#share-fields-between-models) | Blood has no inheritance. |
| Overriding `save()` | [`before_save`](hemorm.md#before-a-row-is-saved) on the model | It can tidy a row or refuse it, and nothing else. |
| A default manager, or signals | A [layer around the database](hemorm.md#rules-for-every-query) | One place that sees every query, and `main` lists them all. |
| `F("screams") + 1` | `i.screams.add(1)` | Blood has no operator overloading. |
| `incident.reporter.name` runs a query | `incident.reporter.get()?.name` | Blood functions say when they use the database. Nothing queries behind your back. |
| `urlpatterns` and view functions | A service that derives `djugular.Views`, and a layer with the views | A Blood list can't hold functions that use the database. |
| `if request.method == "POST"` | A view for `GET` and another for `POST`, on the same path | Each route has one method. |
| `def view(request, id)` | `djugular.Request.get("page")`, from anywhere a view calls | A view says `needs { djugular.Web }` instead of taking `request`. |
| `request.user` | `djugular.auth.user()?` | It can query, so it's a call. |
| `@login_required` | `djugular.auth.login_required()?` | Blood has no decorators. |
| `render(request, "incident.html", {"incident": incident})` | `djugular.render("incident.html", IncidentDetail { incident })?` | Blood can't look up a field by name while running, so a template's context is a struct. |
| `{% url "camp:detail" incident.id %}`, `{% load %}`, `{{ block.super }}` | `{{ url("camp:detail", incident.id) }}`, nothing to load, `{{ super() }}` | [Templates are Jinja](templatelet.md#coming-from-djangos-templates), which has functions, so it needs fewer tags. |
| [dj-inertiajs](https://github.com/joshuadavidthomas/dj-inertiajs)'s `render(request, "Incidents/Show", {..})` | `djugular.inertia.render(ShowIncident { .. })?` | The props are a struct, so TypeScript can know them too. |
| Its `Prop(load, defer=True)` | `defer: true` on the field, and `.load(\|\| { .. })` in the view | Blood can't keep a function in a struct. Options that don't go together don't compile. |
| `class IncidentForm(ModelForm)` | `@derive(djugular.intake.Form) struct IncidentForm` | |
| `form.is_valid()` and `form.cleaned_data["title"]` | `match form.clean()` and `data.title` | You can't read the data without checking the form. |
| `admin.site.register(Incident, IncidentAdmin)` | A `djugular.morgue.ModelAdmin` in the list `main` gives `djugular.morgue.Registered(..)` | The project says what the admin shows, in one place. |
| `settings.py` | A function that returns `djugular.Settings` | |
| `DATABASES`, `EMAIL_BACKEND`, `CACHES` | `provide { djugular.hemorm.Postgres(..), djugular.capillary.Sender(..) }` | In a test, provide something else. |
| `python manage.py migrate` | `blood run -- migrate` | Your program is its own `manage.py`. |
| Exceptions | `fails { djugular.hemorm.Error }`, and `?` to pass one on | A function's failures are part of its signature. |

## Not included

- **Signals.** Put [a layer around the database](hemorm.md#coming-from-djangos-signals) instead. You can tell from `main` that it's there.
- **Class-based views.** Blood has no inheritance. Write a function and call it from each view that needs it.
- **`RunPython` in migrations.** See [changing data](bloodline.md#change-data).
- **MySQL and Oracle.** Blood has no driver for either.
- **GeoDjango, `flatpages`, `redirects`, `sites`, `contenttypes` and `admindocs`.**
