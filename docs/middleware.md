# Middleware

> [!WARNING]
> What works: everything on this page except [CORS](#let-other-sites-in), `ssl_redirect`, `hsts_seconds`, `check --deploy` and the [Content Security Policy](#content-security-policy). Static files are only served with `debug` on.

Middleware is code that runs around your views. In Django it's a list of classes. In djugular it's a function of your own, `visitors`, which answers everybody who comes to your site.

This one is Django's `LoginRequiredMiddleware`:

```blood
@derive(djugular.Serve)
fn visitors(mut req: http.Request) -> http.Response needs { djugular.Web } {
    if !djugular.Request.path().starts_with("/accounts/") {
        if djugular.auth.turned_away() is .Some(answer) { return answer }
    }
    provide { Urls, Site.App } { http.App.handle(mut req) }
}
```

The last line finds the view and runs it. Anything above it happens before the view, and can answer instead. `turned_away` gives you the redirect to the login page, or `.None` for somebody who's logged in.

`visitors` can use whatever a view can: the request, the user, the database and your settings. If it needs something else, such as `djugular.mail.Mailer`, add that to its `needs`.

To change what goes back, keep the answer:

```blood
fn from_the_camp(mut req: http.Request) -> http.Response needs { djugular.Web } {
    let answer = provide { Urls, Site.App } { http.App.handle(mut req) }
    answer.with_header("X-Camp", "Redwater")
}
```

When a view fails, `answer` has its status, but not the page, which is made afterwards. Headers you add stay on that page.

If a rule is only for one app, write it where you [mount the app](views.md#mount-an-app) instead.

## Put it in main

`@derive(djugular.Serve)` makes `visitors.Server`, which is your whole site. List it last:

```blood
fn serve() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        djugular.Config(settings())
        sql.sqlite.Open("camp.db", readers: 4)
        hemorm.Sql
        templatelet.Dir("templates")
        visitors.Server
    } {
        djugular.manage()?
    }
}
```

What's the same for everybody goes in `main`, such as the database. Nobody is visiting yet when `main` runs, so a layer that uses `djugular.Request` or the user goes in `visitors`, next to `Urls`. If you put it in `main`, the program doesn't compile.

## What djugular does for you

The rest of Django's standard middleware is built in, so you can't leave it out by mistake. For every request, djugular:

1. Refuses it if it's for a name that isn't in `allowed_hosts`.
2. Sends the file, if it's for a [static file](project.md#static-files).
3. Answers with a 404 if no view has that address, or a 405 if none takes that method. If only the last slash is missing, a `GET` is sent to the right address.
4. Checks the [CSRF token](#csrf), if the request changes something.
5. Calls `visitors`.
6. Turns an error into [a page, or JSON](views.md#stop-early).
7. Saves the [session](auth.md#sessions), and adds cookies and [security headers](#security-headers).

`visitors` is only called for a request that gets as far as step 5. The options are in [settings](project.md#settings).

## See every request

To see everything, static files and refused requests included, wrap the whole site in a layer:

```blood
pub layer ServedBy(name: str): djugular.Website needs { djugular.Website } {
    fn handle(mut req: http.Request) -> http.Response {
        djugular.Website.handle(mut req).with_header("X-Served-By", name)
    }
    ..
}
```

It sees the finished answer. It can also answer by itself:

```blood
pub layer Lockdown(): djugular.Website needs { djugular.Website } {
    fn handle(mut req: http.Request) -> http.Response {
        if req.header("X-Staff") is .None { return http.Response.text(503, "The camp is closed. Stay in your cabins.") }
        djugular.Website.handle(mut req)
    }
    ..
}
```

The `..` passes everything else through. Put them in `main` after `visitors.Server`:

```blood
fn serve_in_lockdown() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        djugular.Config(settings())
        sql.sqlite.Open("camp.db", readers: 4)
        hemorm.Sql
        templatelet.Dir("templates")
        visitors.Server
        Lockdown()
        ServedBy("web-1")
    } {
        djugular.manage()?
    }
}
```

**The last one is the outermost.** Here `ServedBy` sees the request first and the answer last. That's the reverse of Django's `MIDDLEWARE`.

> [!IMPORTANT]
> Always write the parentheses, even when there's nothing in them. Blood doesn't promise to keep the order of layers written without them.

These run outside djugular's own steps, so they don't know who's logged in, and an answer they make themselves has no security headers.

## Add somebody else's

A package gives you a layer. What it wraps says where it goes:

| It wraps | Put it | It sees |
|---|---|---|
| `http.App` | In `visitors`, after `Site.App` | What your views get, with the request and the user |
| `djugular.Website` | In `main`, after `visitors.Server` | Every request and every finished answer |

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

Every template a view uses now has `{{ missing }}`, the login page and the admin included. Your error pages don't. If a view gives the same name, the view's value wins.

If the value depends on who's visiting, provide the layer in `visitors` instead, before `Urls`.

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
        visitors.Server
        djugular.Cors(djugular.CorsOptions { origins: ["https://parents.example.com"], paths: ["/api/"] })
    } {
        djugular.manage()?
    }
}
```

Put it after `visitors.Server`. Name each site in full. `"*"` lets in everybody, but never with cookies: for those, set `credentials: true` and list the sites.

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
