# Views

URLs, the request, middleware and sessions: Django's `urls`, `http`, `views`, `middleware` and `contrib.sessions`.

## In the framework today

Enough to serve a page, in [src/djugular/](../../src/djugular). [examples/camp/](../../examples/camp) is a site that uses all of it.

- **[Views](../../docs/views.md):** the request, `render`, `redirect`, `json`, errors, mounts, names such as `camp:detail`, and htmx.
- **[Around the views](../../docs/middleware.md):** allowed hosts, static files with `debug` on or off, the missing slash, CSRF, error pages and three security headers, then the project's own rules in `visitors`.
- **[Users, sessions and messages](../../docs/auth.md),** in [src/djugular.auth/](../../src/djugular.auth): login pages, permissions, and `createsuperuser`.
- **[Projects](../../docs/project.md):** the settings those need, `Shared`, `runserver`, and [bloodline's commands](bloodline.md).
- **With a database:** `get_object_or_404`, `paginate`, and pages for hemorm's errors.

Not built: other sites' logins, a second step, and the remaining commands (`check`, `dumpdata`, `loaddata`, `flush`, `runworker`, `flag`, `typescript`, `makemessages`, `compilemessages`).

- **Static files and optional `collectstatic`** live in [static.blood](../../src/djugular/static.blood), built after [Josh's UX redesign and council review](../sources/2026-12-27-josh-static-files.md). With `debug` on, djugular serves live from `static_dirs` + built-in admin assets (`Cache-Control: no-cache`) and fails loudly when `static(...)` names a missing file. With `debug` off, `Config` builds a shared O(1) index from `static_dirs` + built-in admin assets (eagerly in `runserver`, lazily in tests and mail): 12-char SHA-256 filenames, UTF-8 safe CSS `url(...)` and `@import "..."` rewriting via topological DFS (warning on missing relative targets, failing on cycles), in-memory `.gz`/`.zst` pre-compression up to 2 MB per text file (51 ms for ~1 MB of varied files), and disk-backed serving up to 64 MB verified against the startup digest. Only indexed files are served (404 for unknown hashes and misses, 405 for non-GET/HEAD, 406 when `Accept-Encoding` rejects all variants, per-encoding ETags with 304, `Body.SizedEmpty` for `HEAD`, and CDN origin-pull prefix extraction). `collectstatic [--clear] [--dry-run]` stays as an optional export command for nginx, Caddy or object storage, refusing unrelated non-empty destinations and validating collisions before clearing.

- **`djugular.Views` changes five of `http.Api`'s calls,** not only the one for errors. Blood turns the `/` of an app at `/camp` into `/camp`, drops the mount's name from its views' names, and answers a bad value in a path with JSON. So a project's own URLs derive `djugular.Views` too.
- **An error leaves its view as an unfinished answer,** and `djugular.finish` makes it a page, or JSON if the view answers with data. That happens after `visitors`, so a rule of the project's sees the status and not the page. A derive can only turn an error into a response, without the templates or settings a page needs.
- **Every 500 that djugular makes goes to `djugular.Reports`** as it becomes a page, because the page no longer says why. The default prints it, with `debug` on or off. Until 2026-12-25 nothing recorded the cause on a live site; Fable found that while reviewing the mail docs. A broken `500.html` is reported too.
- **CSRF is Django's,** with a secret in a cookie and a masked copy of it in each form, and `Origin` checked too. It differs where Django needs settings to work behind a proxy: djugular compares the name in `Origin` with `Host`, and takes `X-Forwarded-Proto` at its word when it says HTTPS. Another site can't make a browser send that header, and it only ever makes the check stricter.
- **`csrf_input` is worked out only when a template uses it,** through templatelet's `variable`. `user` and `messages` can come the same way, so a page that doesn't show them won't query.
- **A session lives in the request and is saved once,** by `djugular.finish`, as in Django. The request's layer keeps it, with the user, so a page looks both up once at most, and a page that asks for neither runs no query.
- **The database holds a hash of each session's key,** where Django holds the key. Reading the table doesn't let anybody in.
- **Passwords use Django's format and its Argon2,** so a hash can move between the two. Ours cost 19 MiB and 2 passes (`m=19456, t=2, p=1`), one of [OWASP's minimum recommendations](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html), keeping 8 concurrent logins around ~152 MiB peak instead of ~370 MiB at the earlier 46 MiB / 1-pass setting. Verification caps stored hashes at 256 MiB (above Django's 100 MiB default), and existing hashes with older parameters rehash transparently on login.
- **`debug` pages say what happened and list the site's URLs.** They don't show the source or what the page did before.

## Several requests at once

Built Neon's way, [which it had measured first](../raw/2026-12-23-database-check-neon.md), in [server.blood](../../src/djugular/server.blood). Blood's server runs a view on the task that reads the network, and [its own workers can't use `sql.Db`](../blood.md#what-works-differently-from-python). So djugular has an `http.WorkerLane` of its own, and starts its workers inside the open database.

On the example site, against the same site answering one at a time:

| | One at a time | 8 workers |
|---|---|---|
| 16 logins at once | 173 ms | 45 ms |
| Longest wait for a page during 32 logins | 347 ms | 65 ms |

- **When it's full,** 8 being answered and 128 waiting, a visitor gets a 503 with `Retry-After`. When it's told to stop, it finishes what it has.
- **A minute of a page that queries SQLite** took 342,000 requests, about 6,500 a second, with none failed and the memory steady at 19 MB.
- **Views that use `all` can't lock it up,** even with every worker in one. Tested with 40 visitors and 4 workers, and on PostgreSQL with more tasks than connections.
- **Nothing in the settings or the templates can hold a function,** because [Blood won't share one between tasks](../blood.md#what-works-differently-from-python). So the settings carry a finished table of routes, and [template filters are layers](templatelet.md#what-blood-changes).
- **`djugular.Workers` is a line of its own in `main`.** It can't be part of `djugular.Host`, because Blood lets only `main`, a test, or a function that already has tasks provide them.
- **Blood drops a worker's answer over 16 MiB** without a word. djugular sets the limit to 2 GB, since the answer is already in memory.
- **Still true:** a view that never ends keeps its worker, and a trap in one request stops the whole server.
- **Not built:** pages that stream.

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

- **Expanding external bundles in `@derive(djugular.Serve)`:** `@derive(djugular.Serve)` currently expands only `djugular.Web` and `djugular.Workers`, so `visitors` functions mounting opt-in packages like `djugular.auth` or `djugular.inertia` spell out their service lists individually.
- **Two sites in one program:** if the settings have one `Site`'s URLs and `visitors` serves another, nothing notices. Nobody has tried it.
- **Asking Blood for a default status:** if `http.Api` answered 500 for an error without a status, `djugular.Views` could shrink, but it would still have to fix `/camp/` and the names. Nobody has asked.
