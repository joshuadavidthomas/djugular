# What djugular is

djugular is a port of Django to [Blood](https://blood-lang.org). In Josh's words: "we're porting Django to Blood" ([Josh, 2026-12-23](raw/2026-12-23-josh-porting-django.md#josh)).

## In the framework today

Nothing is built yet.

## Parts

Josh named these three ([Josh, 2026-12-23](raw/2026-12-23-josh-porting-django.md#josh)). He said what bloodline is; the other two are read from their names.

| Part | Django counterpart |
|---|---|
| hemorm | The ORM (`django.db.models`), from the name |
| templatelet | The template engine (`django.template`), from the name |
| bloodline | Migrations (`django.db.migrations`) |

## Open

- **What the port covers:** does it keep Django's public API and behavior as closely as Blood allows, or Django's design with an API that suits Blood? Which parts of Django are in, and which comes first?
- **Which Django:** which version is the port written against, and does it follow later releases?
- **Why Blood:** what does Blood give a web framework that made it the choice?
- **Django's license:** Django is BSD 3-Clause, which requires copies and modified versions of its source to keep its copyright notice and license text. djugular's [LICENSE](../LICENSE) is MIT and has only Josh's copyright. If code is translated from Django's source, where does Django's notice go?
