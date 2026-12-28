# Translation

> [!WARNING]
> ribosome isn't built yet. This page describes the plan.

ribosome is translation (internationalization). It uses Django's translation files, so a `.po` file you already have still works.

Mark text in Blood with `gettext`:

```blood
fn roll_call(count: u64) -> str needs { djugular.Web } {
    let title = djugular.ribosome.gettext("Missing counselors")
    let detail = djugular.ribosome.ngettext("One missing", "Several missing", count)
    "$title: $detail"
}
```

And in templates with `_` and `{% trans %}`, as in [Jinja](https://jinja.palletsprojects.com/en/stable/templates/#i18n):

```html
<h1>{{ _("Missing counselors") }}</h1>
{% trans n=missing|length %}{{ n }} counselor is missing{% pluralize %}{{ n }} counselors are missing{% endtrans %}
```

Then:

1. List the `languages` you support in your [settings](project.md#settings).
2. `blood run -- makemessages -l es` collects the text into `locale/es/LC_MESSAGES/django.po`.
3. Translate that file.
4. `blood run -- compilemessages` gets it ready to use.

Each visitor gets the language in their `django_language` cookie, or the first one their browser asks for that you support, or your `language`.

`gettext` needs a request to know the language. Text in a model, such as a `label`, is translated when it's shown.
