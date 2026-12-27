# Project

> [!WARNING]
> What works: `djugular.manage()` with `runserver` and the [migration commands](bloodline.md), `createsuperuser`, `changepassword`, `clearsessions`, `sendtestemail`, `collectstatic`, `backups` and `restore`, `djugular.env`, an app's `name`, `models`, `migrations`, `folder`, `installed` and `admin`, databases, [the admin](morgue.md), static files with `debug` on or off, and the settings `apps`, `urls`, `secret_key`, `debug`, `allowed_hosts`, `workers`, `https`, `static_url`, `static_dirs`, `static_root`, `x_frame_options`, `csrf_exempt`, `csrf_trusted_origins`, `login_url`, `login_redirect_url`, `session_cookie_age`, `site_url`, `password_reset_timeout` and `confirm_email`. The rest isn't built. [The example site](../src/camp/main.blood) has a `main` that runs.

A djugular project is a Blood program. Its `main` says what to use, and hands over to `djugular.manage()`:

```blood
@derive(djugular.Env)
struct Env {
    secret_key: str
    database_url: str = "postgres://camp@localhost/camp"
    debug: bool = false
}

pub fn main() needs { djugular.Host } fails { djugular.Error, hemorm.Error } {
    let env: Env = djugular.read_env()?
    let settings = djugular.Settings {
        apps: [djugular.auth.app(), djugular.morgue.app(), app()]
        urls: Site.urls()
        secret_key: env.secret_key.clone()
        debug: env.debug
        allowed_hosts: ["example.com"]
    }
    provide {
        djugular.Config(settings)
        djugular.Workers
        hemorm.Postgres(env.database_url)
        templatelet.Dir("templates")
        visitors.Server
    } {
        djugular.manage()?
    }
}
```

`djugular.Host` is the computer it runs on: files, the network, the clock and random numbers. `djugular.Workers` lets it do [several things at once](#answer-several-visitors-at-once).

`visitors.Server` is your site. It comes from [`visitors`](views.md#mount-an-app), the function that answers everybody who comes to it. If you leave it out, the program doesn't compile.

## Settings from the environment

Keep passwords, and anything that changes from one computer to the next, out of your code. A struct that derives `djugular.Env` says what your program needs, and `djugular.read_env()?` fills it in. `secret_key` comes from `SECRET_KEY`.

While you work on your site, put them in a file called `.env`, next to `package.blood`:

```sh
SECRET_KEY=only-for-development
DEBUG=true
```

- **The real environment wins** over `.env`, so a server doesn't need the file.
- **A field without a default is required.** If some are missing or wrong, the program stops before it starts, and lists them all.
- **Values are never in the error,** only the names, and where each one came from.
- **Types are checked.** A field can be a `str`, `bool`, `i64`, `u64`, `Option<T>`, or a `Vec<str>` with commas between.

> [!CAUTION]
> Don't commit `.env`. Add it to `.gitignore`, and commit a `.env.example` with the names and no values.

For only one value, there's `djugular.env("SECRET_KEY")?`. It reads `.env` too.

## Settings

There's no settings module. Settings are a struct, and the parts you can swap are what you `provide`.

| Setting | Default | |
|---|---|---|
| `apps` | | Every app, as in `INSTALLED_APPS` |
| `urls` | | The project's URLs, as in `ROOT_URLCONF`, such as `Site.urls()` |
| `secret_key` | | Signs sessions and tokens. Keep it out of your code. Changing it logs everybody out. `runserver` stops if it's empty |
| `debug` | `false` | Show [the autopsy](views.md#stop-early) when a view fails, read templates again on every request, and serve static files straight from `static_dirs` without hashing them |
| `allowed_hosts` | `[]` | The names your site answers to. `.example.com` is every name that ends in it, and `*` is any name. With `debug` on and none listed, it answers to your own computer |
| `workers` | `8` | How many requests can be answered [at the same moment](#answer-several-visitors-at-once) |
| `https` | `false` | Set this once people reach your site over HTTPS. Cookies are then never sent without it, and [forms](middleware.md#csrf) have to come from the `https://` version |
| `static_url`, `static_dirs`, `static_root` | `/static/`, `["static"]`, `staticfiles` | See [static files](#static-files) |
| `login_url`, `login_redirect_url` | `/accounts/login/`, `/` | Where people are sent to log in, and where they go afterwards. See [login pages](auth.md#login-pages) |
| `session_cookie_age` | `1209600` | Two weeks, in seconds |
| `x_frame_options`, `ssl_redirect`, `hsts_seconds` | `DENY`, `false`, `0` | See [security headers](middleware.md#security-headers) |
| `csp`, `csp_report_only` | `[]` | See [Content Security Policy](middleware.md#content-security-policy) |
| `csrf_exempt`, `csrf_trusted_origins` | `[]` | Paths that don't need a [CSRF token](middleware.md#csrf), and other sites that may post to yours |
| `time_zone`, `language`, `languages`, `locale_dirs` | `UTC`, `en`, `["en"]`, `["locale"]` | See [translation](i18n.md) |
| `internal_ips` | `["127.0.0.1", "::1"]` | Who sees [the debug toolbar](vitals.md) when `debug` is on |
| `site_url` | | Your site's address, such as `https://camp.example.com`. Links in [mail](email.md#set-it-up) start with it. If your site sends mail, `runserver` stops when it's empty, unless `debug` is on |
| `password_reset_timeout` | `3600` | How long a link to [reset a password](auth.md#forgotten-passwords) works. An hour, in seconds |
| `confirm_email` | `false` | Nobody can log in before they've [confirmed their address](auth.md#confirm-an-email-address) |

What Django puts in settings as a class name, you provide:

| Django | Provide one of |
|---|---|
| `DATABASES` | [`hemorm.Postgres(..)`, `hemorm.Sql` on a SQLite file, `hemorm.Memory`](hemorm.md#connect-to-a-database) |
| `TEMPLATES` | `templatelet.Dir(..)`, `templatelet.Engine(..)`, `templatelet.Memory(..)` |
| `EMAIL_BACKEND`, `DEFAULT_FROM_EMAIL` | [`djugular.mail.Sender(..)`, `djugular.mail.Memory`](email.md#set-it-up) |
| `ADMINS` | [`djugular.mail.ErrorReports(..)`](email.md#hear-about-errors) |
| `CACHES` | `djugular.cache.Memory`, `.Database`, `.Redis(..)` |
| `TASKS` | `djugular.drip.Database`, `.Immediate` |
| `STORAGES` | `djugular.files.Dir(..)`, `.S3(..)`, `.Memory` |
| `DJANGO_VITE` | [`djugular.vite.Assets(..)`, `djugular.vite.Fake`](project.md#build-scripts-and-styles-with-vite) |

If a view needs one and `main` doesn't provide it, the program doesn't compile.

## Apps

An app is a function that says what it has:

```blood
pub fn app() -> djugular.App {
    djugular.App {
        name: "camp"
        models: [Incident.model()]
        migrations: camp.migrations.all()
        admin: [.{ model: Incident.model() }]
    }
}
```

If it's for other people to use, set `installed: true`, and `makemigrations` in their projects leaves it alone. It can also have `pages` for [Inertia](inertia.md). If it has [template filters](templatelet.md#add-a-filter-a-function-or-a-test), list them in `main`. Its views are [mounted](views.md#mount-an-app) in the project's URLs. Each app's name goes in front of its tables, so it has to be unique. Its [migrations](bloodline.md#set-it-up) need one file before you start.

## Commands

| Command | What it does |
|---|---|
| `runserver` | Serves the site to your own computer, on port 8000 unless you say. `runserver 0.0.0.0:8000` lets others in |
| `makemigrations`, `migrate`, `showmigrations`, `sqlmigrate` | See [migrations](bloodline.md) |
| `createsuperuser`, `changepassword` | See [users](auth.md) |
| `check`, `check --deploy` | Looks for mistakes, and for settings that aren't safe in public |
| `collectstatic` | Export hashed and compressed static files to `static_root` for nginx, Caddy or a bucket. See [static files](#static-files) |
| `build` | Regenerate TypeScript types, run `vite build` (and `--ssr` if enabled), and export static files |
| `backups`, `restore` | See [backups](bloodbank.md) |
| `dumpdata`, `loaddata`, `flush` | Save rows as JSON, load them, or delete them all |
| `runworker` | Runs [background tasks](drip.md), and queues the ones on a schedule |
| `flag` | Turns [a feature flag](flags.md) on or off |
| `clearsessions` | Removes old sessions |
| `typescript` | Writes `frontend/djugular.ts` with [API clients](api.md#typescript-client), [Inertia page types](inertia.md#typescript), and typed route helpers (`--check` fails if stale) |
| `makemessages`, `compilemessages` | See [translation](i18n.md) |
| `sendtestemail` | Checks that [mail](email.md) works |

To add one, look at the command before `manage` does:

```blood
fn run() needs { djugular.Host, djugular.Workers, djugular.Website, hemorm.Db, templatelet.Templates, djugular.Configuration } fails { djugular.Error, hemorm.Error } {
    match djugular.command() {
        .Some("explain_all") => {
            let _ = Incident.objects().update { i => [i.status.set(.Explained)] }?
        }
        _ => djugular.manage()?
    }
}
```

There's no `shell`, because Blood has no prompt to type code into. Write a command or a test.

## Static files

Put CSS, scripts and images in `static/` (or any folder in `static_dirs`; the first folder wins if two have the same file), and link to them with `static`:

```html
<link rel="stylesheet" href="{{ static("camp/style.css") }}">
```

You don't need another web server for static files, and you don't need to run `collectstatic` to deploy:

- **With `debug` on,** djugular serves files straight from `static_dirs` (plus the admin's built-in `admin/admin.css` and `admin/admin.js`, unless you override them in `static_dirs`) with `Cache-Control: no-cache`, so edits show up on reload. Calling `static("...")` for a file that isn't there stops with an error page so you catch typos while you're working.
- **With `debug` off,** djugular indexes `static_dirs` and the admin's built-in files when `runserver` starts (or on first use in tests and mail), treating `static_dirs` as read-only while the server runs:
  - It puts a 12-character SHA-256 hash of each file's final bytes in its name, such as `style.55e7cbb9ba48.css`, and rewrites relative `url(...)` and `@import "..."` paths inside CSS files to match (leaving comments, `http(s)://`, `//`, `data:`, root-relative `/` and `#` references alone). Missing relative targets in CSS are left unrewritten with a warning on stderr; circular CSS imports stop `runserver` and `collectstatic` with the cycle chain.
  - It pre-compresses text assets up to 2 MB each (CSS, JS, SVG, JSON and similar formats, when smaller) into gzip and zstd in memory, and reads larger or already-compressed files (images, fonts, video; up to 64 MB per file) from disk on demand, checking each disk read against its startup hash so an edited file can't poison an immutable cache. Files over 64 MB are skipped with a warning on stderr.
  - `static("camp/style.css")` returns the hashed address. If a template names a file that isn't in the index, the page still renders with the unhashed address and logs the missing path to stderr once so one typo can't take down a live page.
  - Only indexed files are served — both their hashed paths (`Cache-Control: public, max-age=31536000, immutable`) and their logical paths (`Cache-Control: public, max-age=60`). Anything else under `static_url` (including unknown hashes) returns a plain 404 without hitting your views; non-`GET`/`HEAD` requests under `static_url` return 405 (`Allow: GET, HEAD`).
  - Responses negotiate `Accept-Encoding` (`zstd`, `gzip`, `identity`, with `q` values, returning `406 Not Acceptable` if every available encoding is refused and setting `Vary: Accept-Encoding` on compressible files), answer `If-None-Match` (`304 Not Modified`) with per-encoding `ETag`s, and handle `HEAD` without buffering disk files.

In both modes, hidden files and folders (names starting with `.`) and symlinks are ignored, and a missing folder in `static_dirs` (such as the default `static/` on an admin-only site) is skipped cleanly.

### Use a CDN

Set `static_url` to your CDN's address with a path prefix, such as `https://cdn.example.com/static/`, and point the CDN's origin at your site. `static(...)` writes full CDN URLs, and djugular serves the matching path (`/static/...`) for origin pulls (make sure the origin hostname is in `allowed_hosts`). A bare host with no path prefix (such as `https://cdn.example.com/`) isn't served locally so it can't hijack `/`. If you serve fonts or ES modules from another origin, configure CORS headers on the CDN.

### Export with `collectstatic`

If you want nginx, Caddy, or a bucket (S3, R2) to serve your static files directly instead of djugular, `collectstatic` writes the exact same hashed files, logical copies, `.gz` and `.zst` copies (for compressible files up to 64 MB), and a `staticfiles.json` manifest into `static_root`:

```sh
./camp-site collectstatic            # export hashed and compressed files into static_root
./camp-site collectstatic --clear    # empty static_root first
./camp-site collectstatic --dry-run  # show what would be written without writing
```

`static_root` must be its own folder: it can't be `/`, the current folder, a symlink, or overlap any folder in `static_dirs` (same folder, inside one, or containing one). `collectstatic` refuses to write into or `--clear` an existing non-empty folder unless it already contains a valid `staticfiles.json` written by `collectstatic`, and validates all files and CSS imports before clearing anything.

`runserver` doesn't read `static_root` — even when nginx, Caddy, or a bucket serves `static_root`, keep `static/` next to your binary so `runserver` computes the same hashes.

## Build scripts and styles with Vite

Plain files in `static/` need no building. For TypeScript, React, Vue, Svelte or Tailwind, add `djugular.vite.Assets` in `main` and load your entry with `vite_head`:

```html
{{ vite_head("frontend/app.tsx") }}
```

| Function | What it writes |
|---|---|
| `vite_head("frontend/app.tsx")` | In dev: React refresh preamble (when React is installed), HMR client, and the entry script. In prod: hashed `<script type="module">` and `<link rel="stylesheet">` tags from `manifest.json` |
| `vite_asset("frontend/app.tsx")` | The entry script and its imported stylesheets |
| `vite_asset_url("frontend/lake.jpg")` | Only the URL for an imported asset |
| `vite_react_refresh()` | React Fast Refresh preamble alone (included automatically by `vite_head`) |

By default (`mode: .Managed`), `runserver` in `debug` mode writes `.djugular/vite.json`, spawns Vite (`bunx`, `pnpm`, or `npx`), and reverse-proxies everything under `/__vite/*` (HTTP modules and HMR WebSocket) on the same origin as your site (`http://localhost:8000`) so there's only one terminal and one port. To run Vite yourself in another terminal or container, pass `mode: .External { url: "http://localhost:5173" }`.

For production, run `blood run -- build` (or `npx vite build` followed by `collectstatic`). Vite's `manifest.json` outputs are already content-hashed, so djugular serves them directly without double-hashing. In tests, provide `djugular.vite.Fake` so Blood tests never require Node or a built manifest.

If you have [a policy](middleware.md#content-security-policy) with `'nonce'`, all Vite tags include it automatically.

[Inertia](inertia.md#set-it-up) has a `vite.config.ts` to start from. It works without Inertia too, if you take out the Inertia plugin.

## Answer several visitors at once

`runserver` answers up to 8 requests at the same moment. The next 128 wait their turn, and after that a visitor gets a 503 at once, instead of a page that never loads. Set `workers` for more or fewer.

A slow view keeps one worker busy until it's done, so with 8 of them, 8 slow views hold up everybody. If something takes longer than a page should, [queue it](drip.md).

More workers only help while the database can keep up:

- **PostgreSQL** gets at most [10 connections](hemorm.md#connect-to-a-database), so past that, workers wait for each other.
- **SQLite** has as many as the `readers` you give it, and [one that writes](sqlite.md#dont-hold-up-the-others).

One view can do several things at once too, with [`all`](views.md#do-two-things-at-once).

## Deploy

```sh
blood build camp.main -o camp-site
./camp-site migrate
./camp-site runserver 8000
```

Run `npx vite build` first if you use Vite, and `./camp-site collectstatic` only if you want nginx, Caddy or a bucket to serve static files instead of djugular.

The program is one file, but it reads `templates/` and `static/` (even when nginx, Caddy, or a bucket serves `static_root`), and `migrate` needs the database. If that's a SQLite file, read [SQLite in production](sqlite.md) first, and turn on its [backups](bloodbank.md). Put a server such as Caddy or nginx in front to handle HTTPS, and set `https: true` in your [settings](#settings). Blood's own TLS hasn't been audited.

Unlike Django's, `runserver` is the real server. There's no Gunicorn to add. Run it under something that starts it again if it stops, such as systemd or your container's restart policy. In Python a mistake like dividing by zero ends one request. In Blood it ends the program, and every request it was answering.

Keep what the program prints. When a page fails with a 500, that's where it says why. It can also [write to you](email.md#hear-about-errors).

When you stop it, with Control-C or as systemd and containers do, it takes no new requests and finishes the ones it has. If it's in the middle of sending a message, it finishes that too, which can take 10 seconds when the mail server doesn't answer.
