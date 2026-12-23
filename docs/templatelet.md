# templatelet

> [!WARNING]
> This describes templatelet as it should be. So far it has:
>
> - **Tags:** `autoescape`, `block`, `comment`, `extends`, `for`, `if`, `include`, `load`, `verbatim` and `with`
> - **Filters:** `default`, `default_if_none`, `escape`, `join`, `length`, `lower`, `safe` and `upper`
>
> Your own filters and tags work too. Any other built-in is a syntax error for now, and templates are read again on every render, even with `debug` off.

templatelet is Django's template language. The syntax, tags and filters are the same, so Django's guides to [the language](https://docs.djangoproject.com/en/6.1/ref/templates/language/) and its [built-in tags and filters](https://docs.djangoproject.com/en/6.1/ref/templates/builtins/) apply here too. This page covers what's different: how you give a template its values, and how you add your own filters and tags.

In a view, use [`djugular.render`](views.md#answer-it). It does what this page describes and gives you a response.

## Render a template

A template's values come from a struct that derives `templatelet.Context`:

```blood
@derive(templatelet.Context)
struct Author {
    name: str
}

@derive(templatelet.Context)
struct PostDetail {
    title: str
    author: Author
    tags: Vec<str>
    subtitle: Option<str> = .None
}

fn post_page() -> str needs { templatelet.Templates } fails { templatelet.Error } {
    templatelet.render("blog/post_detail.html", PostDetail {
        title: "Hello"
        author: Author { name: "Ada" }
        tags: ["blood", "web"]
    })?
}
```

```html
<h1>{{ title }}</h1>
<p>by {{ author.name }}</p>
{% for tag in tags %}<a href="/tags/{{ tag|urlencode }}/">{{ tag }}</a>{% endfor %}
```

A field can be a `bool`, a number, a `str`, a `std.time.Timestamp`, a [model](hemorm.md), a [form](intake.md), another struct that derives `templatelet.Context`, or a `Vec` or `Option` of any of those. `.None` in Blood is `None` in the template.

A template never runs a query. `{{ post.author.username }}` works when the view loaded the author with [`select_related`](hemorm.md#follow-a-foreign-key), and is an error when it didn't. `{{ post.author_id }}` always works.

Values are escaped, as in Django. For HTML you trust, use the `safe` filter in the template or a `templatelet.Safe` field in the struct.

## Say where templates live

`render` needs `templatelet.Templates`. Provide it once, in `main`:

```blood
provide { templatelet.Dir("templates") } {
    let html = post_page()?
}
```

For more control, use the options Django's `Engine` takes:

```blood
let options = templatelet.Options {
    dirs: ["templates", "vendor/templates"]
    libraries: [("blog_extras", blog_extras())]
    string_if_invalid: "MISSING"
    debug: true
}
provide { templatelet.Engine(options) } {
    let html = post_page()?
}
```

With `debug` on, templates are read again on every render, so you see your edits. With it off, each one is parsed once.

## Write a filter

A filter is a function that takes the value and the optional argument:

```blood
/// `{{ name|shout:"?" }}`
fn shout(value: templatelet.Value, arg: Option<templatelet.Value>) -> templatelet.Value {
    let end = match arg {
        .Some(a) => a.to_text()
        .None => "!"
    }
    .Str { value: "${value.to_text()}$end" }
}

pub fn blog_extras() -> templatelet.Library {
    let library = templatelet.Library.new()
    library.filter("shout", shout)
    library.simple_tag("greeting", greeting)
    library
}
```

In a djugular project, give the library to your app instead of `libraries`: put `library: blog_extras()` in [`djugular.App`](project.md#apps), and it's loaded by the app's name.

Load it in a template:

```html
{% load blog_extras %}
{{ name|shout }}
```

## Write a tag

A simple tag takes its arguments as values, and its result is escaped unless it is `.Safe`:

```blood
/// `{% greeting user.name %}`
fn greeting(args: Vec<templatelet.Value>) -> templatelet.Value {
    let name = args.get(0) ?? .Str { value: "you" }
    .Str { value: "Hello, ${name.to_text()}" }
}
```

Filters and tags can't use the database, the clock or anything else a function has to declare with `needs`. Get those values in the view and pass them in.

## Handle errors

`render` fails with a `templatelet.Error`:

```blood
let html = try { post_page()? } catch {
    templatelet.Error.TemplateDoesNotExist { name } => "no template called $name"
    templatelet.Error.TemplateSyntaxError { template, line, message } => "$template, line $line: $message"
    templatelet.Error.VariableDoesNotExist { name } => "$name isn't there"
    templatelet.Error.Unreadable { name, reason } => "couldn't read $name: $reason"
}
```

A variable that isn't there usually isn't an error. As in Django, it renders as `string_if_invalid`, which is empty unless you change it. It is an error as the argument of a filter: `{{ title|default:fallback }}` needs a `fallback`.

## Test a template

Provide templates from memory, and no files are needed:

```blood
test "the title is escaped" {
    provide { templatelet.Memory([("post.html", "<h1>{{ name }}</h1>")]) } {
        assert templatelet.render("post.html", Author { name: "<Ada>" })? == "<h1>&lt;Ada&gt;</h1>"
    }
}
```

## Differences from Django

- **Templates don't call methods.** `{{ user.get_full_name }}` looks for a field with that name. Work the value out first and put it in the struct.
- **An unloaded row is an error,** not a query you didn't mean to make.
- **No `stringformat` or `pprint`.** Both are about how Python prints things.
- **Lists and maps print like JSON,** not like Python: `["a", 1]`, not `['a', 1]`.
- **Some characters change case differently.** `{{ "ß"|upper }}` is `ß` here and `SS` in Django.
- **Templates can include each other 100 deep.** Django stops when Python does.
