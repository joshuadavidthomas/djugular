# Views

URLs, the request, middleware and sessions: Django's `urls`, `http`, `views`, `middleware` and `contrib.sessions`.

## In the framework today

Nothing is built yet. [Views](../../docs/views.md), [middleware](../../docs/middleware.md) and [sessions](../../docs/auth.md#sessions) draft the API.

## Direction

Josh agreed to these ([source](../sources/2026-12-23-josh-whole-framework.md#what-josh-decided)):

- **An app's URLs are a service that derives `djugular.Views`.** It runs Blood's `http.Api` deriver and replaces the one call that turns an error into a response, so djugular decides what every error answers and hemorm doesn't need `http`. It [relies on names inside `http`](../raw/2026-12-23-blood-api-probes-2.md#the-views-deriver) that aren't meant for outside use, so a new Blood could break it, at compile time.
- **The request is a service.** `render` can add the user and the CSRF token itself, and a test can call a view without HTTP. The cost is a few lines for each app a project mounts.
- **A form page is two views,** one for `GET` and one for `POST`.

## What Blood changes

- **Where the request comes from.** Views get the services in place where they're provided, so middleware [can't hand them the request](../raw/2026-12-23-blood-api-probes-2.md#results). Each mount in the project's `Urls` provides it instead.
- **Middleware order.** Layers keep their order only when written with parentheses, and the last is outermost, the reverse of Django's `MIDDLEWARE`. Proposed: Django's standard middleware is one layer, `djugular.Middleware()`, so its order can't be wrong. The cost is that nothing can go between two of its pieces.
- **Context processors** become one service for the project, `djugular.Shared`, that can use the database.
- **Sessions.** A layer can't change its own values. A session can live in a `Mutex` made [for each request](../raw/2026-12-23-blood-api-probes-2.md#results), or every change can go straight to the database.

## Open

- **A shorter mount:** each app takes four lines in `Urls`, all alike. Could a derive write them?
- **Where a session lives** during a request: in memory and saved at the end, as in Django, or written on each change?
- **Asking Blood for a default status:** if `http.Api` answered 500 for an error without a status, `djugular.Views` could shrink or go. Nobody has asked.
