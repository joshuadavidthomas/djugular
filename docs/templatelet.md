# templatelet

templatelet is [Jinja](https://jinja.palletsprojects.com/en/stable/templates/), written in Blood. Jinja's guide to writing templates applies here too, apart from [what depends on Python](#differences-from-jinja). This page covers the rest: how you give a template its values, what djugular adds, and how you add your own.

In a view, use [`djugular.render`](views.md#answer-it). It does what this page describes and gives you a response.

## Render a template

A template's values come from a struct that derives `djugular.templatelet.Context`:

```blood
@derive(djugular.templatelet.Context)
struct Counselor {
    name: str
}

@derive(djugular.templatelet.Context)
struct IncidentDetail {
    title: str
    reporter: Counselor
    weapons: Vec<str>
    explanation: Option<str> = .None
}

fn incident_page() -> str needs { djugular.templatelet.Templates } fails { djugular.templatelet.Error } {
    djugular.templatelet.render("camp/incident_detail.html", IncidentDetail {
        title: "Blood in the boathouse"
        reporter: Counselor { name: "Robin" }
        weapons: ["canoe paddle", "rope"]
    })?
}
```

```html
<h1>{{ title }}</h1>
<p>Reported by {{ reporter.name }}</p>
{% for weapon in weapons %}<a href="/weapons/{{ weapon|urlencode }}/">{{ weapon }}</a>{% endfor %}
```

A field can be a `bool`, a number, a `str`, a `std.time.Timestamp`, a [model](hemorm.md), a [form](intake.md), another struct that derives `djugular.templatelet.Context`, or a `Vec` or `Option` of any of those. `.None` in Blood is `None` in the template.

A template never runs a query. `{{ incident.reporter.username }}` works when the view loaded the reporter with [`select_related`](hemorm.md#follow-a-foreign-key), and is an error when it didn't. `{{ incident.reporter_id }}` always works.

Values are escaped in every template, as in Django. For HTML you trust, use the `safe` filter in the template or a `djugular.templatelet.Safe` field in the struct.

## Reuse a template

Put what every page shares in `base.html`, with a block for each part that changes:

```html
<title>{% block title %}Camp Redwater{% endblock %}</title>
<main>{% block content %}{% endblock %}</main>
```

A page extends it and fills the blocks in. `super()` is what the block held before:

```html
{% extends "base.html" %}
{% block title %}{{ title }} | {{ super() }}{% endblock %}
{% block content %}<h1>{{ title }}</h1>{% endblock %}
```

For a piece you repeat, write a macro, and import it where you need it:

```html
{% macro toe_tag(name, cause="unknown") %}
  <dl><dt>{{ name }}</dt><dd>{{ cause }}</dd></dl>
{% endmacro %}
```

```html
{% from "camp/macros.html" import toe_tag %}
{{ toe_tag(reporter.name, cause="canoe paddle") }}
```

`{% include %}` works too. To render one block by itself, add `#` and its name to the template's: `"camp/index.html#noticeboard"`. That's how you [answer htmx](views.md#answer-htmx).

## Components

For reusable HTML with props, slots and extra attributes, write a component template under `templates/components/`:

```html
{# templates/components/button.html #}
{% props
  variant: "primary" | "danger" | "ghost" = "primary",
  size: "sm" | "md" = "md",
  type: "button" | "submit" | "reset" = "button",
  disabled: bool = false,
  href: str | none = none
%}
{%- set look = attrs.merge(class="btn btn-" ~ variant ~ " btn-" ~ size) -%}
{% if href and not disabled -%}
  <a href="{{ href }}" {{ look }}>{{ slot }}</a>
{%- else -%}
  <button type="{{ type }}"{% if disabled %} disabled{% endif %} {{ look }}>{{ slot }}</button>
{%- endif %}
```

Call it as an HTML tag with the `x:` prefix:

```html
<x:button variant="danger" :disabled="saving" class="wide" hx-post="{{ url("camp:create") }}">
  File the report
</x:button>
```

Tag prefixes map directly to template paths, and dots map to folders:

| Tag | Template |
|---|---|
| `<x:button>` | `components/button.html` |
| `<x:card.header>` | `components/card/header.html` |
| `<ui:button>` | `ui/button.html` |

Only `x:` and `ui:` (plus `<x-slot:...>`) are parsed as component tags. Other colon prefixes (`svg:`, `xml:`, `atom:`, `image:`, `g:`, `https:`, and so on) are left alone as plain text, and component tags are never parsed inside `{% raw %}`, HTML comments, `<script>`, `<style>`, or `<textarea>`.

### Props

Declare a component's inputs at the top with `{% props %}`. A prop without `=` is required. Types are optional and can be combined with `|`: `str`, `int`, `float`, `bool`, `none`, `list`, `map`, `slot`, `any`, or quoted string choices such as `"primary" | "danger" | "ghost"`.

When calling a component:

- **Plain attributes** pass text: `variant="danger"`. `{{ ... }}` works inside quotes: `hx-post="{{ url("camp:create") }}"`.
- **Colon attributes** evaluate a Jinja expression: `:disabled="saving"`, `:count="incidents|length"`. Shorthand `:disabled` is the same as `:disabled="disabled"`.
- **Bare attributes** pass `true`: `disabled`.
- **Block tags aren't allowed inside a component tag.** Write `:disabled="saving"` instead of `{% if saving %}disabled{% endif %}`.

### Slots

Everything inside `<x:card>...</x:card>` is rendered in the caller's scope and passed as `{{ slot }}`. For named slots, use `<x-slot:name>` and read `{{ slots.name }}`:

```html
{# templates/components/card.html #}
{% props title: str | slot | none = none %}
<section {{ attrs.merge(class="card") }}>
  {% if slots.header %}<header>{{ slots.header }}</header>
  {% elif title %}<header><h2>{{ title }}</h2></header>{% endif %}
  <div class="card-body">{{ slot }}</div>
  {% if slots.footer %}<footer>{{ slots.footer }}</footer>{% endif %}
</section>
```

```html
<x:card title="Blood in the boathouse">
  <p>{{ incident.report }}</p>
  <x-slot:footer><x:button variant="ghost">Blame raccoons</x:button></x-slot:footer>
</x:card>

<x:card>
  <x-slot:title>Lights <em>under</em> the lake</x-slot:title>
  <p>Under review.</p>
</x:card>
```

When a prop's type includes `slot` (such as `title: str | slot | none = none`), callers can pass it either as a short attribute (`title="..."`) or as `<x-slot:title>...</x-slot:title>`. Passing both is an error.

### Extra attributes (`attrs`)

Any attribute not declared in `{% props %}` goes into `attrs`:

- `{{ attrs }}` prints the attributes, always escaped for quoted HTML attributes.
- `attrs.merge(class="btn", role="button")` returns a new attribute bag: `class` values concatenate (defaults first, caller classes after), `style` values join with `; `, and caller values win for every other attribute. You can also pass a map for hyphenated names: `attrs.merge({"aria-live": "polite"})`.
- `attrs.without("id", "class")` and `attrs.only("hx-post", "hx-target")` return filtered bags.
- `attrs.get("id")` and `attrs.has("disabled")` inspect individual attributes.

Boolean `true` renders as presence (`disabled`) and `false` or `none` is omitted, except on `aria-*`, `data-*`, `draggable`, `contenteditable`, `spellcheck`, and `translate`, where `"true"` and `"false"` are always kept.

### Scope, caching, and static checks

Components run in an isolated scope: they see only their declared props, `slot`, `slots`, `attrs`, template functions (`url`, `static`, `_`, filters), and the active locale (`locale`, `LANGUAGE_CODE`, `LANGUAGE_BIDI`). Parent template variables, `user`, `messages`, and `csrf_input` don't leak in implicitly — pass them as props or inside a slot.

Because slots and attributes can contain per-visitor CSRF tokens, `slot`, `slots`, and `attrs` are refused inside `{% cache %}`. Any component that uses `slot`, `slots`, or `attrs` (including the built-in `ui:` components) therefore cannot be rendered inside a `{% cache %}` block.

You can also render any component directly from Blood by passing a `Context` struct whose fields supply its props:

```blood
@derive(djugular.templatelet.Context)
struct ButtonProps {
    variant: str = "primary"
    disabled: bool = false
}

fn button_fragment() -> str needs { djugular.templatelet.Templates } fails { djugular.templatelet.Error } {
    djugular.templatelet.render("components/button.html", ButtonProps { variant: "danger" })?
}
```

`blood run -- check --json` checks all project and app templates statically for unknown components, missing required props, invalid choice literals, near-miss prop typos, and syntax errors. In tests, call `djugular.testing.check_templates()` (or `djugular.templatelet.check_templates()`).

## What djugular adds

In a djugular project, every template also has:

| | |
|---|---|
| `url("camp:detail", incident.id)` | [The address of a view](views.md#link-to-a-view) |
| `static("camp/style.css")` | [The address of a static file](project.md#static-files) |
| `csrf_input`, `csrf_token` | [The hidden field every form needs](middleware.md#csrf), and the token alone |
| `user`, `messages` | [Who's logged in](auth.md), and [what to tell them](auth.md#messages) |
| `vite_asset("frontend/app.tsx")` | [Scripts and styles built by Vite](project.md#build-scripts-and-styles-with-vite) |
| `_("Missing")` and `{% trans %}` | [Translation](ribosome.md) |
| `{% cache "noticeboard", 300, user.id, tags=["incidents"] %}` | [Part of a page, kept for later](cache.md#cache-parts-of-a-template) |

The rest works in any program that uses templatelet. These filters come from Django, because Jinja has none like them:

| For | Filters |
|---|---|
| Dates | `date`, `time`, `timesince`, `timeuntil` |
| Text | `linebreaks`, `linebreaksbr`, `slugify`, `truncatewords` |
| Numbers | `floatformat`, `pluralize` |
| Everything else | `yesno`, `json_script` |

They do what [Django's guide](https://docs.djangoproject.com/en/6.1/ref/templates/builtins/#built-in-filter-reference) says, but take their arguments in parentheses: `{{ incident.explained_at|date("j F Y") }}`. Times are in UTC.

## Say where templates live

`render` needs `djugular.templatelet.Templates`. Provide it once, in `main`:

```blood
provide { djugular.templatelet.Dir("templates") } {
    let html = incident_page()?
}
```

For more control, use `Engine`:

```blood
let options = djugular.templatelet.Options {
    dirs: ["templates", "vendor/templates"]
    strict: true
    debug: true
}
provide { djugular.templatelet.Engine(options) } {
    let html = incident_page()?
}
```

- **`dirs`** are searched in order.
- **`strict`** makes [a missing variable](#handle-errors) an error.
- **`debug`** reads templates again on every render, so you see your edits. With it off, each one is parsed once.

## Add a filter, a function or a test

Each is a Blood function, and the name you give it is its name in a template. A filter takes the value and its arguments, a function takes only arguments, and a test answers yes or no:

```blood
/// `{{ name|scream }}` or `{{ name|scream(end="?") }}`
@derive(djugular.templatelet.Filter)
fn scream(value: djugular.templatelet.Value, args: djugular.templatelet.Args) -> djugular.templatelet.Value {
    let end = match args.get(0, "end") {
        .Some(e) => e.to_text()
        .None => "!"
    }
    .Str { value: "${value.to_text()}$end" }
}

/// `{{ greeting(user.username) }}`
@derive(djugular.templatelet.Function)
fn greeting(args: djugular.templatelet.Args) -> djugular.templatelet.Value {
    let name = args.get(0, "name") ?? .Str { value: "you" }
    .Str { value: "Hello, ${name.to_text()}. We found your flashlight." }
}

/// `{% if counselor.name is missing %}`
@derive(djugular.templatelet.Test)
fn missing(value: djugular.templatelet.Value, _args: djugular.templatelet.Args) -> bool {
    value.to_text() == "Robin"
}

pub bundle Extras = { scream.Filter, greeting.Function, missing.Test }
```

`args.get(0, "end")` finds an argument by its place or by its name, so both `scream("?")` and `scream(end="?")` work.

Each `@derive` makes a layer, such as `scream.Filter`, and a bundle gives several one name. Provide them after your templates:

```blood
provide { djugular.templatelet.Dir("templates"), Extras } {
    let html = incident_page()?
}
```

In a djugular project, that's in [`main`](project.md). Every template can use them, with nothing to load. One with the same name as a built-in replaces it.

What a filter or a function returns is escaped unless it's `.Safe`.

They can use the database, the clock, or anything else you provide before them. Say so with `needs`, as in any function:

```blood
/// `{{ unexplained() }}`
@derive(djugular.templatelet.Function)
fn unexplained(_args: djugular.templatelet.Args) -> djugular.templatelet.Value needs { djugular.hemorm.Db } {
    let count = Incident.objects().filter { i => i.status.eq(.Unexplained) }.count() ?? 0
    .Int { value: count.to_i64() }
}
```

A query in a template is easy to lose track of, and in a loop it runs every time around. If only one page needs it, work it out in the view.

## Handle errors

`render` fails with a `djugular.templatelet.Error`:

```blood
let html = try { incident_page()? } catch {
    djugular.templatelet.Error.TemplateDoesNotExist { name } => "no template called $name"
    djugular.templatelet.Error.TemplateSyntaxError { template, line, message } => "$template, line $line: $message"
    djugular.templatelet.Error.VariableDoesNotExist { name, template, line } => "$template, line $line: $name isn't there"
    djugular.templatelet.Error.Unreadable { name, reason } => "couldn't read $name: $reason"
}
```

A variable that isn't there renders as nothing, as in Jinja. Asking for something inside it, such as `{{ gone.name }}`, is an error. With `strict` on, so is the variable itself, unless you say what to use instead with `{{ gone|default("nobody") }}` or check it with `{% if gone is defined %}`.

## Test a template

Provide templates from memory, and no files are needed:

```blood
test "names are escaped" {
    provide { djugular.templatelet.Memory([("incident.html", "<h1>{{ name }}</h1>")]) } {
        assert djugular.templatelet.render("incident.html", Counselor { name: "<Robin>" })? == "<h1>&lt;Robin&gt;</h1>"
    }
}
```

In `Memory` it's always midnight on 1 January 2026, and `random` and `lipsum` always make the same choices. So `timesince` and the others give the same answer every time.

## Differences from Jinja

- **Values are always escaped.** Jinja leaves that off until you turn it on.
- **No Python methods.** `{{ name.upper() }}` is `{{ name|upper }}`, and `counselors.items()` is `counselors|items`. Your own structs' methods can't be called either: work the value out first and put it in the struct.
- **No `%` formatting,** as in `{{ "%s screams" % count }}`. Use the `format` filter, `{{ "%s screams"|format(count) }}`, or join text with `~`: `{{ count ~ " screams" }}`.
- **Macros take only the arguments they name.** There's no `varargs` or `kwargs`.
- **An unloaded row is an error,** not a query you didn't mean to make.
- **The keys of a map are text.** `{1: "canoe"}` and `{"1": "canoe"}` are the same map.
- **Whole numbers have a limit,** a little over 9 quintillion. Going past it is an error.
- **No extensions.** Add functions instead.

Where Jinja and [MiniJinja](https://docs.rs/minijinja/latest/minijinja/), its author's version for Rust, disagree, templatelet does what MiniJinja does. The exception is `lipsum`, which makes HTML paragraphs unless you say `html=false`, as in Jinja.

## Coming from Django's templates

Inheritance, `include`, `if`, `for` and `{{ incident.title }}` look the same. This doesn't:

| Django | Jinja |
|---|---|
| `{{ day\|date:"j F Y" }}` | `{{ day\|date("j F Y") }}` |
| `{% url "camp:detail" incident.id %}` | `{{ url("camp:detail", incident.id) }}` |
| `{% static "camp/style.css" %}` | `{{ static("camp/style.css") }}` |
| `{% csrf_token %}` | `{{ csrf_input }}` |
| `{% load camp_extras %}` | Nothing. It's there already |
| `{% for %} .. {% empty %}` | `{% for %} .. {% else %}` |
| `{{ explanation\|default:"unexplained" }}` | `{{ explanation\|default("unexplained", true) }}` |
| `{{ forloop.counter }}` | `{{ loop.index }}` |
| `{% cycle "odd" "even" %}` | `{{ loop.cycle("odd", "even") }}` |
| `{{ block.super }}` | `{{ super() }}` |
| `{{ weapons.0 }}` | `{{ weapons[0] }}` |
| `{% partialdef noticeboard inline %}` | `{% block noticeboard %}` |
| `{% comment %}` | `{# .. #}`, over as many lines as you like |
| `{% verbatim %}` | `{% raw %}` |

Jinja also has what Django leaves out on purpose: `{% set %}`, macros, arithmetic, and calling a function with arguments.
