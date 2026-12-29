# Views, Templates, Forms, APIs, Real-Time, Inertia, and i18n

Open when writing HTTP views, Jinja templates, HTML forms, REST/OpenAPI APIs, SSE/WebSockets, Inertia + Vite pages, RSS/sitemaps, or translations.

## Views and `templatelet`

Declare routes on a `@derive(djugular.Views)` service (one HTTP method per method) and implement them in a `layer ... needs { djugular.Web }`:

- Read request data anywhere with `djugular.Request.get("q")`, `djugular.Request.post()`, `djugular.Request.header("...")`, `djugular.Request.file("photo")`.
- Render templates with `djugular.render("camp/index.html", IndexPage { ... })?` where the context struct derives `djugular.templatelet.Context`.
- Redirect with `djugular.redirect("/camp/")`; abort with `fail djugular.Error.NotFound`, `PermissionDenied`, `Unauthorized`, `BadRequest`, or `Broken { message }`.
- Templates use Jinja syntax (`{{ url("camp:detail", incident.id) }}`, `{{ static("camp/app.css") }}`, `{{ csrf_input }}`, `{% cache "key", 300, tags=["incidents"] %}...{% endcache %}`). Never place `csrf_input` or `csrf_token` inside `{% cache %}`.

## Forms (`djugular.intake.Form`) and API Schemas (`djugular.intake.Schema`)

- **HTML forms:** `@derive(djugular.intake.Form)` with `@djugular.intake.Form(min_length: 1, max_length: 200, min: 0, kind: .Email)`. Parse with `let form = IncidentForm.from_post()?` and branch on `match form.clean() { .Right { data } => ..., .Wrong { .. } => ... }`.
- **API & Inertia schemas:** `@derive(djugular.intake.Schema)` on dedicated `*In` and `*Out` structs (never on a `djugular.hemorm.Model`). Add `@djugular.intake.Schema(check: true)` + `impl djugular.intake.Check` for cross-field rules. Use `djugular.check(|mut errors| { ... })?` inside views for database uniqueness checks (returns `422` RFC 9457 Problem Details).
- **Pagination:** prefer `djugular.api.cursor_paginate(qs, q.cursor, q.limit, { i => shown(i) })?` (requires a unique tie-breaker in `order_by`).
- **API auth & scopes:** add the `djugular.api` package to `deps`, `djugular.api.app()` to `Settings.apps`, and provide `djugular.api.Tokens` before `visitors.Server` (tests too; without it no Bearer token gets in). Declare scopes with `@derive(djugular.api.Scopes)`, register them in `djugular.api.TokenOptions { enabled: true, scopes: Scope.specs() }` provided with `djugular.api.Configured(..)` next to `djugular.api.Tokens`, and enforce with `djugular.api.require_scope(Scope.IncidentsWrite)?` (views that call it, or `djugular.auth.user()`, list `djugular.auth.Config` next to `djugular.Web`). Bearer tokens are rejected (`403`) on `/admin/*` and `/accounts/*`.
- **OpenAPI & TypeScript:** provide `djugular.api.Docs` (an `Observer`, before `visitors.Server`) for `/openapi.json` and `/docs/` (in debug), and let `if djugular.api.manage()? { return }` run `blood run -- typescript [--check]` to generate `frontend/djugular.ts`. Packages add to it with `djugular.TypescriptPart` through `djugular.Extras`. Annotate 64-bit JS-unsafe IDs with `@djugular.intake.Schema(ts_type: .String)`.

## Real-Time (`pulse`)

- **SSE:** define a tagged `@derive(djugular.intake.Schema)` event enum, register its `SseSpec` with `djugular.pulse.Registered(streams: [..])` in `main` (next to `http.SseHub.Memory(..)`, `djugular.pulse.MemoryBroker()`, `djugular.pulse.NoSockets`, and `djugular.pulse.Live`), publish after commit via `djugular.pulse.publish("topic", event)?`.
- **WebSockets:** derive `djugular.pulse.Socket` on a dedicated service (`on_connect`, `on_message`, `on_close`) and register `MySocket.spec("/ws/...")` with `djugular.pulse.Registered(sockets: [..])`. Provide `http.SseHub.Memory(http.SseHubConfig {})`, `djugular.pulse.MemoryBroker()`, the socket's layer, a `djugular.pulse.Sockets` layer, then `djugular.pulse.Live` in `main` (add `djugular.pulse` to `deps`). In `Sockets.handshake`, `djugular.pulse.ws_handshake(req)` checks headers and `Origin`, and `djugular.pulse.ws_login_required(req)` also answers `401` before `101` without a session or bearer token. At most 16 WebSockets are served at once (a fixed pool); NDJSON `StreamWriter` buffers the whole body before sending.

## Inertia and Vite

- Derive `djugular.inertia.Page` on prop structs (`@djugular.inertia.Page(component: "Incidents/Show")`), add `djugular.vite` and `djugular.inertia` to `deps`, provide `djugular.vite.Assets(...)`, `djugular.vite.Dev`, `djugular.inertia.Config(layout: "app.html")`, `djugular.inertia.NoShared` (or your `Shared` layer), and `djugular.inertia.Registered([ShowIncident.page()])` in `main`, and call `if djugular.vite.manage()? { return }` before `djugular.manage()?`. Add `djugular.inertia.Web` to view and `Urls` `needs`; the `visitors` function lists `djugular.inertia.Setup, djugular.inertia.Shared, djugular.vite.Runtime` itself (the deriver can't expand another package's bundle).
- Validate Inertia form submissions with `djugular.inertia.validate_to<IncidentIn>("/incidents/new/")?` and `djugular.inertia.check_to(...)` (flashes errors and redirects `303`).
- Slow props use `djugular.inertia.Prop<T>` with `@djugular.inertia.Page(defer: true)` and `props.field.load(|| { ... })?`. With `rescue: true`, the block returns an `Option` instead (`props.field.load(|| { try slow_query() })`, no `?`): `.None` sends `null` and reports the failure to coroner, so the page still answers 200.
- Run `blood run -- runserver` (managed Vite on `/__vite/*` in debug) and `blood run -- build` for production (both handled by `djugular.vite.manage()`).

## Translations (`ribosome`) and Feeds (`feeds`)

- Define messages with `@derive(djugular.ribosome.Messages)` (`text`, `one`/`many`, `ctx`, `count`), list languages and `CampMsg.entries()` in a `djugular.ribosome.Setup`, provide `djugular.ribosome.Configured(setup)` and `djugular.ribosome.Compiled` in `main` (add the `djugular.ribosome` dep), call `if djugular.ribosome.manage()? { return }` before `djugular.manage()?`, and mount `djugular.ribosome.I18n` at `/i18n`.
- Use `djugular.ribosome.locale().say(CampMsg.X)` in views (`needs { djugular.Web }`) and `djugular.ribosome.for_lang(code).say(...)` in jobs/emails (`needs { djugular.Translator }`; always pass full enum variant names). Extract/compile with `makemessages` and `compilemessages`.
- Pure feeds & sitemaps: `djugular.feeds.rss(feed)`, `atom(feed)`, `json_feed(feed)`, `sitemap(pages)?`, `sitemap_index(refs)?` (both fail with `djugular.Error.Broken` past 50,000 entries instead of truncating), `robots(rules, sitemaps)`.
