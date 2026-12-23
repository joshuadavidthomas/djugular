# What djugular is

djugular is a port of Django to [Blood](blood.md). In Josh's words: "we're porting Django to Blood" ([Josh, 2026-12-23](raw/2026-12-23-josh-porting-django.md#josh)).

## In the framework today

Nothing is built yet. The [README](../README.md) and [docs/](../docs/README.md) describe it as it should be.

## Direction

Josh agreed to these when an agent proposed them together ([Josh, 2026-12-23](raw/2026-12-23-josh-port-shape.md#josh)):

- **Keep Django's design.** Someone who knows Django should recognize the parts and how they fit together.
- **Give it an API that suits Blood,** rather than copying Python's.
- **Test it against saved results from real Django.** See [Testing against Django](testing-against-django.md).
- **Start with templatelet.** See the [roadmap](roadmap.md).

Josh then put the docs before all of it: "write down the docs/ first", "get the API right then we can just work backwards from there" ([Josh, 2026-12-23](raw/2026-12-23-josh-docs-first.md#josh)). The drafts are an agent's, and Josh hasn't reviewed the API in them.

## Parts

Josh named three ([Josh, 2026-12-23](raw/2026-12-23-josh-porting-django.md#josh)). Josh said what bloodline is, and agreed to a proposal that calls templatelet the template language. hemorm's meaning is read from its name.

| Part | Django counterpart |
|---|---|
| [hemorm](parts/hemorm.md) | The ORM (`django.db.models`) |
| [templatelet](parts/templatelet.md) | The template engine (`django.template`) |
| [bloodline](parts/bloodline.md) | Migrations (`django.db.migrations`) |

## Open

- **What else is in:** Django also has URL routing, views, forms, the admin, auth, sessions, middleware, settings and management commands. Which of them does djugular port, and what are they called?
- **Which Django:** which version is the port written against, and does it follow later releases? Proposed: save results from 6.1.4, the newest release on 2026-12-23, and move to 6.2 LTS, due in April 2027 and supported until April 2030 ([Django's supported versions](raw/2026-12-02-django-6.1.4.md#supported-versions)).
- **Why Blood:** what does Blood give a web framework that made it the choice?
- **Django's license:** Django is BSD 3-Clause, which requires copies and modified versions of its source to keep its copyright notice and license text ([license](raw/2026-12-02-django-6.1.4.md#license)). djugular's [LICENSE](../LICENSE) is MIT and has only Josh's copyright. This comes up with the first saved test case, since the templates in Django's tests are Django's source too. Proposed: add Django's license to the repository as its own file, and say in the README which files come from Django.
