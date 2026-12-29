# Inertia

React, Vue and Svelte pages without an API: what inertia-django and django-vite do for Django.

## In the framework today

Pass 1 and Pass 2 are both built in [src/djugular/inertia/](../../src/djugular/inertia/) and [src/djugular/vite/](../../src/djugular/vite/), with all Inertia/Vite stubs removed from [tools/doctest/djugular/](../../tools/doctest/djugular/djugular.blood).

- **Vite runtime & static integration (`src/djugular/vite/assets.blood`, `process.blood`, `src/djugular/static.blood`):** `djugular.vite.Assets` (`.Managed`, `.External { url }`, `.BuildOnly`), `djugular.vite.Fake` (for Node-free Blood tests), `manifest.json` / `.vite/manifest.json` parsing with transitive CSS imports and asset versioning, `.djugular/vite.json` bridge writer + scaffolded `frontend/djugular-vite.mjs` (`djugular()`) plugin setting `base: "/__vite/"` in dev, `vite_head`/`vite_asset`/`vite_asset_url`/`vite_react_refresh` template helpers with CSP nonce support, and `static.blood` skipping double-hashing on manifest-listed outputs.
- **Managed Vite, `/__vite/*` proxy, HMR tunnel, SSR & `build` (`src/djugular/server.blood`, `manage.blood`, `vite/process.blood`):** `runserver` (in debug) auto-refreshes `frontend/djugular.ts` + `.djugular/vite.json` and supervises Vite via `std.sys.spawn_io` (`bunx`/`pnpm`/`npx` auto-detection, `own_group: true` teardown on Ctrl-C); `server.blood` splices `/__vite/*` HTTP requests via `http.PipeLane.Live` (`Outcome.Pipe` with a `LoopbackLookup` SSRF guard) and tunnels HMR WebSockets bidirectionally via `http.Outcome.Upgrade` + `http.Duplex`; `render_ssr` posts page JSON to dev (`/__inertia_ssr`) or prod SSR endpoints with graceful CSR fallback; `blood run -- build` runs TypeScript generation, `vite build` (+ `--ssr` when managed), and `collectstatic`.
- **Inertia protocol & schema-first validation (`src/djugular/inertia/protocol.blood`, `page_derive.blood`, `forms.blood`, `src/djugular/testing.blood`):** `@derive(djugular.inertia.Page)` (refusing `hemorm` model/relation fields and checking all prop option combinations at compile time), `Prop<T>` lazy loaders (`defer`, `group`, `optional`, `always`, `once`, `key`, `expires_in`, `merge`, `prepend`, `deep_merge`, `at`, `match_on`, `load_opt`), `Scroll<T>`, `Shared` layers, `validate<T>()` / `validate_to` / `check` / `check_to` with same-origin `Referer` validation (preventing open redirects), classic `intake.Form` + `set_errors` with JSON body parsing in `Request.post()`, `X-XSRF-TOKEN` + `XSRF-TOKEN` cookie support, `PUT`/`PATCH`/`DELETE` `302` -> `303`, `409 X-Inertia-Location` on version mismatch and `login_required()`, automatic `clearHistory` on logout when Inertia is active, `Vary: X-Inertia`, script-safe `data-page` escaping, and `djugular.testing.inertia` / `inertia_client` helpers.
- **Unified TypeScript (`src/djugular/api/typescript.blood`):** `blood run -- typescript [--check]` emits one `frontend/djugular.ts` combining `export type` Inertia page props (with `?` on `defer`/`optional` props), `SharedProps`, `FlashMessage`, Wayfinder-style typed `routes.*` helpers (with `.form()` for mutations), and the API client.

## Direction

Josh [wants it built in](../sources/2026-12-23-josh-inertia.md), as it is in Laravel's Rust and Go frameworks, [pointed to dj-inertiajs](../sources/2026-12-23-josh-dj-inertiajs.md) for the API, and asked to [integrate Vite instead of requiring two build chains](../sources/2026-12-27-josh-inertia-vite.md). A new project [starts with templates](../sources/2026-12-23-josh-inertia-choices.md), where both Laravel ports start with React.

## What the blind A/B test settled

Proposal B ("Schema-Unified + Zero-Duplication Vite Bridge + Typed Routes") outscored Proposal A on both models (Opus: 6.50 vs 6.00; Astra: 7.00 vs 6.50), and both Proposal A runs independently requested Proposal B's first-party Vite plugin and single-prefix proxy ([raw results](../raw/2026-12-27-inertia-ab-results.md)):

- **Hybrid managed Vite (`djugular.vite.Assets`):** Separate layer from `djugular.Settings`. `.Managed` (default) writes `.djugular/vite.json`, scaffolds a tiny `djugular()` Vite plugin that sets `base: "/__vite/"` in dev, spawns Vite from `runserver`, and reverse-proxies `/__vite/*` (HTTP via `http.PipeLane.Live` + HMR WebSocket via `http.Outcome.Upgrade` / `http.Duplex`) on one origin (`:8000`). `.External { url }` opts out cleanly; `.BuildOnly` reads `manifest.json` only; `djugular.vite.Fake` keeps Blood unit tests independent of Node.
- **One Vite layout tag (`{{ vite_head("frontend/app.tsx") }}`):** Emits React refresh + same-origin HMR in dev, or hashed script/CSS from `manifest.json` in prod (with CSP nonce). `static.blood` skips double-hashing manifest-listed files.
- **Schema-unified pages and validation:** `@derive(djugular.inertia.Page)` builds on `intake.Schema` (reusing `ts_type: .String`, tagged enums, doc comments, and refusing `hemorm.Model` fields). `djugular.inertia.validate<T>()?` / `validate_to` and `djugular.inertia.check` decode JSON or form bodies in one pass, flash errors to session, and `303`-redirect back to a validated same-origin `Referer` (preventing open redirects). Classic `intake.Form` + `set_errors(form)` remains supported.
- **Unified TypeScript (`frontend/djugular.ts`) + `typescript --check`:** Emits `export type` aliases (satisfying Inertia's `PageProps` index-signature constraint, with `?` on `defer`/`optional` props), `SharedProps`, `FlashMessage`, Wayfinder-style typed `routes.*` helpers from `Site.urls()`, and the existing API client in one file.
- **Protocol & session safety:** `error_component` directly on `djugular.inertia.Config`, `Vary: X-Inertia`, script-safe JSON (`<\/script>`), `303` on mutating redirects, `409 X-Inertia-Location` for version mismatch and non-Inertia targets, automatic history clearing on logout, and dev SSR via Vite's `/__inertia_ssr` with graceful CSR fallback.

## Two-pass build plan

1. **Pass 1 (Core Inertia + Vite Manifest/Fake + Unified TS):** `djugular.vite.Assets` (`manifest.json`, `Fake`, `vite_head`/`vite_asset`/`vite_asset_url`/`vite_react_refresh`, no double-hashing in `static.blood`), `@derive(djugular.inertia.Page)` on `intake.Schema`, full Inertia protocol (`Prop` defer/optional/always/once/merge/scroll, `Shared`, `validate`/`check`/`set_errors`, `Request.inertia()`, `error_component`, `encrypt_history` + logout clear, `djugular.testing.inertia`), and unified `frontend/djugular.ts` (page `type`s, `SharedProps`, Wayfinder `routes.*`, `--check`).
2. **Pass 2 (Managed Vite + `/__vite/` Proxy + HMR + SSR + `build`):** `std.sys.spawn_io` supervised Vite, `.djugular/vite.json` + scaffolded `djugular()` plugin, `/__vite/*` HTTP (`http.PipeLane.Live`) & HMR WebSocket (`http.Outcome.Upgrade` / `http.Duplex`) proxy in `server.blood`, dev & prod SSR with CSR fallback, and `blood run -- build`.

## Design notes (earlier draft)

- **A page is a struct,** and its component is named above it. Both Laravel ports take a loose list of props first and a struct second. Here there's only the struct, as with a template's context.
- **A page can't send a model.** Its fields have to be `intake.Schema` or `std.Json`, so nothing reaches the browser unless somebody wrote it down. inertia-django sends every editable field except `password`.
- **Forms are intake's.** `Request.post()` reads JSON as well as form-encoded bodies, because [that's how Inertia sends them](../raw/2026-12-23-dj-inertiajs.md#a-problem-forms-sent-as-json).
- **Nothing to add to middleware.** `render` handles what a stale browser needs, djugular answers with a 303 where Inertia needs one, and takes the CSRF token under Inertia's name as well as Django's.
- **Vite works without Inertia,** for people who only want Tailwind or TypeScript.
- **No joke in the name.** People will search for Inertia.

## From dj-inertiajs

Josh's package [follows Django where inertia-django follows Laravel](../raw/2026-12-23-dj-inertiajs.md), so the docs use its names and behavior wherever Blood allows:

| The same | Different |
|---|---|
| The layout, `inertia_head`, `inertia_body`, `page` in the layout | `layout` and `layout_data` where it has `template_name` and `template_data` |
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
