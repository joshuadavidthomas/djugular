# Views

URLs, the request, middleware and sessions: Django's `urls`, `http`, `views`, `middleware` and `contrib.sessions`.

## In the framework today

Enough to serve a page, in [src/djugular/](../../src/djugular). [src/camp/](../../src/camp) is a site that uses all of it.

- **[Views](../../docs/views.md):** the request, `render`, `redirect`, `json`, errors, mounts, names such as `camp:detail`, and htmx.
- **[Middleware](../../docs/middleware.md):** allowed hosts, static files while `debug` is on, the missing slash, error pages and three security headers.
- **[Projects](../../docs/project.md):** the settings those need, `Shared`, and `runserver`.

Not built: CSRF, sessions, everything that needs a database, `collectstatic`, and the other commands. Without CSRF, a site shouldn't take a real `POST`.

- **`djugular.Views` changes four of `http.Api`'s calls,** not only the one for errors. Blood turns the `/` of an app at `/camp` into `/camp`, and drops the mount's name from its views' names, so a project's own URLs derive `djugular.Views` too.
- **An error leaves its view as an unfinished answer,** and `djugular.finish` or the middleware makes it a page. A derive can only turn an error into a response, without the templates or settings a page needs.
- **`debug` pages say what happened and list the site's URLs.** They don't show the source or what the page did before.

## Direction

Josh agreed to these ([source](../sources/2026-12-23-josh-whole-framework.md#what-josh-decided)):

- **An app's URLs are a service that derives `djugular.Views`.** It runs Blood's `http.Api` deriver and replaces the call that turns an error into a response, so djugular decides what every error answers and hemorm doesn't need `http`. It [relies on names inside `http`](../raw/2026-12-23-blood-api-probes-2.md#the-views-deriver) that aren't meant for outside use, so a new Blood could break it, at compile time.
- **The request is a service.** `render` can add the user and the CSRF token itself, and a test can call a view without HTTP. The cost is a few lines for each app a project mounts.
- **A form page is two views,** one for `GET` and one for `POST`.

## What Blood changes

- **Where the request comes from.** Views get the services in place where they're provided, so middleware [can't hand them the request](../raw/2026-12-23-blood-api-probes-2.md#results). Each mount in the project's `Urls` provides it instead.
- **Middleware order.** Layers keep their order only when written with parentheses, and the last is outermost, the reverse of Django's `MIDDLEWARE`. Proposed: Django's standard middleware is one layer, `djugular.Middleware()`, so its order can't be wrong. The cost is that nothing can go between two of its pieces.
- **A request can't remember anything.** A layer provided inside a mount [can't hold a `Mutex`](../blood.md#what-works-differently-from-python), so djugular can't know whether a view asked about htmx. It adds `Vary: HX-Request` to every page instead.
- **Context processors** become one service for the project, `djugular.Shared`, that can use the database.
- **Sessions.** A layer can't change its own values. A `Mutex` made for each request [worked in a probe](../raw/2026-12-23-blood-api-probes-2.md#results), but not in a layer provided inside a mount. Every change can go straight to the database instead.

## Tensions

- **A session in a `Mutex`:** a probe says it works for each request, and building views found that it doesn't inside a mount.

## Open

- **A shorter mount:** each app takes four lines in `Urls`, all alike. Could a derive write them?
- **Where a session lives** during a request: in memory and saved at the end, as in Django, or written on each change?
- **Asking Blood for a default status:** if `http.Api` answered 500 for an error without a status, `djugular.Views` could shrink, but it would still have to fix `/camp/` and the names. Nobody has asked.
