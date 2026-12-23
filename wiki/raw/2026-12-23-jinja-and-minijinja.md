# Jinja 3.1.6 and MiniJinja 3.1.0

A stub for two projects an agent read on 2026-12-23. Links go to the commits that were read.

- **[Jinja](https://github.com/pallets/jinja/tree/15206881c006c79667fe5154fe80c01c65410679)** 3.1.6, in Python. BSD 3-Clause.
- **[MiniJinja](https://github.com/mitsuhiko/minijinja/tree/92956d06cd6a423a7669e87a2401453d3edeade1)** 3.1.0, in Rust, by Jinja's original author. Apache-2.0.

## Jinja without Python

[COMPATIBILITY.md](https://github.com/mitsuhiko/minijinja/blob/92956d06cd6a423a7669e87a2401453d3edeade1/COMPATIBILITY.md) lists how MiniJinja differs from Jinja. It has all of Jinja's block tags. What's different comes mostly from the values:

> The biggest differences between MiniJinja and Jinja2 stem from the different runtime environments. Jinja2 leaks out a lot of the underlying Python engine whereas MiniJinja implements its own runtime data model.

- No Python methods. `x.items()` is `x|items`.
- No `"string" % variable`.
- Macros have no `varargs` or `kwargs`.
- `include` has no `with context` or `without context`.
- Some filters are missing, such as `xmlattr` and `urlize`.

## Tests

[minijinja/tests/inputs](https://github.com/mitsuhiko/minijinja/tree/92956d06cd6a423a7669e87a2401453d3edeade1/minijinja/tests/inputs) holds 230 files, most of them a template with its values as JSON above it. What each should render, or the error it should give, is saved in `tests/snapshots`. About 80 of them are errors.

## Jinja in Django

Django can use Jinja as well as its own language. [Its guide](https://docs.djangoproject.com/en/6.1/topics/templates/#django.template.backends.jinja2.Jinja2) says every template gets `request`, `csrf_input` and `csrf_token`, and its example adds two functions, `static` and `url`.

## A cache tag

Jinja's docs have [an example extension](https://github.com/pallets/jinja/blob/15206881c006c79667fe5154fe80c01c65410679/docs/examples/cache_extension.py) for keeping part of a page: `{% cache %}`, a name, and then how long.
