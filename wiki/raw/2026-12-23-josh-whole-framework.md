# Josh on the rest of the framework

Said in the same Claude Code session as [Josh on writing the docs first](2026-12-23-josh-docs-first.md), on 2026-12-23, after reading that the first drafts covered hemorm, templatelet and bloodline. Josh's messages and the agent's replies are in order. One sentence of links to the agent's own threads is left out of the second reply.

## Josh, on what's missing

> middleware? context processors? forms? etc what are we missing

## The agent's reply

> We're missing most of what makes it "arteries included". The gap to fix first is that **views in my draft can't see the request**. Middleware, sessions, `request.user`, context processors, CSRF and forms all depend on it, so I tried the main ones in Blood.
>
> | Piece | How it could work | Tested? |
> |---|---|---|
> | **Request** | Views take `req`, and so does `render(req, "post.html", ..)` | Views taking `req` works |
> | **Middleware** | A Blood layer around the whole app: it can refuse a request or change the response | Works |
> | **`request.user`** | A function you call, `current_user(req)?` | Works. Middleware can't attach the user by swapping in a service; the view still saw "nobody" |
> | **Context processors** | One service per project that adds shared values to every page. It can use the database | The service works; merging its values into a template isn't built |
> | **Forms** | Our own `@derive(forms.Form)` | Not built. Blood's form parsing answers a missing field with a 400 before the view runs, so you can't show the form again with errors |
>
> One catch for middleware: Blood's guide says bare layer names stack in a fixed order that ignores yours. Order matters for middleware, so the docs need an explicit way to set it.
>
> **The rest, in the order I'd add it:**
> 1. **Needed for a real site:** request and response helpers, URL includes and the `{% url %}` tag, middleware, settings and secrets, static files, error pages.
> 2. **Needed for logins:** forms, CSRF, sessions, messages, then auth. I found no public password hashing in Blood, and its cryptography is unaudited, so auth needs care.
> 3. **What people pick Django for:** the admin. It needs nearly everything above, plus model details at runtime.
> 4. **Useful, but can wait:** file uploads (I found no multipart support in Blood's `http`), email, cache, pagination, signals, background tasks, translations, generic views, feeds, sitemaps, and the `test`, `shell`, `startapp` and `loaddata` commands.
> 5. **Leave out for now:** GIS, flatpages, redirects, sites, admindocs.
>
> The hemorm docs have gaps too: many-to-many, reverse relations (`user.posts`), aggregates and `annotate`, `Meta` (ordering, constraints, table name), validation, `get_or_create`, `bulk_create`, custom managers and raw SQL.
>
> Next, I'd write one docs page on requests, views and middleware, then one on forms. The first will change the README, because its view needs `req`. Then auth and the admin, since the admin will show whether the model API holds up.
>
> **Is the admin in for the first version?** If so, I'd design model details and forms around it from the start; adding it later would probably mean changing both. I haven't changed the docs or wiki for any of this yet. Want me to start on the requests page?

## Josh, asking for advice

> get advice from fable 5.2 high and gpt 6.3 astra high in subagents

## The agent's reply, after the [advice](2026-12-23-advice-fable.md) [came back](2026-12-23-advice-astra.md)

> Both advisers agree on the big things, and between them they changed my mind on two. I reran their Blood tests and they pass.
>
> **Where they agree, and I do too**
> - **Admin:** leave it out of the first version, but design for it now. Models need to describe themselves at runtime (labels, choices, relations), or forms and the admin will force a rewrite later.
> - **Forms:** use our own derive that keeps what was typed plus the errors. Choose a form's fields explicitly, so a new model field never becomes editable by accident.
> - **Middleware:** ship Django's standard stack as one unit in a fixed order. Blood ignores the order of bare layer names, which is dangerous for sessions and CSRF.
> - **Docs:** write one full walkthrough before more reference pages. Astra suggests logging in and editing a blog post; Fable suggests porting Django's polls tutorial.
>
> **What I had wrong**
> - **Request-scoped data:** I said middleware can't give views the current user. It can, if the project builds its views inside each request. I also got a session that a view can change this way.
> - **Password hashing:** Blood does have Argon2 (`std.crypto.argon2id`), though it's marked unaudited and not for production.
> - **README view:** it returns `http.With<str>`, so it can't redirect. Views should return `http.Response`.
>
> **Where they differ**
>
> | | Fable | Astra | My pick |
> |---|---|---|---|
> | **Request** | A service views ask for | A value passed around | **Fable's.** `render` can add the user and CSRF token itself, and views can be tested without HTTP |
> | **Queries** | `.filter { p => p.title.icontains("x") }` | `let p = Post.fields()` | **Fable's.** It's shorter, but adds a second type parameter to `QuerySet` |
> | **hemorm depending on `http`** | Accept it for now | Remove it, and catch errors in views | **Accept it for now.** Catching errors in every view is worse, and our own view derive could remove it later |
> | **Model forms** | Built at runtime from a list of field names | A separate struct | **Astra's.** The compiler checks the fields |
>
> **Questions for you:**
> 1. Is the request a service? I'd say yes. The cost is a few lines of setup per app in each project.
> 2. Are you happy with separate GET and POST views for a form page? Blood's routing pushes us that way, and it replaces `if request.method == "POST"`.
> 3. Is the admin out of the first version, with its docs sketched early? I'd say yes.
> 4. Which walkthrough: the blog or polls? I'd pick the blog with login and editing, because it uses nearly every part.
>
> If you agree, I'll write the walkthrough first, update the README and hemorm docs to match, and record these decisions in the wiki.

## Josh, on hemorm and http

> what's the alternative to hemorm not depending on http?

## The agent's reply on hemorm and http

> **djugular can own the error statuses itself, and I just got that working.** hemorm then needs no `http` dependency, so I'd drop my "accept it for now" advice and do this instead.
>
> The dependency only existed because Blood's `http.Api` needs an HTTP status for every error a view lists, and only `http` or the package that owns the error can give it one. The alternative is for views to use djugular's version of that derive:
>
> ```blood
> @derive(djugular.Views)      // instead of @derive(http.Api)
> pub service Blog {
>     @http.get(path: "/posts/{id}/")
>     fn post_detail(id: i64) -> http.Response fails { djugular.Error, hemorm.Error }
> }
> ```
>
> `djugular.Views` runs Blood's own deriver, then swaps the one call that turns errors into responses for ours. It's 47 lines, and nothing else about views changes.
>
> **What I tested on Blood 0.0.19, with `http` removed from hemorm:**
> - A hemorm error, a djugular 404 and a login redirect each came back with the right status.
> - URL reversing and the generated test client still work.
> - An error type nobody gave a status is still refused when you compile.
> - templatelet's errors can be covered the same way, so it stays independent too.
>
> **The catch:** it relies on names inside Blood's `http` package that aren't meant for outside use, so a Blood update could break it. If one of those names changes, it should fail to compile rather than misbehave. We'd pin Blood's version anyway.
>
> **The other options are worse:**
>
> | Option | Problem |
> |---|---|
> | Catch database errors in every view | Repeated code in every view |
> | Write our own view derive from scratch | Rebuilds thousands of lines Blood already has |
> | Ask Blood to answer 500 for errors without a status | The cleanest fix, but not ours to schedule. Worth asking for, since it would let us delete the workaround |
>
> It also gives us one place to add Django's custom error pages and debug page later.
>
> If you're happy with that, I'll use `@derive(djugular.Views)` in the docs and record the decision in the wiki. The other questions still stand: request as a service, separate GET and POST views, admin after the first version, and the blog as the walkthrough.

## Josh, agreeing

> yes that all sounds good -- it's cheap to add the admin to the docs right now, let's not be lazy here. we don't have to build it yet, but why are you hesitant to write the docs
