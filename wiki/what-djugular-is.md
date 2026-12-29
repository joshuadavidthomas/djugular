# What djugular is

djugular is a port of Django to [Blood](blood.md). In Josh's words: "we're porting Django to Blood" ([Josh, 2026-12-23](raw/2026-12-23-josh-porting-django.md#josh)).

## In the framework today

[templatelet](parts/templatelet.md#in-the-framework-today), [hemorm](parts/hemorm.md#in-the-framework-today), [bloodline](parts/bloodline.md#in-the-framework-today), [intake](parts/intake.md#in-the-framework-today), and [enough of views, middleware and projects](parts/views.md#in-the-framework-today) to serve a page. The [README](../README.md) and [docs/](../docs/README.md) describe the whole of it as it should be.

## Direction

**It's all Blood, with no Python and no interop.** "this is a pure port, spiritually inspired by Django and fitting their API shapes and philosophy but written in Blood completely with no interop" ([Josh, 2026-12-23](raw/2026-12-23-josh-no-python.md#josh)). That covers the project's own tools too.

Josh agreed to these when an agent proposed them together ([Josh, 2026-12-23](raw/2026-12-23-josh-port-shape.md#josh)):

- **Keep Django's design.** Someone who knows Django should recognize the parts and how they fit together.
- **Give it an API that suits Blood,** rather than copying Python's.
- **Test it against saved results from real Django.** See [Testing against Django](testing-against-django.md).
- **Start with templatelet.** See the [roadmap](roadmap.md).

Josh later said how those fit together: "to port django faithfully, while utilizing blood fully and not being beholden to Python quirks (or the legacy backwards compat that django follows), with a good api that makes sense to use" ([Josh, 2026-12-25](raw/2026-12-25-josh-create.md#josh)).

Templates are the exception to keeping Django's design: they're [Jinja](parts/templatelet.md#direction) ([Josh, 2026-12-23](raw/2026-12-23-josh-jinja.md#josh)).

Josh then put the docs before all of it: "write down the docs/ first", "get the API right then we can just work backwards from there" ([Josh, 2026-12-23](raw/2026-12-23-josh-docs-first.md#josh)).

After the first drafts, Josh agreed to these for the rest ([source](sources/2026-12-23-josh-whole-framework.md#what-josh-decided)):

- **The request is a service,** views derive `djugular.Views`, and a form page is a `GET` view and a `POST` view. See [Views](parts/views.md#direction).
- **The admin is documented now and built after the first version.** See [the admin](parts/morgue.md#direction).

Everything else in the docs is an agent's proposal that Josh hasn't reviewed.

## Theme

Josh wants the docs to play on Blood's name, "within reason" ([source](sources/2026-12-23-josh-horror-theme.md)):

- **The examples are a summer camp from a slasher film,** Camp Redwater. Counselors log incidents, and management explains them away.
- **No vampires.**
- **The page `debug` shows is the autopsy.**
- **Dark is fine,** as far as [Kit Langton's videos](raw/2026-12-23-josh-dark-and-intake.md#what-the-agent-saw-in-the-videos) for Blood go ([source](sources/2026-12-23-josh-dark-and-intake.md)).

Proposed, and followed so far: say terrible things in the voice of camp paperwork, and leave the gore to the reader. The counselors go missing and the campers, who are children, don't. Jokes stay in examples, sample data and intros, and out of function names, settings, error messages, warnings and security advice. Each sentence works for someone who misses the joke. Camp Redwater, Robin, the waiver, the body count and "Blame raccoons" are an agent's inventions. Josh has read the tutorial's, but not the ones on the other pages.

## License

djugular is MIT. Anything copied or adapted from Django, such as a template saved from its tests, stays under Django's BSD 3-Clause License, which asks for its copyright notice to be kept ([license](raw/2026-12-02-django-6.1.4.md#license)). That's what [LICENSE-django](../LICENSE-django) is for. Josh agreed to it on 2026-12-23. A file copied from Django should say so at the top. [The cases from MiniJinja](../src/djugular.templatelet/cases/README.md) are Apache-2.0, and keep [their own license](../src/djugular.templatelet/cases/LICENSE-minijinja).

## Parts

Josh named the first three ([Josh, 2026-12-23](raw/2026-12-23-josh-porting-django.md#josh)). Josh said what bloodline is, and agreed to a proposal that calls templatelet the template language, which was Django's then and [is Jinja now](sources/2026-12-23-josh-jinja.md). hemorm's meaning is read from its name. An agent proposed intake, as in the form you fill in at a hospital, and [Josh agreed](sources/2026-12-23-josh-dark-and-intake.md). morgue, drip, vitals and specimens came from [Josh asking for more names](sources/2026-12-23-josh-more-names.md), bloodbank from [an agent's proposal](sources/2026-12-24-josh-bloodbank.md), and pulse, capillary, Coroner, tourniquet, ribosome, bloodbank's `transfusion`, bloodhound, corpus and forensics were [settled together](sources/2026-12-28-josh-naming.md).

| Part | Django / ecosystem counterpart |
|---|---|
| [hemorm](parts/hemorm.md) | The ORM (`django.db.models`) |
| [templatelet](parts/templatelet.md) | The template engine (`django.template`, in Jinja) |
| [bloodline](parts/bloodline.md) | Migrations (`django.db.migrations`) |
| [intake](parts/intake.md) | Forms and schemas (`django.forms`, `msgspec`) |
| [morgue](parts/morgue.md) | The admin (`django.contrib.admin`) |
| [drip](parts/drip.md) | Background tasks and cron (`django.tasks`) |
| [bloodbank](parts/bloodbank.md) | SQLite backups (`transfusion` to restore) |
| [vitals](parts/vitals.md) | Server-side debug toolbar, profiler and query budgets |
| [pulse](../docs/pulse.md) | Real-time SSE, NDJSON streams and WebSockets |
| [capillary](parts/mail.md) | Email and outbound delivery (`django.core.mail`) |
| `Coroner` | Error reporting (`ADMINS` / 500 hooks, paired with `autopsy`) |
| [specimens](parts/specimens.md) | Made-up rows for tests |
| [tourniquet](parts/tourniquet.md) | Feature flags (`django-waffle`, `plain.flags`) |
| [ribosome](parts/ribosome.md) | Translation (`django.utils.translation`) |
| `bloodhound`, `corpus`, `forensics` | Reserved for future search, CMS, and row history |

Wherever a name comes up in the docs, the plain word comes with it, as in "hemorm, the ORM". That's why a name doesn't have to be something people would search for.

The rest stays plain on purpose ([source](sources/2026-12-28-josh-naming.md)): [views](parts/views.md), middleware, REST [APIs](parts/api.md), security (`auth`, `env`), external protocol/tool names (`inertia`, `vite`), `cache`, `storage`/`files`, and `feeds`. Signals became [layers around the database](parts/hemorm.md#what-replaces-inheritance). The docs leave out class-based views, `RunPython`, MySQL, Oracle, GeoDjango and a few small `contrib` apps, [each with a reason](../docs/README.md#not-included) or because few sites use them.

## Open

- **Another bloodline:** a [Blood program](https://github.com/evalexpr/bloodline) that replays Git history has the same name. Proposed: keep ours.
- **The user model:** the docs have one fixed `djugular.auth.User`, with anything more in a model of your own. Django lets a project replace it, and starting without that is hard to undo.
- **Unaudited cryptography:** logins, sessions and CSRF [rest on it](blood.md#before-relying-on-it). They're built, with a warning in the docs and the README. Is that enough?
- **Which Django:** which version is the port written against, and does it follow later releases? Proposed: save results from 6.1.4, the newest release on 2026-12-23, and move to 6.2 LTS, due in April 2027 and supported until April 2030 ([Django's supported versions](raw/2026-12-02-django-6.1.4.md#supported-versions)).
- **Why Blood:** what does Blood give a web framework that made it the choice?
