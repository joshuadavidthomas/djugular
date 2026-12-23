# Fable 5.2's advice on what djugular is missing

Written on 2026-12-23 by Fable 5.2, one of two models an agent gave the same brief to when [Josh asked for their advice](2026-12-23-josh-whole-framework.md#josh-asking-for-advice). The brief asked what was missing, for the API of the request path and of forms, about the admin, what to change in the drafts, and what order to write docs in. The text is unchanged, except that its title is gone and links to scratch files are now plain text.

I compiled and ran the request path I recommend against Blood 0.0.19 and the real `http` package (five tests pass). The form derive, ModelForm, sessions, CSRF and the admin are not compiled.

## Three most important recommendations

1. **Make the request a service, given once per request where the project mounts its apps.** The brief's "middleware cannot provide a per-request service" holds only when the views are provided at the root. Provide the views layer inside the request and they see it (compiled, with `@http.mount`).
   - **Reason:** views keep URL parameters as their only arguments, `render` can add `user` and `csrf_token` itself, and a view test needs no HTTP.
   - **Against:** one `provide` per request, at a cost I didn't measure, and each project writes the three-line mount.
2. **Don't let middleware order depend on a list of bare layers.** I confirmed `provide { Core, A, B }` and `provide { Core, B, A }` run identically. Ship Django's standard stack as one layer that takes options and runs in Django's order; custom middleware is a layer that takes an argument.
   - **Reason:** a silently ignored order is a security bug for sessions, CSRF and auth.
   - **Against:** you can't put your own middleware between two built-in ones.
3. **Give hemorm a runtime description of models and rows now, and write the admin's doc page before freezing hemorm and forms.** That means Django's `_meta`, get and set by field name, and queries by column name.
   - **Reason:** nothing can store a function that uses the database, so the admin, ModelForm and fixtures can only work from data.
   - **Against:** it roughly doubles hemorm's surface for a part that ships later.

## 1. What is missing

- **In the first version:** URLs and reverse, request and response, the standard middleware, settings as a struct, sessions, CSRF, messages, forms, auth (user, login, logout, `login_required`), static files, a test client, pagination, and the commands `runserver`, `migrate`, `createsuperuser` and `check`.
- **Password hashing is possible:** `std.crypto.argon2id` is public at v0.0.19, though marked unaudited. The brief's search missed it.
- **Leave out, with reasons:**
  - File uploads: I also found no multipart support.
  - Signals: a stored function can't use a service.
  - Class-based views: Blood has no inheritance.
  - Groups and permissions: they need many-to-many, which hemorm's draft lacks.
  - i18n, cache, email, formsets, content types and the admin: later.

## 2. The request path

This is condensed from what I compiled. In the probe these helpers live in the test package; they would be `djugular.*`.

```blood
// urls.py: paths, and the names `reverse` uses
@derive(http.Api)
pub service Blog {
    @http.get(path: "/posts/new/")
    fn post_new() -> http.Response fails { djugular.Error, hemorm.Error, http.Answered }
    @http.post(path: "/posts/new/")
    fn post_create() -> http.Response fails { djugular.Error, hemorm.Error, http.Answered }
}

// views.py
pub layer BlogViews: Blog needs { Request, hemorm.Db, templatelet.Templates } {
    fn post_new() -> http.Response fails { djugular.Error, hemorm.Error, http.Answered } {
        let _ = login_required()?
        render("blog/post_form.html", [templatelet.entry("form", blank<PostForm>())])?
    }
    fn post_create() -> http.Response fails { djugular.Error, hemorm.Error, http.Answered } {
        let author = login_required()?
        let form = bind<PostForm>(Request.post())
        match form.clean() {
            .Some(clean) => {
                let post = Post.objects().create(Post { title: clean.title, body: clean.body, author: hemorm.key(author.id) })?
                redirect(Blog.Url { prefix: "/blog" }.post_detail(post.id))
            }
            .None => render("blog/post_form.html", [templatelet.entry("form", form)])?
        }
    }
}

// the project's urls.py: `include`, and where a request's services are given
@derive(http.Api)
pub service Site {
    @http.mount(path: "/blog")
    fn blog(mut r: http.At<Blog.Routes>) -> http.Response
}
pub layer Urls: Site needs { hemorm.Db, templatelet.Templates } {
    fn blog(mut r: http.At<Blog.Routes>) -> http.Response {
        provide { Request.Of(incoming(r.req)), BlogViews } { Blog.handle(mut r) }
    }
}

pub layer XFrame(value: str): http.App needs { http.App } {
    fn routes(mut b: http.RouterBuilder) fails { http.RouteConflict } { http.App.routes(mut b)? }
    fn handle(mut req: http.Request) -> http.Response { http.App.handle(mut req).with_header("X-Frame-Options", value) }
}

test "a view without HTTP" {
    provide { hemorm.Memory, templatelet.Memory(templates()), Request.Fake(.Some("ada"), [("title", "")]), BlogViews } {
        assert Blog.post_create()?.status == 200
    }
}
```

- **Responses:** every view returns `http.Response`, so one view can render or redirect. `http.With<str>` in the README can't do both.
- **Redirects and `login_required`:** `fail http.Answered { answer: redirect(..) }` leaves the view early. Ran: an anonymous GET got 302 to the login page.
- **Reverse:** `Blog.Url { prefix }.post_detail(id)` returned `/blog/posts/1/`. For `{% url %}`, `Blog.contract()` lists each view's name and path (read in Blood's tests, not compiled by me).
- **Context processors:** `render` adds `user` and `csrf_token` from the request (compiled). `messages` would go the same way. Project extras come from the optional service the brief already tested.
- **GET and POST are two views on one path.** That differs from Django's `if request.method == "POST"`.
- **Middleware order:** with arguments, the last layer listed is outermost, the reverse of Django's `MIDDLEWARE`. With nested `provide`, the inner one is outermost.
- **Sessions:** a layer can't change its own state (refused: `cannot_mutate_immutable_borrow`). Blood's own stateful layers use `Shared<Mutex<..>>`, so sessions will need that or write straight to the store. Not compiled.
- **CSRF:** check it in the standard stack and take the token from `Request`. Not compiled.

## 3. Forms

```blood
@derive(forms.Form)                      // not written; I hand-wrote what it would emit
pub struct PostForm { @forms.Form(max_length: 200) title: str, body: str }
```

- **Binding:** bind from raw pairs (`http.Form.parse`), not `@http.form`, which answers 400 before the view runs.
- **Cleaning:** `form.clean()` returns `Option<PostForm>`, so cleaned data is the typed struct.
- **Showing it again:** `Form<T>` is a template value holding each field's typed text and errors. A test confirmed a bad post keeps `"hi"` and carries "This field is required."
- **Rendering:** use Django's own form templates through templatelet, so output can be compared with saved Django output.
- **Validation is pure,** because trait functions can't use services. Database checks go in the view with `form.add_error`. The cost is that Django's automatic unique check on a ModelForm becomes a manual step.
- **ModelForm:** build it at runtime from the model's description, `forms.for_model(Post.model(), ["title", "body"])`, with names checked by the `check` command. This is inferred. The argument against is that the names are no longer checked when you compile.

## 4. The admin

Not in the first version: it depends on every other part. Designing for it now changes:

- **Model description:** `ModelInfo` grows into `_meta`, with `verbose_name`, `help_text`, `blank`, `choices`, `editable`, default, relation target, ordering and a pure display function.
- **By-name access:** the model derive also emits get and set by field name over a shared value type.
- **Queries:** hemorm gets a core that filters, orders, searches and pages by column name, which the typed API builds on.
- **Field kinds:** email, slug, URL, date and decimal can't all be `str`.
- **Relations:** many-to-many.

## 5. What I would change in the drafts

- **`Post.f().title.icontains("x")`:** use Blood's trailing closure, `Post.objects().filter { p => p.title.icontains("blood").or(p.votes.gte(10)) }`. It compiled with hand-written types, and a wrong model or type is still refused. The cost is `QuerySet<M, F>` with two type parameters in signatures such as `get_object_or_404`.
- **`hemorm.key(ada.id)`:** it accepts any number. Prefer `ada.key()` (inferred).
- **Views as an `http.Api` service:** keep. It gives reverse URLs, `include` and a typed client. The cost is that every signature is written twice.
- **Struct contexts:** keep the derive for nested values, but also accept named entries (compiled). A struct checks nothing against a template parsed at runtime, and the README copies a model field by field to satisfy it.
- **Models as template values:** `{{ post.title }}` needs `Context` for `ForeignKey<T>`. The orphan rule then forces hemorm to know templatelet's value type, or a small shared package to hold it. I'd take the shared package (inferred). The argument against is a fourth package.
- **hemorm depending on `http`:** I'd rather not. It hands an ORM network and process permissions, and Blood's own `sql.Error` has no `http.Status`. But `http.Api` forces it. I confirmed djugular can own a trait and implement it for `hemorm.Error`, so a djugular-owned view derive could remove the dependency later, at a large build cost. Accept it for now and soften "each one works without the others".

## 6. Order for the remaining docs

1. A port of Django's polls tutorial, as one narrative Josh can review instead of seven reference pages.
2. Views: URLs, request, responses, test client.
3. Project: settings, middleware, sessions, CSRF, messages.
4. Forms.
5. A hemorm revision: model description, field kinds, many-to-many, closure filters.
6. Auth.
7. An admin sketch, before 4 to 6 are frozen.

## Decisions only Josh can make

- Whether the request is a service or an explicit parameter.
- Whether the admin ships after the first version, and whether its doc is written now.
- Whether the parts may depend on each other (`http`, a shared value package).
- Whether to ship a fixed `auth.User` or a swappable one, on unaudited Argon2 and BLAKE3.
- Whether to drop class-based views.
- Whether two views per form page (GET and POST) is acceptable.
- Names for the new parts.

## What I ran

Run with `blood test site` and `blood test p` in the stubs workspace.

- lib.blood and blog.blood: the request path and form, four tests.
- orphan.blood: a framework-owned trait on `hemorm.Error`.
- q.blood: closure filters. I deleted the two refused variants after running them.
- order.blood.txt and order2.blood.txt: layer order and the state refusal, renamed so they stop running. Their asserts fail on purpose to print the order.

The argon2, multipart, `Form.parse`, `Cookie.sign` and `sql.Error` facts are from reading Blood's source at v0.0.19, not from running it.
