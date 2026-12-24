# Middleware

> [!WARNING]
> `djugular.Middleware()` checks `allowed_hosts`, serves static files with `debug` on, adds a missing slash to an address, looks after [sessions](auth.md#sessions), checks [CSRF tokens](#csrf), shows pages for errors, and sends the first three [security headers](#security-headers). Writing your own works, and so does [giving every template a value](#give-every-template-a-value). The rest isn't built.

`djugular.Middleware()` is Django's standard middleware in Django's order: security, sessions, common, CSRF, authentication, messages and clickjacking. Put it in `main`, after your URLs, and you have all of it. Its options are in [settings](project.md#settings).

## Write your own

Middleware is a layer that wraps the whole app. It sees the request on the way in and the response on the way out:

```blood
pub layer ServedBy(name: str): http.App needs { http.App } {
    fn handle(mut req: http.Request) -> http.Response {
        http.App.handle(mut req).with_header("X-Served-By", name)
    }
    ..
}
```

It can also answer without asking the app:

```blood
pub layer Lockdown(): http.App needs { http.App } {
    fn handle(mut req: http.Request) -> http.Response {
        if req.header("X-Staff") is .None { return http.Response.text(503, "The camp is closed. Stay in your cabins.") }
        http.App.handle(mut req)
    }
    ..
}
```

The `..` passes everything else through.

Add it to `main`:

```blood
fn serve() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        djugular.Config(settings())
        sql.sqlite.Open("camp.db", readers: 4)
        hemorm.Sql
        templatelet.Dir("templates")
        Urls
        Site.App
        djugular.Middleware()
        Lockdown()
        ServedBy("web-1")
    } {
        djugular.manage()?
    }
}
```

**The last one is the outermost.** Here `ServedBy` sees the request first and the response last. That's the reverse of Django's `MIDDLEWARE`.

> [!IMPORTANT]
> Always write the parentheses, even when there's nothing in them. Blood doesn't promise to keep the order of layers written without them.

Middleware can't use `djugular.Request`, which exists only once a view is chosen. To do something for one app's views, do it where you [mount the app](views.md#mount-an-app).

## Give every template a value

This is Django's context processors. Write a layer for `djugular.Shared`, and list it in `main`:

```blood
pub layer MissingPosters: djugular.Shared needs { hemorm.Db } {
    fn context(_request: djugular.Incoming) -> Vec<templatelet.Entry> fails { hemorm.Error } {
        let missing = User.objects().filter { u => u.is_active.eq(false) }.all()?
        [templatelet.entry("missing", missing)]
    }
}
```

Every template now has `{{ missing }}`, the login page and the admin included. If a view gives the same name, the view's value wins.

## CSRF

It works as in Django. Put `csrf_input` in every form that posts to your site:

```html
<form method="post">{{ csrf_input }} ... </form>
```

A `POST`, `PUT`, `PATCH` or `DELETE` without the right token is a 403. From JavaScript, send the token in an `X-CSRFToken` header. It's `{{ csrf_token }}` in a template. [Inertia](inertia.md#forms) sends it by itself.

The token is worked out only when a template uses it. That's also when the page gets its cookie, so your other pages can still be cached.

For something like a webhook, which can't send a token, name the path in `csrf_exempt` in the settings, and check the sender another way. A `*` at the end is everything under it, such as `/hooks/*`.

A form has to come from your own site, by the name in the `Host` header. If another of your sites posts to this one, list it in `csrf_trusted_origins`, such as `https://office.example.com`.

Once your site works over HTTPS, set `https: true` in the settings. Then djugular marks its cookies `Secure`, and refuses a form from the `http://` version of your site. Without the setting it does that only for a request that comes with `X-Forwarded-Proto: https`, which Caddy adds by itself and nginx doesn't.

## Let other sites in

A browser won't let a script on another site read your answers. `djugular.Cors` makes exceptions, which is what django-cors-headers does:

```blood
fn serve_api() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        djugular.Config(settings())
        sql.sqlite.Open("camp.db", readers: 4)
        hemorm.Sql
        templatelet.Dir("templates")
        Urls
        Site.App
        djugular.Middleware()
        djugular.Cors(djugular.CorsOptions { origins: ["https://parents.example.com"], paths: ["/api/"] })
    } {
        djugular.manage()?
    }
}
```

Put it after `djugular.Middleware()`. Name each site in full. `"*"` lets in everybody, but never with cookies: for those, set `credentials: true` and list the sites.

## Security headers

With no settings at all you get `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff` and `Referrer-Policy: same-origin`. Turn on `ssl_redirect` and `hsts_seconds` once your site works over HTTPS. `blood run -- check --deploy` tells you what's left.

## Content Security Policy

A policy tells the browser where scripts, styles and images may come from, so one that somebody slips into a page doesn't run. It's off until you write one:

```blood
fn strict() -> djugular.Settings {
    djugular.Settings {
        csp: [("default-src", "'self'"), ("script-src", "'self' 'nonce'"), ("img-src", "'self' https:")]
        ..settings()
    }
}
```

`'nonce'` allows the scripts you mark with `<script nonce="{{ csp_nonce }}">`, and it's different on every request. Start with `csp_report_only`, which takes the same list and blocks nothing: the browser's console says what it would have stopped.
