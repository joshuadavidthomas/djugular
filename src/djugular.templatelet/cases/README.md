# Cases

Templates, what goes into them, and what they should render. `blood test` checks that templatelet does the same.

- `minijinja.json` is [MiniJinja 3.1.0's own tests](https://github.com/mitsuhiko/minijinja/tree/92956d06cd6a423a7669e87a2401453d3edeade1/minijinja/tests), under [its license](LICENSE-minijinja). Left out are `debug()`, line statements, 128-bit integers and iterators that can only be read once, which templatelet doesn't have.
- `django.json` has Django 6.1.4's own tests for the filters that come from it, so it's under [Django's license](../../../LICENSE-django). The templates are rewritten in Jinja. Left out are the ones about time zones, because templatelet's times are always in UTC.
- `jinja.json` was written for templatelet, and its results come from Jinja 3.1.6, with quotes escaped the way Django does it.

A case has a `source` and its `context`, and sometimes other `templates`, the `block` to render, `strict`, or `autoescape`. It ends in what's `expected` or in an `error`. Where templatelet differs on purpose, `changed` says why, and the result is templatelet's.

A value that JSON has no type for is an object with one key: `{"$safe": "<b>"}` for safe text, and `{"$date": …}`, `{"$datetime": …}` or `{"$time": …}` in ISO format.
