# dj-inertiajs

An agent's notes from 2026-12-23, after [Josh pointed to it](2026-12-23-josh-dj-inertiajs.md). [dj-inertiajs](https://github.com/joshuadavidthomas/dj-inertiajs) at `22ff65342fc3f5e86669245201193f8fe5248e60`, MIT, Josh's fork of inertia-django 2.0.0. Not on PyPI. Read: the source, the README, the changelog, the upgrade guide and the partial reload guide.

> This package breaks inertia-django's API on purpose, so that it follows Django's conventions instead of the Laravel adapter's.

## The API

| | |
|---|---|
| Settings | One `INERTIA` dict: `LAYOUT`, `VERSION` (a string or a function), `JSON_ENCODER`, `ENCRYPT_HISTORY`, `SHARED_PROPS`, `FORM_ERRORS`, `SSR` |
| Layout | Any template, with `{% inertia_head %}` and `{% inertia_body %}`. A view can pick another with `template_name`. It gets the page as `page`, and `template_data` |
| Props | One `Prop(value, ..)` with `optional`, `defer`, `always`, `group`, `rescue`, `merge`, `prepend`, `deep_merge`, `match_on`, `scroll`, `once`, `key`, `expires_at`, `fresh` |
| Shared props | Functions listed in `SHARED_PROPS`, "like template context processors". Later ones override earlier ones, and the view overrides them all |
| Errors | `set_errors(request, form)`, then an ordinary `redirect` |
| The request | `request.inertia`, "like django-htmx's `request.htmx`" |
| Redirects | `redirect(.., preserve_fragment=True)`, and `InertiaLocation(url)` |
| History | `encrypt_history` on the page, and `clear_history(request)` |
| Models | Not sent unless they name their fields |
| Tests | `response.inertia` has `component`, `props`, `url`, `version` and `data`. Assertions take the response |

## Rules worth keeping

- `Prop` refuses options that would do nothing: more than one of `optional`, `defer` and `always`; `group` or `rescue` without `defer`; `merge` with `prepend`; `deep_merge` with either; `scroll` with `prepend` or `deep_merge`; `match_on` without merging; `key`, `expires_at` or `fresh` without `once`.
- A callable that isn't in a `Prop` is sent with the page, and skipped when a partial reload doesn't ask for it.
- `only` and `except` take paths, such as `user.name`. `always` beats both.
- A partial reload for another component is treated as a first load.
- Errors keep the first message for each field, under `"__all__"` for the whole form and `"sports.1.name"` in a formset. They're sent on partial reloads too.
- What waits for the next page (errors, a cleared history, a kept fragment) is one value in the session. If the browser has to reload for a new version, it's put back, and so are messages.
- That 409 sends `X-Inertia-Version` as well.
- `InertiaLocation` is an ordinary redirect when a browser loads the page itself.
- The `XSRF-TOKEN` cookie is set only on Inertia's answers, or to replace a stale one after a login. Setting it everywhere would add `Vary: Cookie` everywhere.

There are 183 tests, and [a small frontend](https://github.com/joshuadavidthomas/dj-inertiajs/tree/22ff65342fc3f5e86669245201193f8fe5248e60/tests/v3_frontend) that checks it with the real client in Playwright.

## A problem: forms sent as JSON

Inertia's client sends a form as JSON unless it has files in it ([`@inertiajs/core` 3.12.0](https://github.com/inertiajs/inertia)). Django's `request.POST` is empty for JSON. The README's example is `EventForm(request.POST)`, and nothing in the package or its docs mentions this.

Tried with Django 6.1.4, with that view. `{"title": "Hello"}` sent as a form is saved. Sent as JSON, it's redirected back with "This field is required." The package's own test posts a form, so it passes.
