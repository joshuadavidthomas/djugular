# templatelet

Josh named it and agreed to build it first ([source](../sources/2026-12-23-josh-port-shape.md)), then [chose Jinja for it](#direction). The rest is an agent's research and proposals.

## In the framework today

What's built reads Django's template language, from before the move to Jinja. It's in [src/templatelet/](../../src/templatelet): the lexer, the parser, ten tags, eight filters, custom filters and tags, and loading from memory or folders. Its API is already the one in [the docs](../../docs/templatelet.md), except that tests added with `add_test` do nothing yet, and `{% load %}` loads every library whatever it names.

These carry over to Jinja: the value type and its derive, escaping, finding and reading templates, and most of how inheritance and `include` render. The lexer, the expressions and the tags need rewriting.

It parses a template again on every render, which the docs say only `debug` does. A parsed template is plain data, so it can be kept, but [a layer can't change its own values](../blood.md#what-works-differently-from-python) without something like a `Mutex`.

## Direction

**Templates are Jinja, not Django's language.** "i think i want to base the templates on jinja not dtl then" ([Josh, 2026-12-23](../raw/2026-12-23-josh-jinja.md#josh)).

Until then the plan was Django's own language, starting from what [`dtl-core`](../raw/2026-12-21-django-rusty-templates-agentic.md#the-core-without-python) covers ([source](../sources/2026-12-23-josh-no-python.md)). Josh changed it after hearing that Laravel's Rust framework uses Jinja, and that [nobody has a finished engine for Blood](../raw/2026-12-23-blood-template-engines.md). The agent thinks Jinja fits Blood better: a helper is a function called with arguments, where Django needs a tag with its own parsing.

The cost is that a template written for Django has to be changed, and that [most of the saved cases](../testing-against-django.md#after-the-move-to-jinja) no longer apply.

## Proposed

An agent's choices, in [the docs](../../docs/templatelet.md) for Josh to review:

- **Follow MiniJinja** where it differs from Jinja. It's [Jinja without Python](../raw/2026-12-23-jinja-and-minijinja.md#jinja-without-python), by Jinja's own author.
- **Escape always.** Jinja doesn't unless asked, and Django does.
- **Django's names for the helpers:** `url`, `static`, `csrf_input` and `csrf_token`, as when [Django uses Jinja](../raw/2026-12-23-jinja-and-minijinja.md#jinja-in-django). Vite and Inertia are functions too.
- **Keep the Django filters Jinja has nothing like,** such as `date`, `timesince`, `linebreaks` and `floatformat`.
- **Nothing to load.** An app's library works in every template, and can replace a built-in.
- **A block is a piece for htmx,** by `"camp/index.html#noticeboard"`. Django needs `{% partialdef %}` for that.
- **Two tags of its own:** `{% cache %}`, in [the order Jinja's example uses](../raw/2026-12-23-jinja-and-minijinja.md#a-cache-tag), and `{% trans %}`, from Jinja's own translation extension.
- **`strict`** instead of Django's `string_if_invalid`.
- **No extensions.** People add filters, functions and tests, and can't add tags.

## What Blood changes

- **Values.** Built: a value type (null, bool, number, text, safe text, date, list, map) that every context is turned into, with a derive that converts a struct. Blood can't [look up a field by name](../blood.md#what-works-differently-from-python) while running. `std.json.Value` has a similar shape.
- **Filters, functions and tests** are function pointers in a library. A list of those [can't be copied](../raw/2026-12-23-templatelet-first-slice.md#blood), so a template keeps their names and the `Templates` service runs them. In 0.0.19 a pointer's type can't say that it fails (*tested*), so none of them can.
- **`test` and `is` are keywords in Blood,** which is why the call is `add_test`.
- **Python's own formatting.** Lists and maps print like JSON, which is a listed difference.

## In Django

The template engine is 6,853 lines, 28 built-in tags and 57 built-in filters ([lists and links](../raw/2026-12-02-django-6.1.4.md#templates)). Django can also [use Jinja](../raw/2026-12-23-jinja-and-minijinja.md#jinja-in-django), but its admin and forms are written in its own language.

## In other ports

- [Django Rusty Templates](../other-ports.md#django-rusty-templates) reimplements Django's language and aims for identical output. The one exception it lists is printing the engine's own `block` object.
- [Its agentic fork](../other-ports.md#django-rusty-templates-agentic) has a [core that takes JSON](../raw/2026-12-21-django-rusty-templates-agentic.md#the-core-without-python), with no Python in it: `if`, `for`, `include`, `extends`, `block` and eight filters in 977 lines, plus a lexer. What templatelet has built does the same and a little more. It also lists [where filters are hard to match](../raw/2026-12-21-django-rusty-templates-agentic.md#where-matching-django-is-hard): badly formed HTML, unusual Unicode, and odd numbers and dates. It can hand those to Django's Python, and templatelet can't.
- [Laravel for Rust](../other-ports.md#laravel-for-rust-and-go) uses Jinja, through MiniJinja. It reads templates from disk on every render in debug mode, and compiles each once otherwise.

## Open

- **Which Jinja:** MiniJinja's behavior, or Jinja's wherever Blood can match it? Proposed: MiniJinja's.
- **`None` in the page:** Jinja prints `None` for a missing `Option`, as Django does. Print nothing instead?
- **Calling methods:** does templatelet support `{{ user.get_full_name() }}`, and how? Proposed in the docs: no. Put the value in the context struct.
- **When templates compile:** read from disk while running, as Django does, or also built into the program? Proposed in the docs: from disk.
- **Functions that need a service:** a custom function is a function pointer, so it [can't use the database](../blood.md#what-works-differently-from-python). Is passing the value in from the view enough? `url`, `static` and the others that djugular adds need one too, so they're built in.
- **Extending the template you replace:** in Django, a project's `admin/base_site.html` can [extend the `admin/base_site.html` it replaces](https://docs.djangoproject.com/en/6.1/howto/overriding-templates/#extending-an-overridden-template), to change one block. templatelet finds one template per name, so it can't. People do this to the admin, so [morgue](morgue.md) needs it. Proposed: let a loader look past the templates already in use.
- **An unloaded relation:** the docs say using one is an error, and the value type has no way to say "not loaded" yet. It's needed when hemorm is built.
