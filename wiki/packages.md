# Packages

Django packages that nearly everybody installs, and so should come with djugular. Josh asked for [the list](sources/2026-12-23-josh-packages.md) agreed to [what comes first](sources/2026-12-23-josh-packages-picked.md), and then asked for [more ambition](sources/2026-12-23-josh-be-ambitious.md): this is what djugular will do, not what it might. The rest is an agent's proposals. Usage figures are from [two surveys and PyPI](raw/2026-12-23-django-package-use.md).

## How Plain got there

Josh's example is [Plain](https://plainframework.com). Its author first wrote packages around Django, then a set of them called Forge, and forked Django in 2023 when the changes went too deep for a package. Forge's work carried over, along with code from whitenoise and pytest-django. Plain now has [31 packages of its own](raw/2026-12-23-plain-framework.md#first-party-packages), including an API layer, jobs, a debug toolbar, social login, feature flags and htmx.

djugular can't take the same route. These packages are Python, so there's no code to vendor: each has to be written again in Blood. What carries over is the decision about what belongs in the box, plus each package's API, its docs and, where they fit, [its test cases](testing-against-django.md).

## Already covered

By something in djugular's docs, or by Blood:

| Package | Here |
|---|---|
| django-debug-toolbar, django-silk | [vitals](parts/vitals.md) |
| factory_boy, model-bakery | [specimens](parts/specimens.md) (`M.specimen(n)`, local `Tray`, atomic recursive blank-FK creation, `share`/`share_column`, `attach`, and auth helpers) |
| Celery, django-tasks, django-celery-beat | [drip](parts/drip.md) (queues, retries, and cron schedules) |
| django-redis, django-valkey, django-memcached | [Caching](parts/cache.md) (`@derive(djugular.cache.Key)`, `Memory`, `Database`, `RespStore`, `Memcached`, `CloudflareKv`, `Disabled`) |
| django-storages | [Uploaded files and storage](parts/files.md) (`djugular.storage` `ObjectStore` + `djugular.files` `Stores`, `Dir`, `S3`, `Memory`, `@derive(djugular.files.Policy)`) |
| django-waffle, plain.flags | [tourniquet](parts/tourniquet.md) (`@derive(djugular.tourniquet.Flags)`, emergency kill-switch, user/group/staff/percentage rollouts, `morgue` admin, `vitals` notes, CLI, and `Rules(...)` test layer) |
| django-allauth, django-otp, django-axes, django-hijack, django-rest-knox (auth, 2FA, passkeys, magic links, lockout, impersonation & scoped PATs) | [Auth, social login and two-factor auth](parts/auth.md) (`SocialProviders`, `SocialHook`, `FakeSocial`, TOTP + SVG QR, WebAuthn passkeys + Conditional UI + passkey-first signup, recovery codes, magic links/email OTP, progressive lockout + `unlock`, active sessions, security alerts, `AccountHook`, read-only-default staff impersonation + `ImpersonationLog`, and `@derive(djugular.api.Scopes)` scoped/expiring PATs at `/accounts/tokens/`) |
| django-environ, python-dotenv, dj-database-url, Varlock | [Environment and secrets](parts/env.md) (`@derive(djugular.Env)`, `djugular.Secret`, Varlock `@env-spec`, and Secret Guard) |
| django-csp | [`csp` in the settings](../docs/middleware.md#content-security-policy), as in Django since 6.0 |
| django-template-partials | [Any block](parts/templatelet.md#direction), rendered by itself |
| pytest-django | `blood test`, with [`djugular.testing`](../docs/testing.md) |
| django-stubs | The compiler |

## First

Things most sites need, that djugular has no answer for. Josh [agreed to these](sources/2026-12-23-josh-packages-picked.md) and added serialization. Feature flags are [Josh's too](sources/2026-12-23-josh-be-ambitious.md). All of them have docs, which an agent drafted. The reasons and the sizes are the agent's:

| What | Packages | Why | What it takes |
|---|---|---|---|
| **[APIs](../docs/api.md)** | djangorestframework, django-ninja, django-bolt, drf-spectacular, django-filter | The favorite package in both surveys. 73% build APIs with REST framework and 17% with Ninja | Medium to large. Format-agnostic codecs (JSON, MsgPack, CBOR, NDJSON), tokens, pagination, OpenAPI 3.1 + Scalar, TypeScript client, SSE and WebSockets. See [APIs](parts/api.md) |
| **[Serialization and checking](../docs/api.md#formats)** | msgspec, pydantic, and REST framework's serializers | APIs stand on it, and webhooks and other services' answers need it too | Medium. [More below](#serialization-and-checking) |
| **[tourniquet](parts/tourniquet.md)** (feature flags) | django-waffle | Built in [tourniquet](parts/tourniquet.md) (`@derive(djugular.tourniquet.Flags)`, kill-switch, targeting, CLI) | Built |
| **[CORS](../docs/middleware.md#let-other-sites-in)** | django-cors-headers | First, at 52%, when people were asked what belongs in Django | Small. A few settings, and Blood's `http` does the rest |
| **[Serving static files](../docs/project.md#static-files)** | whitenoise | 28% wanted it in Django, and 31% use it in production | Small to medium: hashed names, compressed copies and long caching |
| **[Social login](../docs/auth.md#log-in-with-another-site), email confirmation and [two-factor](../docs/auth.md#ask-for-a-second-step)** | django-allauth, django-otp | Second favorite in 2026 | Built in [Auth, social login and two-factor auth](parts/auth.md), resting on [cryptography nobody has audited](blood.md#before-relying-on-it) |
| **[Cloud storage](../docs/files.md#configure-stores)** | django-storages | 32% serve static files from cloud storage and a CDN | Built in [Uploaded files and storage](parts/files.md) (`djugular.storage` + `djugular.files`) |
| **[Tasks on a schedule](../docs/drip.md#run-jobs-on-a-schedule)** | django-celery-beat | Most sites end up with something to run every night | Small, on top of drip. Blood's `schedule` reads cron expressions |
| **[Inertia](../docs/inertia.md), and [Vite](../docs/project.md#build-scripts-and-styles-with-vite)** | dj-inertiajs, django-vite | [Josh wants it](sources/2026-12-23-josh-inertia.md), as in Laravel's Rust and Go frameworks, and [wrote the Django one](sources/2026-12-23-josh-dj-inertiajs.md) | Medium. [Artery has the protocol in Blood](parts/inertia.md#in-other-ports). Vite, SSR and the types are ours to write |
| **[htmx](../docs/views.md#answer-htmx)** | django-htmx | From 5% to 34% of people in five years | Small, once templatelet can render one block |

CORS, flags, schedules and htmx are small, and none of them has to wait for the others. JSON APIs matter most, and need the checking first.

### Serialization and checking

Blood does the first half: `@derive(std.Json)` turns a struct into JSON and back, and checks the types. Three things are missing next to pydantic ([both compared](raw/2026-12-23-serialization-probe.md)):

- **Rules on a field,** such as a length, a range or an email address.
- **Every error at once, each with its place.** Blood stops at the first, and calls it `number` where `bed.number` was wrong. An API has to tell people everything that's wrong with what they sent.
- **A schema,** so the OpenAPI document can say what a body looks like.

intake's docs already had the first two for forms: `max_length`, `kind: .Email`, and errors by field. Following [the blind A/B test](sources/2026-12-27-josh-apis.md), [the API design](parts/api.md) puts format-agnostic schemas and checking in intake under `@derive(intake.Schema)` (alongside `intake.Form`), supporting JSON, MessagePack, CBOR, NDJSON and query structs, with `msgspec`-style wire controls (`rename`, `rename_all`, `tag`, `forbid_unknown: true` on inputs) and opt-in `impl intake.Check` for pure cross-field rules.

On the way out, a struct lists the fields to show, as a form's struct lists the ones to fill in. A new field on a model is then never published by accident.

Django's own serializers are something else. They move rows between databases, for `dumpdata` and `loaddata`, and Django's docs say not to use them for an API.

## Next

Josh moved **[Deployment](parts/deploy.md)** to the top of the v2 list ([source](sources/2026-12-28-josh-deploy-horizon.md)); the rest are an agent's proposals, in no order. Each is something people add to most sites that last:

| What | Packages | What it could be |
|---|---|---|
| **[Deployment](parts/deploy.md)** | django-simple-deploy, Kamal | Core project-inspection CLI + `Platform` plugins spanning VPS (`systemd` + Caddy), Docker/Fly.io/Kamal/Cloudflare Containers, AWS Lambda/Cloud Run, and Cloudflare Workers Wasm |
| **History (`forensics`)** | django-simple-history, django-reversion | Every version of a row, who changed it, and a way back. A CMS needs it, and so does anybody who's asked who changed this |
| **Search (`bloodhound`)** | django-haystack, `django.contrib.postgres.search` | Full-text search on Postgres and SQLite, through one API |
| **A better admin** | django-unfold, django-import-export | Not an add-on: morgue looks good from the start and imports and exports CSV (staff impersonation is already built under [Auth](parts/auth.md)) |
| **Pages that update themselves** | channels | WebSockets and server-sent events are in Blood's `http`. A view that sends a partial whenever a row changes would go well with htmx, and Inertia's [live props](parts/inertia.md#next) need it |
| **Permissions on one row** | django-guardian, django-rules | "The person who reported it can edit it". Mostly [a rule around the database](parts/hemorm.md#what-replaces-inheritance) already. What's left is granting it to somebody in the admin |
| **Watching a live site** | django-health-check, django-prometheus, Sentry's SDK | A health page, metrics, traces, and errors grouped in the admin. vitals, for a site that's running. Blood has `metrics` and `otel` |
| **Mail services** | django-anymail | Send through their APIs, and hear about bounces |
| **Pictures** | sorl-thumbnail, easy-thumbnails | The right size for each place, made once. Blood has `image`. A CMS needs it |
| **Tags, trees and sorted lists** | django-taggit, django-treebeard, django-model-utils | Kinds of field for hemorm. A CMS needs trees |
| **Form layout** | django-crispy-forms, django-widget-tweaks | Enough in intake that nobody misses them |
| **Reloading as you work** | django-browser-reload, watchfiles | Save a file, and the browser shows it. Blood has `watch` |
| **Payments** | dj-stripe | Customers, subscriptions and webhooks, with the checking from JSON APIs |
| **The good parts of django-extensions** | django-extensions | `show_urls`, a drawing of the models, and whatever else is still missing. Not `shell_plus`, because Blood has no prompt |

## A CMS

Josh wants one [eventually](sources/2026-12-23-josh-be-ambitious.md): [Wagtail](https://wagtail.org), "or a CMS more specifically". What follows is an agent's proposal.

It would be built on djugular, for the people who write the pages:

- **A tree of pages.** Each kind of page is a model, and its place in the tree is its URL.
- **A body made of blocks.** Wagtail calls it a StreamField: a heading, then a paragraph, then a picture, in any order. In Blood a block is an enum with a struct in each variant, so a template that forgets a kind of block can be caught.
- **Drafts, previews and history.** Write now, show it to somebody, publish on Friday, and go back on Monday.
- **An editor people like.** This is most of the work, and the reason people choose Wagtail.
- **Pictures and documents** in a library, cut to size around the part that matters.
- **Content as JSON,** for a site that draws its own pages.

It needs morgue, uploads, history, search, pictures, trees and drip's schedule. That's why those are under "Next": each is useful by itself, and together they're most of a CMS.

## Left out

Only what fixes Python, such as type stubs.

## Licenses

Every package named under "First" is BSD, MIT or [in the public domain](raw/2026-12-23-django-package-use.md#licenses), pydantic included, except django-vite, which is Apache-2.0. Only its tag names are used. So is Wagtail, which is BSD. The licenses under "Next" that aren't in that list need checking before anything is copied. A port that copies text, templates or test cases has to keep the package's copyright notice, as [LICENSE-django](../LICENSE-django) does for Django.

## Open

- **In what order,** and which the first version has. Proposed: `.env` files, static files and CORS in the first, because a site is awkward without them. Then checking and APIs, then flags, schedules and htmx.
- **In the box, or beside it:** part of djugular, or packages of their own that djugular's makers keep up, as Plain does. Proposed: all of it in the box, except the CMS and payments, which not every site wants.
