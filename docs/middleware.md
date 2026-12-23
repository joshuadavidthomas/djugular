# Middleware

> [!WARNING]
> This describes middleware as it should be. None of it is built yet.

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
fn serve() needs { djugular.Host } fails { djugular.Error } {
    provide {
        djugular.Config(settings())
        hemorm.Sqlite("camp.db")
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

It works as in Django. Put the tag in every form that posts to your site:

```html
<form method="post">{% csrf_token %} ... </form>
```

A `POST`, `PUT`, `PATCH` or `DELETE` without the right token is a 403. From JavaScript, send the token in an `X-CSRFToken` header.

For something like a webhook, which can't send a token, name the path in `csrf_exempt` in the settings, and check the sender another way.

## Security headers

With no settings at all you get `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff` and `Referrer-Policy: same-origin`. Turn on `ssl_redirect` and `hsts_seconds` once your site works over HTTPS. `blood run -- check --deploy` tells you what's left.
