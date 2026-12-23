# Packages

Django packages that nearly everybody installs, and so should come with djugular. Josh asked for [the list](sources/2026-12-23-josh-packages.md) and agreed to [what comes first](sources/2026-12-23-josh-packages-picked.md). The rest is an agent's proposals. Usage figures are from [two surveys and PyPI](raw/2026-12-23-django-package-use.md).

## How Plain got there

Josh's example is [Plain](https://plainframework.com). Its author first wrote packages around Django, then a set of them called Forge, and forked Django in 2023 when the changes went too deep for a package. Forge's work carried over, along with code from whitenoise and pytest-django. Plain now has [31 packages of its own](raw/2026-12-23-plain-framework.md#first-party-packages), including an API layer, jobs, a debug toolbar, social login, feature flags and htmx.

djugular can't take the same route. These packages are Python, so there's no code to vendor: each has to be written again in Blood. What carries over is the decision about what belongs in the box, plus each package's API, its docs and, where they fit, [its test cases](testing-against-django.md).

## Already covered

By something in djugular's docs, or by Blood:

| Package | Here |
|---|---|
| django-debug-toolbar, django-silk | [vitals](parts/vitals.md) |
| factory_boy, model-bakery | [specimens](parts/specimens.md) |
| Celery, django-tasks, for queueing | [drip](../docs/drip.md), though not [on a schedule](#first) |
| django-redis | [`djugular.cache.Redis`](../docs/cache.md) |
| dj-database-url, django-environ | `hemorm.Postgres(url)` and [`djugular.env`](../docs/project.md) |
| django-template-partials | `{% partialdef %}`, one of [Django's own tags](parts/templatelet.md) since 6.0 |
| pytest-django | `blood test`, with [`djugular.testing`](../docs/testing.md) |
| django-stubs | The compiler |

## First

Things most sites need, that djugular has no answer for. Josh [agreed to these](sources/2026-12-23-josh-packages-picked.md) and added serialization. The reasons and the sizes are the agent's:

| What | Packages | Why | What it takes |
|---|---|---|---|
| **JSON APIs** | djangorestframework, django-ninja, drf-spectacular, django-filter | The favorite package in both surveys. 73% build APIs with REST framework and 17% with Ninja | The biggest of these. Closer to Ninja: a struct for what comes in and one for what goes out, like [intake](parts/intake.md). Blood's `http` can write an OpenAPI document of the routes, but [not of what goes in and out](raw/2026-12-23-serialization-probe.md#blood-0019) |
| **Serialization and checking** | pydantic, and REST framework's serializers | Josh's addition. JSON APIs stand on it, and settings, webhooks and other services' answers need it too | Medium. [More below](#serialization-and-checking) |
| **CORS** | django-cors-headers | First, at 52%, when people were asked what belongs in Django | Small. A few settings, and Blood's `http` does the rest |
| **Serving static files** | whitenoise | 28% wanted it in Django, and 31% use it in production | Small to medium. The docs send people to nginx or a CDN, which is odd for a program that's otherwise one file |
| **Social login, email confirmation and two-factor** | django-allauth, django-otp | Second favorite in 2026 | Large, and it adds to [cryptography nobody has audited](blood.md#before-relying-on-it) |
| **Cloud storage** | django-storages | 32% serve static files from cloud storage and a CDN | Medium. `djugular.files.S3(..)` next to `Dir`. Blood has no S3 client |
| **Tasks on a schedule** | django-celery-beat | Most sites end up with something to run every night, and drip only runs what a view queues | Small, on top of drip. Blood has a `schedule` package |
| **htmx** | django-htmx | From 5% to 34% of people in five years | Small: `djugular.Request.htmx()`, and rendering one partial of a template |

CORS, schedules and htmx are small, and none of them has to wait for the others. JSON APIs matter most, and need serialization first.

### Serialization and checking

Blood does the first half: `@derive(std.Json)` turns a struct into JSON and back, and checks the types. Three things are missing next to pydantic ([both compared](raw/2026-12-23-serialization-probe.md)):

- **Rules on a field,** such as a length, a range or an email address.
- **Every error at once, each with its place.** Blood stops at the first, and calls it `number` where `bed.number` was wrong. An API has to tell people everything that's wrong with what they sent.
- **A schema,** so the OpenAPI document can say what a body looks like.

intake's docs already have the first two for forms: `max_length`, `kind: .Email`, and errors by field. An agent proposes one set of rules under both, so a length means the same in a form and in an API, and only the way in differs: a posted form or JSON. On the way out, a struct lists the fields to show, as a form's struct lists the ones to fill in. A new field on a model is then never published by accident.

Django's own serializers are something else. They move rows between databases, for `dumpdata` and `loaddata`, and Django's docs say not to use them for an API.

## Maybe later

Common, but not something everybody needs:

- **For the admin:** django-import-export, django-simple-history, django-unfold (a new look) and django-hijack (log in as somebody else).
- **For models:** django-taggit, django-model-utils and django-guardian (permissions on one row).
- **For running a site:** django-health-check, django-axes and django-ratelimit (slow down guessing), django-anymail (mail services' APIs) and django-waffle (feature flags).
- **For forms:** django-crispy-forms and django-widget-tweaks.
- **WebSockets:** channels. Blood's `http` has them.
- **django-extensions:** 38% wanted it in Django, but it's a bag of commands, and the best known, `shell_plus`, needs a prompt Blood doesn't have. Go through it for the ones that still make sense, such as `show_urls`.

## Left out

- **Wagtail and other content management systems.** They're built with a framework and aren't part of one.
- **Anything that fixes Python,** such as type stubs.

## Licenses

Every package named under "First" is BSD, MIT or [in the public domain](raw/2026-12-23-django-package-use.md#licenses), pydantic included. A port that copies text, templates or test cases has to keep the package's copyright notice, as [LICENSE-django](../LICENSE-django) does for Django.

## Open

- **In what order,** and whether the first version has any of them.
- **Where the checking lives:** in intake, with APIs using it, or in a part of its own that intake uses too. Proposed: a part of its own, because reading JSON shouldn't bring in forms and their HTML.
- **In the box, or beside it:** part of djugular, or packages of their own that djugular's makers keep up, as Plain does.
- **Names:** JSON APIs are big enough for one, and so is the checking if it's a part of its own. [The test](what-djugular-is.md#open) is whether it describes the job.
- **CSP isn't a package any more.** Django 6.0 has it built in, and [the middleware docs](../docs/middleware.md#security-headers) don't mention it. That's a gap in the port itself.
