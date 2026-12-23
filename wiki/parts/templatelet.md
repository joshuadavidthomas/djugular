# templatelet

Josh named it and agreed to build it first ([source](../sources/2026-12-23-josh-port-shape.md)). What it does first is [decided too](#direction). The rest is an agent's research and proposals.

## In the framework today

The first slice is in [src/templatelet/](../../src/templatelet): the lexer, the parser, ten tags, eight filters, custom filters and tags, and loading from memory or folders. [The docs](../../docs/templatelet.md) list what works and how it differs from Django. It's checked against [saved results from Django](../testing-against-django.md#in-the-framework-today), 1,244 of them from Django's own template tests: 393 match, 850 need something that isn't built yet, and one differs on purpose, because Django's message for `{{ block.super }}` in a base template is about a Python object.

Not there yet: the other tags and filters, and keeping parsed templates. By [number of cases waiting](../raw/2026-12-23-django-template-suite-cases.md#what-the-850-need-first), the ones to build first are `floatformat` (102), `urlize` (86 with `urlizetrunc`), partials (46), `cycle` (27) and `pluralize` (26). The `i18n` library has 109, but it needs translations. It parses a template again on every render, which the docs say only `debug` does. A parsed template is plain data, so it can be kept, but [a layer can't change its own values](../blood.md#what-works-differently-from-python) without something like a `Mutex`.

## Direction

Josh agreed to follow [`dtl-core`](../raw/2026-12-21-django-rusty-templates-agentic.md#the-core-without-python) for what to build first, and to start the tests with its project's 39 cases ([source](../sources/2026-12-23-josh-no-python.md)).

## In Django

The template engine is 6,853 lines, 28 built-in tags and 57 built-in filters ([lists and links](../raw/2026-12-02-django-6.1.4.md#templates)). A lexer splits the source into tokens, a parser turns those into nodes, and each node renders itself with a context. Tags and filters register by name, and `{% load %}` brings in more.

## What stays the same

- The syntax, the tags and the filters, so a template that uses only built-ins should work in both.
- Autoescaping, template inheritance, and a missing variable rendering as `string_if_invalid` rather than failing.
- Django's [design philosophies](https://github.com/django/django/blob/6.1.4/docs/misc/design-philosophies.txt): keep logic out of templates, leave whitespace alone, don't invent a programming language.

## What Blood changes

The syntax doesn't depend on Python, but the values do. `{{ article.section }}` tries a dictionary key, then an attribute, then a list index, and calls the result if it can be called. Blood can't [look up a field by name](../blood.md#what-works-differently-from-python) while running.

- **Values.** Built: a templatelet value type (null, bool, number, text, safe text, date, list, map) that every context is turned into, with a derive that converts a struct. `std.json.Value` has a similar shape.
- **Methods.** `{{ user.get_full_name }}` works in Django because templates call methods. Here the value would have to be worked out before rendering, or offered by the derive.
- **Tags and filters.** Built: the built-in ones are enums, and custom ones are function pointers in a library. A list of those [can't be copied](../raw/2026-12-23-templatelet-first-slice.md#blood), so a template keeps their names and the `Templates` service runs them.
- **Python's own formatting.** `stringformat` uses Python's `%` formatting, `pprint` prints Python values, and floats print Python's way. Floats match, because Django's templates don't use exponents. Lists and maps print like JSON, which is a listed difference.

## In other ports

- [Django Rusty Templates](../other-ports.md#django-rusty-templates) reimplements this same language and aims for identical output. The one exception it lists is printing the engine's own `block` object.
- [Its agentic fork](../other-ports.md#django-rusty-templates-agentic) has a [core that takes JSON](../raw/2026-12-21-django-rusty-templates-agentic.md#the-core-without-python), with no Python in it: `if`, `for`, `include`, `extends`, `block` and eight filters in 977 lines, plus a lexer. templatelet's first slice does the same and a little more. It also lists [where filters are hard to match](../raw/2026-12-21-django-rusty-templates-agentic.md#where-matching-django-is-hard): badly formed HTML, unusual Unicode, and odd numbers and dates. It can hand those to Django's Python, and templatelet can't.
- [Laravel for Rust](../other-ports.md#laravel-for-rust-and-go) reads templates from disk on every render in debug mode, and compiles each once otherwise.

## Open

- **Calling methods:** does templatelet support `{{ user.get_full_name }}`, and how? Proposed in the docs: no. Put the value in the context struct.
- **When templates compile:** read from disk while running, as Django does, or also built into the program? Proposed in the docs: from disk.
- **Python-only filters:** match `stringformat` and `pprint`, or leave them out? Proposed in the docs: leave them out.
- **Tags that need a service:** a custom tag is a function pointer, so it [can't use the database](../blood.md#what-works-differently-from-python). Django's `inclusion_tag`s often do. Is passing the value in from the view enough?
- **Extending the template you replace:** in Django, a project's `admin/base_site.html` can [extend the `admin/base_site.html` it replaces](https://docs.djangoproject.com/en/6.1/howto/overriding-templates/#extending-an-overridden-template), to change one block. templatelet finds one template per name, so it can't. People do this to the admin, so [morgue](morgue.md) needs it. Proposed: let a loader look past the templates already in use.
- **An unloaded relation:** the docs say using one is an error, and the value type has no way to say "not loaded" yet. It's needed when hemorm is built.
