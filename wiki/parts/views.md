# Views

URLs, the request, middleware and sessions: Django's `urls`, `http`, `views`, `middleware` and `contrib.sessions`.

## In the framework today

Enough to serve a page, in [src/djugular/](../../src/djugular). [src/camp/](../../src/camp) is a site that uses all of it.

- **[Views](../../docs/views.md):** the request, `render`, `redirect`, `json`, errors, mounts, names such as `camp:detail`, and htmx.
- **[Around the views](../../docs/middleware.md):** allowed hosts, static files while `debug` is on, the missing slash, CSRF, error pages and three security headers, then the project's own rules in `visitors`.
- **[Users, sessions and messages](../../docs/auth.md),** in [src/djugular/auth/](../../src/djugular/auth): login pages, permissions, and `createsuperuser`.
- **[Projects](../../docs/project.md):** the settings those need, `Shared`, `runserver`, and [bloodline's commands](bloodline.md).
- **With a database:** `get_object_or_404`, `paginate`, and pages for hemorm's errors.

Not built: resetting a password, which waits for mail, other sites' logins, a second step, `collectstatic`, and the other commands.

- **`djugular.Views` changes five of `http.Api`'s calls,** not only the one for errors. Blood turns the `/` of an app at `/camp` into `/camp`, drops the mount's name from its views' names, and answers a bad value in a path with JSON. So a project's own URLs derive `djugular.Views` too.
- **An error leaves its view as an unfinished answer,** and `djugular.finish` makes it a page, or JSON if the view answers with data. That happens after `visitors`, so a rule of the project's sees the status and not the page. A derive can only turn an error into a response, without the templates or settings a page needs.
- **CSRF is Django's,** with a secret in a cookie and a masked copy of it in each form, and `Origin` checked too. It differs where Django needs settings to work behind a proxy: djugular compares the name in `Origin` with `Host`, and takes `X-Forwarded-Proto` at its word when it says HTTPS. Another site can't make a browser send that header, and it only ever makes the check stricter.
- **`csrf_input` is worked out only when a template uses it,** through templatelet's `variable`. `user` and `messages` can come the same way, so a page that doesn't show them won't query.
- **A session lives in the request and is saved once,** by `djugular.finish`, as in Django. The request's layer keeps it, with the user, so a page looks both up once at most, and a page that asks for neither runs no query.
- **The database holds a hash of each session's key,** where Django holds the key. Reading the table doesn't let anybody in.
- **Passwords use Django's format and its Argon2,** so a hash can move between the two. Ours cost 46 MiB and one pass, one of [OWASP's settings](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html), about 14 ms. Django's cost 56 ms here, and [the server answers one request at a time](../blood.md#before-relying-on-it), so everybody waits for each login.
- **`debug` pages say what happened and list the site's URLs.** They don't show the source or what the page did before.

## Several requests at once

Step 5 of [the roadmap](../roadmap.md#now-the-reviews-seven-steps). Blood's server runs a view on the same task that reads from the network, so today everybody waits for a slow one. It has workers for this, but [a worker can't use `sql.Db`](../blood.md#what-works-differently-from-python).

- **Neon's way,** [which it built and measured](../raw/2026-12-23-database-check-neon.md): write Blood's `http.WorkerLane` ourselves, with workers started inside the open database. On SQLite it answered 22,888 reads a second, or 9,804 reads and 5,213 writes together, and lost nothing. When it's full, a visitor gets a 503 at once. When it stops, it finishes what it's doing.
- **What doesn't work:** passing each request to a second set of tasks and waiting for the answer, as an agent first did. It can hang on the way out, and a visitor who gives up doesn't stop the write, so trying again can save it twice ([Astra](../raw/2026-12-23-database-check-astra.md#sqlite-and-workers)).
- **Still true either way:** a view that never ends keeps its worker, and a trap in one request stops the whole server.
- **To fix first:** Blood won't let several tasks use one `djugular.Config`, because of what's in the settings. The compiler says so. For the same reason, a view in a whole site can't use `fork`. Either the settings change, or each worker gets its own.
- **Not tried:** pages that stream, PostgreSQL under load, and a long run.

## Direction

Josh agreed to these ([source](../sources/2026-12-23-josh-whole-framework.md#what-josh-decided)):

- **An app's URLs are a service that derives `djugular.Views`.** It runs Blood's `http.Api` deriver and replaces the call that turns an error into a response, so djugular decides what every error answers and hemorm doesn't need `http`. It [relies on names inside `http`](../raw/2026-12-23-blood-api-probes-2.md#the-views-deriver) that aren't meant for outside use, so a new Blood could break it, at compile time.
- **The request is a service.** `render` can add the user and the CSRF token itself, and a test can call a view without HTTP.
- **A form page is two views,** one for `GET` and one for `POST`.

## Around the views

Josh asked [what middleware is for](../sources/2026-12-24-josh-middleware.md), and agreed to the answer: a function, `visitors`, in place of Django's list.

- **What's the same for everybody goes in `main`,** and what depends on who's visiting goes in `visitors`. That's Blood's own rule: a layer is given its services where it's provided, and in `main` there's no request yet.
- **djugular's checks aren't in any list,** so nobody can leave out CSRF by mistake. Paths are exempted in the settings.
- **A package has two places:** in `visitors`, where it knows the request and the user, or in `main` after `visitors.Server`, where it sees every request.

What building it settled:

- **The derive is on `visitors`,** not on `Site` as Astra had it. Blood shows a derive the `needs` of a function only when it's on that function, and `visitors.Server` has to ask `main` for the same things, such as a mailer.
- **The settings carry the routes,** as `Site.urls()`, because a derive on a function can't be told which `Site` it serves.
- **Blood doesn't tell a derive what's in a bundle.** djugular knows its own, such as `djugular.Web`. For anybody else's, `visitors` has to name the services.
- **Each app a project mounts takes three lines in `Urls`,** now that the request isn't one of them. They're written by hand, because they pick the app's views, and any rule for that app alone.
- **Keeping the request in `main`,** found by the number of the task that's answering, also worked. It was dropped: a task started with `fork` lost its request, and a rule in the wrong place saw a stranger and let a banned user in.

## What Blood changes

- **Where the request comes from.** Views get the services in place where they're provided, so something around the whole site [can't hand them the request](../raw/2026-12-23-blood-api-probes-2.md#results). `visitors.Server` provides it once, for `visitors` and everything inside it, so a mount doesn't have to.
- **Middleware order.** Layers keep their order only when written with parentheses, and the last is outermost, the reverse of Django's `MIDDLEWARE`. djugular's own steps aren't layers, so their order can't be wrong. The cost is that nothing can go between two of them.
- **Context processors** become one service for the project, `djugular.Shared`, that can use the database.
- **Sessions.** A layer can't change its own values. A session lives in a `Mutex` made [for each request](../raw/2026-12-23-blood-api-probes-2.md#results), and is saved at the end.

## Open

- **Two sites in one program:** if the settings have one `Site`'s URLs and `visitors` serves another, nothing notices. Nobody has tried it.
- **Guessing passwords:** should djugular slow somebody down who keeps getting it wrong? Django leaves it to packages such as django-axes. Here each guess also holds up everyone else.
- **Asking Blood for a default status:** if `http.Api` answered 500 for an error without a status, `djugular.Views` could shrink, but it would still have to fix `/camp/` and the names. Nobody has asked.
