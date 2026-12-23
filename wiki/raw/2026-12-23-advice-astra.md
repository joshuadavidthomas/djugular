# GPT 6.3 Astra's advice on what djugular is missing

Written on 2026-12-23 by GPT 6.3 Astra, one of two models an agent gave the same brief to when [Josh asked for their advice](2026-12-23-josh-whole-framework.md#josh-asking-for-advice). The brief asked what was missing, for the API of the request path and of forms, about the admin, what to change in the drafts, and what order to write docs in. The text is unchanged, except that links to scratch files are now plain text.

## Three recommendations

1. **Design the editable blog before expanding the feature list.** A signed-in author editing a post exercises nearly every missing contract. The downside is committing to cross-package interfaces before templatelet exists.
2. **Keep Blood’s HTTP machinery and give djugular an explicit request value.** This preserves generated routing, reverse URLs and testing while making session changes visible. The cost is an adapter between HTTP operations and views.
3. **Make forms independent, with model integration and admin in mind from day one.** Forms need their own representation of invalid input. This costs more upfront than deriving forms directly from models.

These are proposals. Josh’s existing decisions stand.

## 1. What belongs in v1

I’d define v1 by whether someone can build and test a conventional database-backed website.

| Include | Defer |
|---|---|
| Routing, reverse URLs, views, middleware, HTML responses, error pages | Generic class-based views, DRF equivalents |
| Sessions, authentication, login/logout, basic permissions, CSRF, flash messages | Password resets, social login, comprehensive authorization |
| Forms, model forms, widgets, validation | Formsets, uploads, storage backends |
| Static URL generation, development serving, configuration, management commands, application registration | Asset pipeline, email, caching, internationalization, background jobs |
| In-memory HTTP client, database isolation, saved Django behavior tests | Full admin |

The strongest objection is that even this is substantial. Release templatelet independently first. Follow it with enough HTTP to serve a page, then persistence and the editable blog. Avoid waiting for the entire framework to be useful.

## 2. The request path

Keep `http.Api`. Blood already generates URL builders, clients, mounting and dispatch. Use `http.Response` for browser endpoints.

```blood
@derive(http.Api)
pub service Blog {
    @http.post(path: "/posts/{id}/edit/")
    @http.request(req)
    fn save(req: http.Request, id: i64) -> http.Response
}

layer Frame(policy: str): http.App needs { http.App } {
    fn handle(mut req: http.Request) -> http.Response {
        http.App.handle(mut req)
            .with_header("X-Frame-Options", policy)
    }
    ..
}
```

**Verified:** parameterized wrappers stack with the last outermost. Reversing two bare wrappers did not reverse execution. Document this prominently. Provide one opinionated default stack, with constructor arguments for ordered custom wrappers. The objection is that Django developers expect request order to match declaration order.

Inside the HTTP adapter, open a djugular request, invoke an ordinary view, then finalize the response.

```blood
fn save(req: http.Request, id: i64) -> http.Response {
    let r = open_request(req)
    let res = try { update(mut r, id)? } catch {
        djugular.Error.NotFound => http.Response.status(404)
        _ => http.Response.status(500)
    }
    finish(r, move res)
}
```

This shape compiled and ran with stub request state. Real opening and finalization also need error handling. Generate this repetitive adapter eventually.

- **Sessions and auth.** Expose `r.session` and `r.user` as an explicit principal, anonymous or authenticated. Resolve once per request. Use server-side sessions, rotate on login, flush on logout, save modifications on successful responses and vary on cookie access. Eager resolution is simpler but can waste queries.
- **Context processors.** Give `djugular.render(r, name, context)` a project-provided `Shared.context(r)` service. Merge framework values, project values, then page values. Pass safe projections of user and request. A single service sacrifices Django’s plug-and-play processor list but permits database access.
- **CSRF.** Follow [Django’s protocol](https://docs.djangoproject.com/en/6.1/ref/csrf/), including masked tokens, cookie issuance, unsafe-method checks, Origin and HTTPS Referer validation, 403 responses and login rotation. Keep `{% csrf_token %}` in templatelet, supplied by web rendering. This complicates standalone rendering but preserves existing templates.
- **Redirects.** Use generated reverse URLs. A convenience `djugular.redirect(url)` should default to Django’s 302.

```blood
http.Response.status(302)
    .with_header("Location", Blog.Url {}.detail(id))
```

**Important qualification:** I successfully provided a fresh read-only `Current` service by constructing `Views` and `Blog.App` *inside* `Site.handle`. Two requests saw different users. Mutating captured layer state was refused. This approach deserves consideration for read-only context, though explicit state remains my preference for sessions.

## 3. Forms and validation

Separate raw submission, presentation and successful typed values. An invalid form is an expected result. Reserve `fails` for operational errors.

Proposed public syntax, with the derive untested:

```blood
@derive(forms.Form)
struct PostEdit {
    @forms.Form(max_length: 200) title: str
}
```

The following control flow compiled with handwritten binding and application methods:

```blood
match PostEdit.bind(pairs) {
    .Err(form) => http.Response.ok(
        templatelet.render("edit.html", form)?
    ).with_content_type("text/html; charset=utf-8")

    .Ok(edit) => {
        edit.apply(mut post)
        post.save()?
        http.Response.status(302)
            .with_header("Location", Blog.Url {}.detail(post.id))
    }
}
```

GET supplies an unbound form initialized from the instance. POST supplies ordered key/value pairs, including an empty submission. Preserve repeated keys, raw values, field errors, non-field errors, codes and parameters. Render escaped widget values and accessible error associations.

Avoid `@http.form` for this path. I reproduced its premature 400. Blood’s `Form.get_cloned` also chooses the first repeated value. Django chooses the last for scalar access.

For ModelForm, derive an explicit editable projection, inherit model constraints, allow overrides, run cross-field and model validation, then apply validated changes to an authorized instance. Keep creation separate so server-owned fields such as author are supplied explicitly. The drawback is repeated field declarations. The benefit is preventing newly added model fields from silently becoming writable, consistent with [Django’s ModelForm guidance](https://docs.djangoproject.com/en/6.1/topics/forms/modelforms/).

## 4. Admin

**Design for it now, ship it later.** Admin is arguably Django’s strongest selling point, making postponement costly. It also requires permissions, sessions, forms, pagination, related-object selection, static assets and auditing.

Generate reusable model metadata now. Include stable app/model identity, ordered fields, labels, help text, choices, defaults, editability, distinct blank/null semantics, relationships and constraints. Support field selection, read-only presentation, scoped relationship choices and explicit registration. Keep presentation metadata separate from migration state.

## 5. Changes to the drafts

- **`Post.f()`** — Rename to `Post.fields()` and teach `let p = Post.fields()`. Keep typed predicates. I also compiled `Post.title().icontains("x")` using a handwritten method. It reads well but consumes the model’s method namespace. Automatic generation remains unverified.
- **`http.Api`** — Keep it. Show generated `Blog.Url` and `Blog.Client` immediately to justify the duplicated signatures.
- **Struct contexts** — Keep them as the default. Also accept dynamic `templatelet.Value.Map` for forms, processors and saved fixtures. Runtime template names still permit typos.
- **hemorm → HTTP** — Remove the dependency. I removed it from the private stub and ran the HTTP tests successfully using boundary catches. More boilerplate is preferable to granting a standalone ORM HTTP capabilities.
- **`get_object_or_404`** — Use `get()`, catching only `DoesNotExist`. The supplied stub uses `first()` and hides duplicate rows. Django explicitly propagates that error.

## 6. Documentation order

1. Editable blog walkthrough and HTTP testing.
2. URLs, requests, responses, errors and middleware.
3. Request-aware rendering, context processors, static URLs and CSRF.
4. Forms, widgets and validation.
5. Revised model metadata, ModelForm and migrations.
6. Sessions, authentication, permissions and messages.
7. Configuration, commands, deployment limitations and compatibility matrix.

This order exposes integration problems early. Its drawback is revisiting the walkthrough as contracts settle.

## Verification

`blood check` and all eight scratch tests passed on 0.0.19. See request scope, middleware, adapter and forms. ORM and template bodies remain stubs. Real Django probes confirmed binding, escaping, repeated values and context precedence.

One correction to the brief: `std.crypto.argon2id` is public and ran successfully. Blood’s pinned `std/crypto/argon2.blood` explicitly warns against production use. I found no multipart support in `pkg/http`. Security implementations, generated forms and real persistence remain unverified.

## Decisions only Josh can make

- Is v1 an editable website framework, or does the Django promise require admin on day one?
- Is explicit request state worth the adapter ceremony?
- Should the public ORM favor `Post.fields()` or shorter lookup syntax?
- Is the first release explicitly experimental while Blood’s security dependencies mature?
