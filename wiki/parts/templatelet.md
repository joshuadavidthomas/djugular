# templatelet

Josh named it and agreed to build it first ([source](../sources/2026-12-23-josh-port-shape.md)), then [chose Jinja for it](#direction). The rest is an agent's research, and proposals where it says so.

## In the framework today

Built, and [the docs](../../docs/templatelet.md) describe it, apart from what needs parts of djugular that aren't built: `csrf_input`, `vite_asset`, `{% cache %}`, `{% trans %}`, `_()`, models and forms. It's in [src/templatelet/](../../src/templatelet), and [512 saved cases](../testing-against-django.md#in-the-framework-today) check it.

- **All of Jinja's tags, tests, filters and functions,** apart from `{% trans %}` and what MiniJinja leaves out. `random`, `cycler`, `joiner` and `lipsum` are built in too, though MiniJinja keeps them in a separate package, `minijinja-contrib`. Its `randrange`, `now` and date filters aren't Jinja's, so they're left out. MiniJinja's `bool`, `chain`, `lines`, `split` and `zip` are there too, and 12 filters from Django.
- **Templates are read once** and shared between renders, unless `debug` is on.
- **A runaway template is an error.** Templates that include themselves, macros that call themselves and huge ranges stop with one, and don't take the program down.

Where it differs from MiniJinja on purpose, besides what the docs list:

- **A missing template is `TemplateDoesNotExist`,** with no line, wherever it was asked for.
- **`range` and `reverse` give lists.** MiniJinja gives something to loop over.
- **Names in a map or a module keep the order they were set in.**
- **`/` isn't escaped,** and quotes are escaped as Django does it, `&#x27;` and `&quot;`.
- **Upper and lower case go letter by letter,** as Blood's own do, except that `ß` becomes `SS`.
- **`lipsum` makes HTML** unless told not to, as in Jinja, and has its own list of words.
- **`sameas` compares lists by what's in them.** Blood has no identity to compare.

Dates are always in UTC, so Django's cases about time zones aren't used.

**Speed:** a table of 1,000 rows, with a loop inside each, takes about 2 ms in a release build on Josh's Mac, and 10,000 rows take 18 ms. A loop copies the list it goes over, and a value passed to a filter is searched for macros first, so there's room to make it faster.

## Direction

**Templates are Jinja, not Django's language.** "i think i want to base the templates on jinja not dtl then" ([Josh, 2026-12-23](../raw/2026-12-23-josh-jinja.md#josh)).

Until then the plan was Django's own language, starting from what [`dtl-core`](../raw/2026-12-21-django-rusty-templates-agentic.md#the-core-without-python) covers ([source](../sources/2026-12-23-josh-no-python.md)). Josh changed it after hearing that Laravel's Rust framework uses Jinja, and that [nobody has a finished engine for Blood](../raw/2026-12-23-blood-template-engines.md). The agent thinks Jinja fits Blood better: a helper is a function called with arguments, where Django needs a tag with its own parsing.

The cost is that a template written for Django has to be changed, and that [most of the saved cases](../testing-against-django.md#after-the-move-to-jinja) no longer apply.

**These choices** are in [the docs](../../docs/templatelet.md). An agent proposed them, and [Josh said yes](../sources/2026-12-23-josh-template-api.md):

- **Follow MiniJinja** where it differs from Jinja. It's [Jinja without Python](../raw/2026-12-23-jinja-and-minijinja.md#jinja-without-python), by Jinja's own author.
- **No contrib package,** as MiniJinja has. All of Jinja's own filters and functions are built in. Something useful but rare can be an ordinary package with a library in it.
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
- **Macros aren't values that hold code.** A template's value can only hold data, so a macro is a number that the running render looks up.
- **Keeping parsed templates** takes a `Mutex` around a list of shared ones, because [a layer can't change its own values](../blood.md#what-works-differently-from-python).
- **Filters, functions and tests** are function pointers in a library. A list of those [can't be copied](../raw/2026-12-23-templatelet-first-slice.md#blood), so a template keeps their names and the `Templates` service runs them. In 0.0.19 a pointer's type can't say that it fails (*tested*), so none of them can.
- **`test` and `is` are keywords in Blood,** which is why the call is `add_test`.
- **Python's own formatting** is written by hand: how lists, maps and floats print, and the `format` filter.

## In Django

The template engine is 6,853 lines, 28 built-in tags and 57 built-in filters ([lists and links](../raw/2026-12-02-django-6.1.4.md#templates)). Django can also [use Jinja](../raw/2026-12-23-jinja-and-minijinja.md#jinja-in-django), but its admin and forms are written in its own language.

## In other ports

- [Django Rusty Templates](../other-ports.md#django-rusty-templates) reimplements Django's language and aims for identical output. The one exception it lists is printing the engine's own `block` object.
- [Its agentic fork](../other-ports.md#django-rusty-templates-agentic) has a [core that takes JSON](../raw/2026-12-21-django-rusty-templates-agentic.md#the-core-without-python), with no Python in it: `if`, `for`, `include`, `extends`, `block` and eight filters in 977 lines, plus a lexer. templatelet did the same before it moved to Jinja. It also lists [where filters are hard to match](../raw/2026-12-21-django-rusty-templates-agentic.md#where-matching-django-is-hard): badly formed HTML, unusual Unicode, and odd numbers and dates. It can hand those to Django's Python, and templatelet can't.
- [Laravel for Rust](../other-ports.md#laravel-for-rust-and-go) uses Jinja, through MiniJinja. It reads templates from disk on every render in debug mode, and compiles each once otherwise.

## Open

- **`None` in the page:** a missing `Option` prints `None`, as in Jinja and Django. Print nothing instead?
- **Time zones:** dates are in UTC, and Django shows them in the site's zone. Blood's `Timestamp` has none.
- **When templates compile:** they're read from disk while running, as in Django. Also build them into the program?
- **Functions that need a service:** a custom function is a function pointer, so it [can't use the database](../blood.md#what-works-differently-from-python). Is passing the value in from the view enough? `url` and `static` need the settings, so djugular [wraps the project's templates](../../src/djugular/response.blood) in a layer that has them.
- **Extending the template you replace:** in Django, a project's `admin/base_site.html` can [extend the `admin/base_site.html` it replaces](https://docs.djangoproject.com/en/6.1/howto/overriding-templates/#extending-an-overridden-template), to change one block. templatelet finds one template per name, so it can't. People do this to the admin, so [morgue](morgue.md) needs it. Proposed: let a loader look past the templates already in use.
- **An unloaded relation:** the docs say using one is an error, and the value type has no way to say "not loaded" yet. It's needed when hemorm is built.
