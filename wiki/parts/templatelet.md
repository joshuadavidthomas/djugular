# templatelet

Josh named it and agreed to build it first ([source](../sources/2026-12-23-josh-port-shape.md)). Everything below is an agent's research and proposals.

## In the framework today

Nothing is built yet. [docs/templatelet.md](../../docs/templatelet.md) drafts the API.

## In Django

The template engine is 6,853 lines, 28 built-in tags and 57 built-in filters ([lists and links](../raw/2026-12-02-django-6.1.4.md#templates)). A lexer splits the source into tokens, a parser turns those into nodes, and each node renders itself with a context. Tags and filters register by name, and `{% load %}` brings in more.

## What stays the same

- The syntax, the tags and the filters, so a template that uses only built-ins should work in both.
- Autoescaping, template inheritance, and a missing variable rendering as `string_if_invalid` rather than failing.
- Django's [design philosophies](https://github.com/django/django/blob/6.1.4/docs/misc/design-philosophies.txt): keep logic out of templates, leave whitespace alone, don't invent a programming language.

## What Blood changes

The syntax doesn't depend on Python, but the values do. `{{ article.section }}` tries a dictionary key, then an attribute, then a list index, and calls the result if it can be called. Blood can't [look up a field by name](../blood.md#what-works-differently-from-python) while running.

- **Values.** Proposed, and [tried](../raw/2026-12-23-blood-api-probes.md#results): a templatelet value type (null, bool, number, text, safe text, date, list, map) that every context is turned into, with a derive that converts a struct. `std.json.Value` has a similar shape.
- **Methods.** `{{ user.get_full_name }}` works in Django because templates call methods. Here the value would have to be worked out before rendering, or offered by the derive.
- **Tags and filters.** A registry can hold function pointers, not closures. Proposed: built-in tags as an enum, and custom ones as function pointers.
- **Python's own formatting.** `stringformat` uses Python's `%` formatting, `pprint` prints Python values, and floats print Python's way. Each needs matching or a listed difference.

## In other ports

- [Django Rusty Templates](../other-ports.md#django-rusty-templates) reimplements this same language and aims for identical output. The one exception it lists is printing the engine's own `block` object.
- [Its agentic fork](../other-ports.md#django-rusty-templates-agentic) has a [core that takes JSON](../raw/2026-12-21-django-rusty-templates-agentic.md#the-core-without-python), with no Python in it: `if`, `for`, `include`, `extends`, `block` and eight filters in 977 lines, plus a lexer. That's close to the first slice in the [roadmap](../roadmap.md#next-templatelet). It also lists [where filters are hard to match](../raw/2026-12-21-django-rusty-templates-agentic.md#where-matching-django-is-hard): badly formed HTML, unusual Unicode, and odd numbers and dates. It can hand those to Django's Python, and templatelet can't.
- [Laravel for Rust](../other-ports.md#laravel-for-rust) reads templates from disk on every render in debug mode, and compiles each once otherwise.

## Open

- **Calling methods:** does templatelet support `{{ user.get_full_name }}`, and how? Proposed in the docs: no. Put the value in the context struct.
- **When templates compile:** read from disk while running, as Django does, or also built into the program? Proposed in the docs: from disk.
- **Python-only filters:** match `stringformat` and `pprint`, or leave them out? Proposed in the docs: leave them out.
- **Tags that need a service:** a custom tag is a function pointer, so it [can't use the database](../blood.md#what-works-differently-from-python). Django's `inclusion_tag`s often do. Is passing the value in from the view enough?
