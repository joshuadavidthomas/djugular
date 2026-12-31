# Views, Templates, Forms, APIs, Real-Time, Inertia, and i18n

Open when writing views, Jinja templates, HTML forms, REST/OpenAPI APIs, SSE or WebSockets, Inertia + Vite pages, feeds and sitemaps, or translations. Package wiring is in [packages.md](packages.md).

## Views and Templates

Declare routes on a `@derive(djugular.Views)` service, one HTTP method per function, and implement them in a `layer .. needs { djugular.Web }`. A `GET` and a `POST` on one path are two functions.

- Request data, from anywhere a view calls: `djugular.Request.get("q")`, `djugular.Request.get_all("tag")`, `djugular.Request.post()`, `djugular.Request.post_value("name")`, `djugular.Request.post_all("tag")`, `djugular.Request.header("..")`, `djugular.Request.file("photo")`.
- Render with `djugular.render("camp/index.html", IndexPage { .. })?`; the context struct derives `djugular.templatelet.Context`. Paginate with `djugular.paginate(qs, 10)?` (a `djugular.Page<T>`).
- Redirect with `djugular.redirect("/camp/")`. Stop with `fail djugular.Error.NotFound`, `PermissionDenied`, `Unauthorized`, `BadRequest`, or `Broken { message }`. `djugular.get_object_or_404(qs)?` answers 404 for you.
- Templates are Jinja: `{{ url("camp:detail", incident.id) }}`, `{{ static("camp/app.css") }}`, `{{ csrf_input }}`, `{% cache "key", 300, tags=["incidents"] %}..{% endcache %}`. Custom filters derive `djugular.templatelet.Filter` and are provided in `main` (`official.Filter`).

## Forms and API Schemas

**HTML forms** derive `djugular.intake.Form`, with options in `@djugular.intake.Form(..)`: `label`, `help_text`, `min_length`, `max_length`, `min`, `max`, `kind` (`.Email`, `.Url`, `.Slug`), `widget` (`.Textarea`, `.Password`, `.Select`, ..). In a layer that `needs { djugular.Web, djugular.auth.Config }`:

```blood
fn create() -> http.Response fails { djugular.Error, djugular.hemorm.Error } {
    let user = djugular.auth.login_required()?
    let form = IncidentForm.bind(djugular.Request.post()).model(Incident.model())
    match form.clean() {
        .Some(data) => {
            let filed = Incident.create(Incident { title: data.title, report: data.report, reporter: user.key() })?
            djugular.redirect("/camp/incidents/${filed.id}/")
        }
        .None => djugular.render("camp/form.html", FormPage { form })?
    }
}
```

`IncidentForm.blank()` is an empty form; the template context holds a `djugular.intake.Bound<IncidentForm>`. For cross-field or database checks use `form.clean_with(|data, mut errors| { .. })?`; for a form editing a row use `.row(incident)` and `form.clean_unique()?`.

**API and Inertia schemas** derive `djugular.intake.Schema` on dedicated `*In` and `*Out` structs, never on a model. `@djugular.intake.Schema(check: true)` plus `impl djugular.intake.Check` adds pure cross-field rules; `djugular.check(|mut errors| { .. })?` in the view adds database checks and answers `422` with RFC 9457 Problem Details. Annotate 64-bit IDs above `2^53 - 1` with `@djugular.intake.Schema(ts_type: .String)`.

**Pagination:** `djugular.api.cursor_paginate(qs, q.cursor, q.limit, { i => shown(i) })?` (keyset; orders by `order_by` then `id`), or `djugular.api.paginate(..)` for page numbers.

**Tokens and scopes:** declare scopes with `@derive(djugular.api.Scopes)` (`key`, `description`), register `Scope.specs()` in `djugular.api.TokenOptions`, and enforce with `djugular.api.require_scope(Scope.IncidentsWrite)?` (needs `djugular.auth.Config`). Bearer tokens get `403` on `/admin/*` and `/accounts/*`. Wiring: [auth-and-ops.md](auth-and-ops.md#api-tokens-djugularapi).

**OpenAPI and TypeScript:** `djugular.api.Docs` serves `/openapi.json`, and `/docs/` in debug. `blood run -- typescript [--check]` (from `djugular.api.manage()`) writes `frontend/djugular.ts`; packages add to it with a `djugular.TypescriptPart` through `djugular.Extras`.

## Real-Time (`djugular.pulse`)

- **SSE:** a tagged `@derive(djugular.intake.Schema)` event enum, a `djugular.pulse.Topic<Event> { name: "incidents" }`, and `djugular.pulse.Registered(streams: [incidents.spec("/api/events/")])`. Publish after commit with `djugular.pulse.publish("incidents", event)?`.
- **WebSockets:** derive `djugular.pulse.Socket` on a service (`on_connect`, `on_message`, `on_close`), register `MySocket.spec("/ws/..")` in `Registered(sockets: [..])`, and provide the socket's layer and a `djugular.pulse.Sockets` layer before `djugular.pulse.Live`. In `Sockets.handshake`, `ws_handshake(req)` checks headers and `Origin`; `ws_login_required(req)` answers `401` before `101` without a session or token.
- Limits: at most 16 WebSockets open at once; NDJSON `StreamWriter` buffers the whole body before sending.

## Inertia and Vite

- Derive `djugular.inertia.Page` on prop structs (`@djugular.inertia.Page(component: "Incidents/Show")`) and answer with `djugular.inertia.render(ShowIncident { .. })?`. Views and `Urls` need `djugular.Web, djugular.inertia.Web`; `visitors` lists `djugular.inertia.Setup, djugular.inertia.Shared, djugular.vite.Runtime` instead of the bundle.
- Forms: `djugular.inertia.validate_to<IncidentIn>("/incidents/new/")?`, then `djugular.inertia.check_to(..)` for database checks; both flash errors and redirect `303`.
- Slow props: `djugular.inertia.Prop<T>` with `@djugular.inertia.Page(defer: true)` and `props.field.load(|| { .. })?`. With `rescue: true`, the block returns an `Option` (`load(|| { try slow_query() })`, no `?`), and `.None` sends `null` and reports to coroner.
- `runserver` runs Vite on `/__vite/*` in debug; `blood run -- build` builds for production (both from `djugular.vite.manage()`). Tests: `djugular.testing.inertia_client()` and `djugular.inertia.read_page(res)?`.

## Translations (`djugular.ribosome`) and Feeds (`djugular.feeds`)

- Messages derive `djugular.ribosome.Messages` (`text`, `one`/`many`, `ctx`, `count`). List languages and `CampMsg.entries()` in a `djugular.ribosome.Setup`, and mount `djugular.ribosome.I18n` at `/i18n` for `POST /i18n/setlang/`.
- In views: `djugular.ribosome.locale().say(CampMsg.X)` (`needs { djugular.Web }`). In jobs and mail: `djugular.ribosome.for_lang(code).say(..)` (`needs { djugular.Translator }`). Always name the variant in full. Extract and compile with `makemessages` and `compilemessages`.
- Feeds are pure functions: `djugular.feeds.rss(feed)`, `atom(feed)`, `json_feed(feed)`, `sitemap(pages)?`, `sitemap_index(refs)?` (both fail past 50,000 entries rather than truncate), `robots(rules, sitemaps)`.
