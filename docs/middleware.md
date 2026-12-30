# Middleware

Middleware is code that runs around your views. In Django it's a list of classes. In djugular it's a function of your own, `visitors`, which answers everybody who comes to your site.

This one is Django's `LoginRequiredMiddleware`:

```blood
@derive(djugular.Serve)
fn visitors(mut req: http.Request) -> http.Response needs { djugular.Web, djugular.auth.Config } {
    if !djugular.Request.path().starts_with("/accounts/") {
        if djugular.auth.turned_away() is .Some(answer) { return answer }
    }
    provide { Urls, Site.Http.App } { http.App.handle(mut req) }
}
```

The last line finds the view and runs it. Anything above it happens before the view, and can answer instead. `turned_away` gives you the redirect to the login page, or `.None` for somebody who's logged in.

`visitors` can use whatever a view can: the request, the user, the database and your settings. If it needs something else, such as `djugular.capillary.Mailer`, add that to its `needs`.

To change what goes back, keep the answer:

```blood
fn from_the_camp(mut req: http.Request) -> http.Response needs { djugular.Web } {
    let answer = provide { Urls, Site.Http.App } { http.App.handle(mut req) }
    answer.with_header("X-Camp", "Redwater")
}
```

When a view fails, `answer` has its status, but not the page, which is made afterwards. Headers you add stay on that page.

If a rule is only for one app, write it where you [mount the app](views.md#mount-an-app) instead.

## Put it in main

`@derive(djugular.Serve)` makes `visitors.Server`, which is your whole site. List it last:

```blood
pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        tls.Unaudited
        djugular.Config(settings())
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        djugular.templatelet.Dir("templates")
        djugular.auth.Defaults
        visitors.Server
    } {
        djugular.manage()?
    }
}
```

What's the same for everybody goes in `main`, such as the database, and [auth's layers](auth.md#set-it-up), which `turned_away` reads. Nobody is visiting yet when `main` runs, so a layer that uses `djugular.Request` or the user goes in `visitors`, next to `Urls`. If you put it in `main`, the program doesn't compile.

## What djugular does for you

The rest of Django's standard middleware is built in, so you can't leave it out by mistake. For every request, djugular:

1. Refuses it if it's for a name that isn't in `allowed_hosts`.
2. Sends the file, if it's for a [static file](project.md#static-files).
3. Answers with a 404 if no view has that address, or a 405 if none takes that method. If only the last slash is missing, a `GET` is sent to the right address.
4. Checks the [CSRF token](#csrf), if the request changes something.
5. Runs [the middleware packages give](#middleware-from-a-package), such as `djugular.auth.Middleware`.
6. Calls `visitors`.
7. Turns an error into [a page, or JSON](views.md#stop-early).
8. Saves the [session](auth.md#sessions), and adds cookies and [security headers](#security-headers).

`visitors` is only called for a request that gets as far as step 6. The options are in [settings](project.md#settings).

## Middleware from a package

A package that has to see every request, such as [`djugular.auth`](auth.md#set-it-up) working out who's asking, writes a layer for `djugular.Middleware`, and you provide it in `main`. `djugular.Host` comes with `djugular.NoMiddleware`, which does nothing, and each layer you add wraps the one beneath it:

```blood
pub layer Cabins: djugular.Middleware needs { djugular.Middleware } {
    fn names() -> Vec<str> {
        let all = ["cabins"]
        for n in djugular.Middleware.names() { all.push(n.clone()) }
        all
    }
    fn request(visiting: djugular.Visiting) -> djugular.Visited {
        if visiting.incoming.path.starts_with("/lake/") { return djugular.Visited { visiting: visiting.clone(), answer: .Some(http.Response.text(403, "The lake is closed.")) } }
        djugular.Middleware.request(visiting)
    }
    fn response(move res: http.Response, visiting: djugular.Visiting) -> http.Response {
        djugular.Middleware.response(move res, visiting).with_header("X-Cabin", "Heron")
    }
    fn variable(name: str, visiting: djugular.Visiting) -> djugular.Visited {
        if name == "cabin" { return djugular.Visited { visiting: visiting.clone(), value: .Some(djugular.templatelet.text("Heron")) } }
        djugular.Middleware.variable(name, visiting)
    }
}
```

| Function | When it runs |
|---|---|
| `request` | After CSRF, before `visitors`. An `answer` is the request's answer |
| `response` | On the finished answer, on its way out |
| `variable` | When a template asks for a name that neither the view nor the project's templates have, such as `{{ user }}` |
| `names` | Whenever a package wants to check that `main` provides its middleware |

A layer in `main` can't see the request the way a view does, so each call gets it as a `djugular.Visiting`. Inside `provide { djugular.Request.Again(visiting) } { .. }`, it's the request again, and `djugular.visiting()` gives back what changed, such as the session, to keep for the rest of the request in the `Visited`.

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
provide {
    tls.Unaudited
    djugular.Config(settings())
    djugular.Workers
    sql.sqlite.Open("camp.db", readers: 4)
    djugular.hemorm.Sql
    djugular.templatelet.Dir("templates")
    djugular.auth.Defaults
    visitors.Server
    Lockdown()
    ServedBy("web-1")
} {
    djugular.manage()?
}
```

**The last one is the outermost.** Here `ServedBy` sees the request first and the answer last. That's the reverse of Django's `MIDDLEWARE`.

> [!IMPORTANT]
> Always write the parentheses, even when there's nothing in them. Blood doesn't promise to keep the order of layers written without them.

These layers run outside djugular's own steps, so they don't know who's logged in, and an answer they make themselves has no security headers.

## Add somebody else's

A package gives you a layer. What it wraps says where it goes:

| It wraps | Put it | It sees |
|---|---|---|
| `http.App` | In `visitors`, after `Site.Http.App` | What your views get, with the request and the user |
| `djugular.Website` | In `main`, after `visitors.Server` | Every request and every finished answer |

## Give every template a value

This is Django's context processors. Write a layer for `djugular.Shared`, and list it in `main`:

```blood
pub layer MissingPosters: djugular.Shared needs { djugular.hemorm.Db } {
    fn context() -> Vec<djugular.templatelet.Entry> fails { djugular.hemorm.Error } {
        let missing = User.objects().filter { u => u.is_active.eq(false) }.all()?
        [djugular.templatelet.entry("missing", missing)]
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
provide {
    tls.Unaudited
    djugular.Config(settings())
    djugular.Workers
    sql.sqlite.Open("camp.db", readers: 4)
    djugular.hemorm.Sql
    djugular.templatelet.Dir("templates")
    djugular.auth.Defaults
    visitors.Server
    djugular.Cors(djugular.CorsOptions { origins: ["https://parents.example.com"], paths: ["/api/"] })
} {
    djugular.manage()?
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
