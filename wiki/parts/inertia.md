# Inertia

React, Vue and Svelte pages without an API: what inertia-django and django-vite do for Django.

## In the framework today

Nothing is built yet. [React, Vue and Svelte pages](../../docs/inertia.md) and [Vite](../../docs/project.md#build-scripts-and-styles-with-vite) draft the API.

## Direction

Josh [wants it built in](../sources/2026-12-23-josh-inertia.md), as it is in Laravel's Rust and Go frameworks. The rest is an agent's draft:

- **A page is a struct,** and its component is named above it. Both Laravel ports take a loose list of props first and a struct second. Here there's only the struct, as with a template's context.
- **A page can't send a model.** Its fields have to be JSON, and models aren't, so nothing reaches the browser unless somebody wrote it down. inertia-django sends every editable field except `password`.
- **The same derive writes the TypeScript type,** which [neither Laravel guide has](../raw/2026-12-23-inertia.md#laravels-two-ports).
- **Forms are intake's.** `djugular.inertia.back(form)` is the only new part.
- **Nothing to add to middleware.** `render` handles what a stale browser needs, `djugular.Middleware()` answers with a 303 where Inertia needs one, and it takes the CSRF token under Inertia's name as well as Django's.
- **Vite works without Inertia,** with django-vite's tag names, for people who only want Tailwind or TypeScript.
- **No joke in the name.** People will search for Inertia.

## What Blood changes

- **A prop that loads later isn't a stored function.** Blood can't keep a closure, so Artery gives each prop a name and has one function that looks them all up. But the request already says which props the browser wants, so `props.witnesses.load(|| { .. })` can decide on the spot. The name is checked when it compiles. [Tested](../raw/2026-12-23-inertia.md#tried-in-blood-0019).
- **Setting it up is checked.** A view that renders a page `needs { djugular.Inertia }`, so forgetting the root template in `main` doesn't compile.
- **The pages are listed by hand** in the app, like models, because a derive can't see every type. `check` and `typescript` need the list.

## In other ports

[Artery's package](../raw/2026-12-23-inertia.md#artery) has the protocol in Blood, about 800 lines, under MIT. Proposed: start from its header rules and its tests, and keep its notice.

## Checking it

Proposed, and both are [Inertia's own advice](../raw/2026-12-23-inertia.md#the-protocol): save cases from inertia-laravel's tests, the way templatelet [does with Django's](../testing-against-django.md), and run the demo app's frontend against djugular.

## Next

Not in the docs yet:

- **Live props,** which refresh when something changes. They need [pages that update themselves](../packages.md#next) first.
- **Checking a form as it's filled in.** Inertia calls it Precognition. When a request only asks for a check, `form.clean()` could find nothing to save and `back(form)` could send the errors, so no view would change.
- **Links in TypeScript.** `Incidents.Url` could be written out next to the types, so a link from a component to a view that isn't there fails too.
- **Inertia's DevTools.** Laravel for Go records requests for the browser extension. [vitals](vitals.md) could do the same.

## Open

- **What a new project starts with:** templates, or React as both Laravel ports do. Proposed: templates, with Inertia one command away once there's a command to start a project.
- **Django's login pages as components,** or only as templates. The docs say nothing. Proposed: templates, and a guide to replacing them.
- **Uploads.** Inertia sends files as multipart, which [Blood's `http` doesn't read](../blood.md#what-it-gives-djugular). The same is true of ordinary forms.
- **Names in TypeScript.** `explained_at` stays as it is, where JavaScript would have `explainedAt`. Proposed: leave them alone.
