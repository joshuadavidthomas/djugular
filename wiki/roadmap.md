# Roadmap

What to build next. Update it in the same commit as the code.

## Now: the docs

Josh wants the API right in the README and docs before any code ([source](sources/2026-12-23-josh-docs-first.md)).

- [x] Draft the [README](../README.md) and the docs for [templatelet](../docs/templatelet.md), [hemorm](../docs/hemorm.md) and [bloodline](../docs/bloodline.md), with every example type-checked.
- [x] Draft the rest: a [tutorial](../docs/tutorial.md), views, middleware, forms, users, the admin, projects, testing and the smaller parts. Josh [agreed to the main choices](sources/2026-12-23-josh-whole-framework.md#what-josh-decided).
- [x] Move the README and tutorial to [the summer camp](what-djugular-is.md#theme).
- [x] Move the other pages, and make all of them [darker](sources/2026-12-23-josh-dark-and-intake.md).
- [x] Draft [the first packages](packages.md#first): [JSON APIs](../docs/api.md), [feature flags](../docs/flags.md), `.env` files, CORS, static files, social login, cloud storage, schedules and htmx.
- [x] Draft [Inertia](../docs/inertia.md) and [Vite](../docs/project.md#build-scripts-and-styles-with-vite), which Josh [asked for](sources/2026-12-23-josh-inertia.md), and match [dj-inertiajs](parts/inertia.md#from-dj-inertiajs).
- [x] Name the admin [morgue](../docs/morgue.md) and background tasks [drip](../docs/drip.md), and draft [vitals](../docs/vitals.md) and [specimens](../docs/specimens.md).
- [ ] Josh reviews the API.

## Next: templatelet

Josh agreed to start here ([source](sources/2026-12-23-josh-port-shape.md)). The steps are an agent's proposal:

- [x] Settle where [Django's license](what-djugular-is.md#license) goes. The next steps copy templates out of Django's tests.
- [x] Set up the project so `blood test` runs.
- [ ] Pin Blood's version.
- [x] Start the tests with [39 saved cases](testing-against-django.md#after-the-move-to-jinja). Josh [agreed to these](sources/2026-12-23-josh-no-python.md), and to no Python in the project.
- [x] Save cases [from Django's own template tests](testing-against-django.md#how-much-can-be-saved), by [running Django outside the project](testing-against-django.md#how-it-works).
- [ ] As each real package is built, check the docs' examples against it and delete [its stub](../src/stubs/README.md). Done for templatelet, and for the parts of djugular that are built.
- [x] Lexer and parser: text, `{{ }}`, `{% %}`, `{# #}`, and syntax errors with a line number.
- [x] The [value type](parts/templatelet.md#what-blood-changes), variable lookups, autoescaping and the first few filters.
- [x] `if`, `for`, `with` and `comment`.
- [x] `include`, `extends` and `block`, with a file loader.
- [x] Move the docs, and the API for filters and functions, to [Jinja](parts/templatelet.md#direction).
- [x] Josh reviews [the choices in them](parts/templatelet.md#direction).
- [x] Save [MiniJinja's cases](testing-against-django.md#after-the-move-to-jinja), with its license.
- [x] Jinja's lexer and expressions: arithmetic, comparisons, calls, tests and whitespace control.
- [x] Its tags: `for` with `loop`, `set`, `macro`, `import`, `call`, `filter`, `raw`, and `super()` and `self` in blocks.
- [x] Its filters and tests, then the Django filters that stay.
- [x] Rendering one block by name.
- [x] Delete what only Django's language needs.
- [x] Keep parsed templates when `debug` is off.
- [x] `url` and `static`.
- [ ] `csrf_input`, `{% cache %}` and `{% trans %}`, once the parts of djugular they need are there.

## Then: serve a page

Josh agreed to build enough HTTP for this before the ORM ([source](sources/2026-12-23-josh-http-next.md)):

- [x] `djugular.Views`, the request, `render`, and pages for errors.
- [x] `Settings`, `manage()` and `runserver`.
- [x] `djugular.Middleware()`, as far as it goes without a database, and static files with `debug` on.
- [x] [An example site](../src/camp) that runs.
- [ ] CSRF, before any site takes a real `POST`.
- [ ] `collectstatic`, and static files with `debug` off.

## Later

hemorm, bloodline, intake and Inertia, in an order Josh hasn't set. Then drip, vitals and specimens. bloodline compares models, so it needs at least hemorm's model definitions.

After Django's own parts, [the packages everybody installs](packages.md#first), then [the next ones](packages.md#next), and eventually [a CMS](packages.md#a-cms). Josh hasn't set an order.

[The admin](parts/morgue.md) comes after the first version. Josh hasn't said what else that version leaves out.

## Open

- **What the first version holds,** besides leaving out the admin.
- **What follows serving a page:** Inertia, which needs little more than views, or hemorm?
