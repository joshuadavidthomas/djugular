# Roadmap

What to build next. Update it in the same commit as the code.

## Now: the docs

Josh wants the API right in the README and docs before any code ([source](sources/2026-12-23-josh-docs-first.md)).

- [x] Draft the [README](../README.md) and the docs for [templatelet](../docs/templatelet.md), [hemorm](../docs/hemorm.md) and [bloodline](../docs/bloodline.md), with every example type-checked.
- [x] Draft the rest: a [tutorial](../docs/tutorial.md), views, middleware, forms, users, the admin, projects, testing and the smaller parts. Josh [agreed to the main choices](sources/2026-12-23-josh-whole-framework.md#what-josh-decided).
- [ ] Josh reviews the API.

## Next: templatelet

Josh agreed to start here ([source](sources/2026-12-23-josh-port-shape.md)). The steps are an agent's proposal:

- [x] Settle where [Django's license](what-djugular-is.md#license) goes. The next steps copy templates out of Django's tests.
- [ ] Pin Blood's version, and set up the project so `blood test` runs.
- [ ] Write the script that [saves results from Django](testing-against-django.md#proposed-setup).
- [ ] Check the docs' examples against the real packages in the tests, replacing [the stubs](raw/2026-12-23-blood-api-probes-2.md#how-the-docs-were-checked).
- [ ] Lexer and parser: text, `{{ }}`, `{% %}`, `{# #}`, and syntax errors with a line number.
- [ ] The [value type](parts/templatelet.md#what-blood-changes), variable lookups, autoescaping and the first few filters.
- [ ] `if`, `for`, `with` and `comment`.
- [ ] `include`, `extends` and `block`, with a file loader.
- [ ] The remaining built-in tags and filters. `url`, `csrf_token` and `csp_nonce_attr` wait for the parts of djugular they need.

## Later

hemorm, bloodline, views and forms, in an order Josh hasn't set. bloodline compares models, so it needs at least hemorm's model definitions.

[The admin](parts/admin.md) comes after the first version. Josh hasn't said what else that version leaves out.

## Open

- **What the first version holds,** besides leaving out the admin.
- **What follows templatelet:** hemorm, or enough HTTP to serve a page?
