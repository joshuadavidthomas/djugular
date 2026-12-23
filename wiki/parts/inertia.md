# Inertia

React, Vue and Svelte pages without an API: what inertia-django and django-vite do for Django.

## In the framework today

Nothing is built yet. [React, Vue and Svelte pages](../../docs/inertia.md) and [Vite](../../docs/project.md#build-scripts-and-styles-with-vite) draft the API.

## Direction

Josh [wants it built in](../sources/2026-12-23-josh-inertia.md), as it is in Laravel's Rust and Go frameworks, and [pointed to dj-inertiajs](../sources/2026-12-23-josh-dj-inertiajs.md) for the API. A new project [starts with templates](../sources/2026-12-23-josh-inertia-choices.md), where both Laravel ports start with React. Proposed: make Inertia one command away, once there's a command to start a project. The rest is an agent's draft:

- **A page is a struct,** and its component is named above it. Both Laravel ports take a loose list of props first and a struct second. Here there's only the struct, as with a template's context.
- **A page can't send a model.** Its fields have to be JSON, and models aren't, so nothing reaches the browser unless somebody wrote it down. inertia-django sends every editable field except `password`.
- **The same derive writes the TypeScript type,** which [neither Laravel guide has](../raw/2026-12-23-inertia.md#laravels-two-ports).
- **Forms are intake's.** `Request.post()` has to read JSON, because [that's how Inertia sends them](../raw/2026-12-23-dj-inertiajs.md#a-problem-forms-sent-as-json).
- **Nothing to add to middleware.** `render` handles what a stale browser needs, `djugular.Middleware()` answers with a 303 where Inertia needs one, and it takes the CSRF token under Inertia's name as well as Django's.
- **Vite works without Inertia,** with django-vite's tag names, for people who only want Tailwind or TypeScript.
- **No joke in the name.** People will search for Inertia.

## From dj-inertiajs

Josh's package [follows Django where inertia-django follows Laravel](../raw/2026-12-23-dj-inertiajs.md), so the docs use its names and behavior wherever Blood allows:

| The same | Different |
|---|---|
| The layout, `{% inertia_head %}`, `{% inertia_body %}`, `page` in the layout | `layout` and `layout_data` where it has `template_name` and `template_data` |
| All of a `Prop`'s options | They're on the field, because Blood can't keep a function in a struct. A path is `merge: true, at: "items"`, and `expires_at` is `expires_in`, because an option there has one type and can't be a date |
| Refusing options that do nothing | When it compiles, not when the view runs |
| One place for settings | `djugular.inertia.Config(layout: ..)` in `main`, so leaving out the layout or misspelling a setting doesn't compile. Its checks for those aren't needed |
| `set_errors(form)` and an ordinary redirect, with `__all__` | |
| Shared props that work like context processors | Layers, since a list can't hold functions that use the database |
| `Request.inertia()`, next to `Request.htmx()` | An `Option`, because Blood has no truthy objects |
| `preserve_fragment` on `redirect`, `encrypt_history` on the page, `clear_history` | Logging out clears the history without being asked, which [Josh agreed to](../sources/2026-12-23-josh-inertia-choices.md) |
| `component`, `props`, `url`, `version` and `data` in tests | `djugular.testing.inertia(response)`, since `http.Response` is Blood's |

Left out: class-based views, the `@inertia` decorator, and changing a response before it's rendered, which Blood has no equivalent of; `JSON_ENCODER`, because a type says how it becomes JSON; and `FORM_ERRORS`.

## What Blood changes

- **A prop that loads later isn't a stored function.** Blood can't keep a closure, so Artery gives each prop a name and has one function that looks them all up. But the request already says which props the browser wants, so `props.witnesses.load(|| { .. })` can decide on the spot. The name is checked when it compiles. [Tested](../raw/2026-12-23-inertia.md#tried-in-blood-0019).
- **Setting it up is checked.** A view that renders a page `needs { djugular.Inertia }`, so forgetting the layout in `main` doesn't compile.
- **The pages are listed by hand** in the app, like models, because a derive can't see every type. `check` and `typescript` need the list.

## In other ports

[Artery's package](../raw/2026-12-23-inertia.md#artery) has the protocol in Blood, about 800 lines, under MIT. Proposed: start from its header rules and its tests, and keep its notice.

## Checking it

Proposed: start from [dj-inertiajs's rules](../raw/2026-12-23-dj-inertiajs.md#rules-worth-keeping) and its tests, saved as cases the way templatelet [does with Django's](../testing-against-django.md), and run its Playwright frontend against djugular. [Inertia's own advice](../raw/2026-12-23-inertia.md#the-protocol) is the same, with inertia-laravel's tests and the demo app.

## Next

Not in the docs yet:

- **Live props,** which refresh when something changes. They need [pages that update themselves](../packages.md#next) first.
- **Checking a form as it's filled in.** Inertia calls it Precognition. When a request only asks for a check, `form.clean()` could find nothing to save and `set_errors(form)` could send the errors, so no view would change.
- **Links in TypeScript.** `Incidents.Url` could be written out next to the types, so a link from a component to a view that isn't there fails too.
- **Inertia's DevTools.** Laravel for Go records requests for the browser extension. [vitals](vitals.md) could do the same.

## Open

- **Every message for a field.** dj-inertiajs can send them all with `FORM_ERRORS`. The docs send the first. Proposed: leave it until somebody needs it.
- **Errors in formsets,** once intake [has them](intake.md#open). dj-inertiajs uses `sports.1.name`.
- **Django's login pages as components,** or only as templates. The docs say nothing. Proposed: templates, and a guide to replacing them.
- **Uploads.** Inertia sends files as multipart, which [Blood's `http` doesn't read](../blood.md#what-it-gives-djugular). The same is true of ordinary forms.
- **Names in TypeScript.** `explained_at` stays as it is, where JavaScript would have `explainedAt`. Proposed: leave them alone.
