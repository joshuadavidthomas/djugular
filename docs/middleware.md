# Middleware

> [!WARNING]
> What works: everything on this page except [CORS](#let-other-sites-in), `ssl_redirect`, `hsts_seconds`, `check --deploy` and the [Content Security Policy](#content-security-policy). Static files are only served with `debug` on.

djugular does the work of Django's standard middleware by itself, so you don't list any of it. Every request goes through the same steps:

1. It's read, once.
2. If it's for a name that isn't in `allowed_hosts`, it's refused.
3. If it's for a [static file](project.md#static-files), it gets the file.
4. If it changes something, its [CSRF token](#csrf) is checked.
5. Your middleware runs, and then the view.
6. An error becomes [a page, or JSON](views.md#stop-early). An address that's only missing its last slash is sent to the right one.
7. The [session](auth.md#sessions) is saved, and the answer gets its cookies and [security headers](#security-headers).

The options are in [settings](project.md#settings).

## Write your own

Middleware is a layer that wraps your views. It sees the request on the way in and the response on the way out:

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

It can use whatever a view can. This one is Django's `LoginRequiredMiddleware`:

```blood
pub layer Curfew(): http.App needs { http.App, djugular.Web } {
    fn handle(mut req: http.Request) -> http.Response {
        if !djugular.Request.path().starts_with("/accounts/") {
            if djugular.auth.turned_away() is .Some(answer) { return answer }
        }
        http.App.handle(mut req)
    }
    ..
}
```

`turned_away` gives you the redirect to the login page, or `.None` for somebody who's logged in.

Add it to `main`, after your URLs:

```blood
fn serve() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        djugular.Config(settings())
        djugular.Request.Current
        sql.sqlite.Open("camp.db", readers: 4)
        hemorm.Sql
        templatelet.Dir("templates")
        Urls
        Site.App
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

Your middleware doesn't see static files, or requests that were refused before it. When a view fails, it sees the status, but not the page, which is made afterwards. Headers it adds stay on that page.

To do something for one app's views, do it where you [mount the app](views.md#mount-an-app).

## Give every template a value

This is Django's context processors. Write a layer for `djugular.Shared`, and list it in `main`:

```blood
pub layer MissingPosters: djugular.Shared needs { hemorm.Db } {
    fn context() -> Vec<templatelet.Entry> fails { hemorm.Error } {
        let missing = User.objects().filter { u => u.is_active.eq(false) }.all()?
        [templatelet.entry("missing", missing)]
    }
}
```

Every template now has `{{ missing }}`, the login page and the admin included. To use the request, add `djugular.Request` to its `needs`. If a view gives the same name, the view's value wins.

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
        djugular.Request.Current
        sql.sqlite.Open("camp.db", readers: 4)
        hemorm.Sql
        templatelet.Dir("templates")
        Urls
        Site.App
        djugular.Cors(djugular.CorsOptions { origins: ["https://parents.example.com"], paths: ["/api/"] })
    } {
        djugular.manage()?
    }
}
```

Put it after your URLs. Name each site in full. `"*"` lets in everybody, but never with cookies: for those, set `credentials: true` and list the sites.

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
