# Project

> [!WARNING]
> This describes projects as they should be. None of it is built yet.

A djugular project is a Blood program. Its `main` says what to use, and hands over to `djugular.manage()`:

```blood
pub fn main() needs { djugular.Host } fails { djugular.Error } {
    let debug = djugular.env("DEBUG") ?? "0"
    let settings = djugular.Settings {
        apps: [djugular.auth.app(), djugular.morgue.app(), app()]
        urls: Site.contract()
        secret_key: djugular.env("SECRET_KEY")?
        debug: debug == "1"
        allowed_hosts: ["example.com"]
    }
    provide {
        djugular.Config(settings)
        hemorm.Postgres("postgres://localhost/camp")
        templatelet.Dir("templates")
        Urls
        Site.App
        djugular.Middleware()
    } {
        djugular.manage()?
    }
}
```

`djugular.Host` is the computer it runs on: files, the network, the clock and random numbers.

## Settings

There's no settings module. Settings are a struct, and the parts you can swap are what you `provide`.

| Setting | Default | |
|---|---|---|
| `apps` | | Every app, as in `INSTALLED_APPS` |
| `urls` | | The project's URLs, as in `ROOT_URLCONF` |
| `secret_key` | | Signs cookies and tokens. Keep it out of your code |
| `debug` | `false` | Show [the autopsy](views.md#stop-early) when a view fails, read templates again on every request, and serve static files |
| `allowed_hosts` | `[]` | The names your site answers to |
| `static_url`, `static_dirs`, `static_root` | `/static/`, `["static"]`, `staticfiles` | See [static files](#static-files) |
| `login_url`, `login_redirect_url` | `/accounts/login/`, `/` | |
| `session_cookie_age` | `1209600` | Two weeks, in seconds |
| `x_frame_options`, `ssl_redirect`, `hsts_seconds` | `DENY`, `false`, `0` | See [security headers](middleware.md#security-headers) |
| `csrf_exempt` | `[]` | Paths that don't need a [CSRF token](middleware.md#csrf) |
| `time_zone`, `language`, `languages`, `locale_dirs` | `UTC`, `en`, `["en"]`, `["locale"]` | See [translation](i18n.md) |
| `internal_ips` | `["127.0.0.1", "::1"]` | Who sees [the debug toolbar](vitals.md) when `debug` is on |
| `admins`, `from_email` | `[]`, `webmaster@localhost` | Who hears about errors, and who mail comes from |

What Django puts in settings as a class name, you provide:

| Django | Provide one of |
|---|---|
| `DATABASES` | `hemorm.Sqlite(..)`, `hemorm.Postgres(..)`, `hemorm.Memory` |
| `TEMPLATES` | `templatelet.Dir(..)`, `templatelet.Engine(..)`, `templatelet.Memory(..)` |
| `EMAIL_BACKEND` | `djugular.mail.Smtp(..)`, `.Console`, `.Memory` |
| `CACHES` | `djugular.cache.Memory`, `.Database`, `.Redis(..)` |
| `TASKS` | `djugular.drip.Database`, `.Immediate` |
| `STORAGES` | `djugular.files.Dir(..)`, `.Memory` |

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

It can also have a `library` of [template filters and tags](templatelet.md#write-a-filter). Its views are [mounted](views.md#mount-an-app) in the project's URLs. Each app's name goes in front of its tables, so it has to be unique.

## Commands

| Command | What it does |
|---|---|
| `runserver` | Serves the site, on port 8000 unless you say |
| `makemigrations`, `migrate`, `showmigrations`, `sqlmigrate` | See [migrations](bloodline.md) |
| `createsuperuser`, `changepassword` | See [users](auth.md) |
| `check`, `check --deploy` | Looks for mistakes, and for settings that aren't safe in public |
| `collectstatic` | See [static files](#static-files) |
| `dumpdata`, `loaddata`, `flush` | Save rows as JSON, load them, or delete them all |
| `runworker` | Runs [background tasks](drip.md) |
| `clearsessions` | Removes old sessions |
| `makemessages`, `compilemessages` | See [translation](i18n.md) |
| `sendtestemail` | Checks that [mail](email.md) works |

To add one, look at the command before `manage` does:

```blood
fn run() needs { djugular.Host, djugular.Project, http.App } fails { djugular.Error, hemorm.Error } {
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

Put CSS, scripts and images in `static/`, and link to them with Django's tag:

```html
{% load static %}
<link rel="stylesheet" href="{% static "camp/style.css" %}">
```

With `debug` on, djugular serves them. For your real site, `collectstatic` copies them all to `static_root`, the admin's included, for your web server or CDN to serve.

## Deploy

```sh
blood build camp.main -o camp-site
./camp-site migrate
./camp-site collectstatic
./camp-site runserver 8000
```

The program is one file, but it reads `templates/` and `migrate` needs the database. Put a server such as Caddy or nginx in front, to handle HTTPS and static files. Blood's own TLS hasn't been audited.

Unlike Django's, `runserver` is the real server. There's no Gunicorn to add.
