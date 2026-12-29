# Testing

Tests are Blood tests, run with `blood test`. There's no test database to set up: provide `djugular.hemorm.Memory`, and each test has its own.

## Test a view

You don't need a URL or a server. Say what the request is, and call the view:

```blood
test "an incident needs a title" {
    provide {
        djugular.Host
        djugular.Config(settings())
        djugular.hemorm.Memory
        djugular.templatelet.Memory([("camp/form.html", "{{ form.title.errors }}")])
    } {
        djugular.testing.create_tables()?
        let robin = djugular.auth.create_user("robin", "robin@example.com", "correct horse")?
        let request = djugular.auth.as_user(djugular.testing.post("/incidents/new/", [("title", "")]), robin)

        provide { djugular.Request.Of(request), IncidentViews } {
            let page = Incidents.create()?
            assert page.status == 200
        }
    }
}
```

`create_tables` makes the tables straight from your models. It doesn't run your migrations, so it's quick. If a test needs the rows that your migrations add, use `djugular.testing.run_migrations()?`. Neither makes [permissions](auth.md#permissions); call `djugular.auth.sync_permissions()?` after it when a test gives some out.

`djugular.auth.as_user(request, user)` makes the request come from somebody who's logged in.

## Test the whole site

`djugular.testing.client()` goes through everything a visitor does, `visitors` and the CSRF check included, and keeps cookies between requests:

```blood
test "strangers are sent to log in" {
    provide {
        djugular.Host
        djugular.Config(settings())
        djugular.hemorm.Memory
        djugular.templatelet.Dir("templates")
        djugular.capillary.Memory
        djugular.auth.Defaults
        djugular.auth.Middleware
        djugular.auth.Letters
        visitors.Server
    } {
        djugular.testing.create_tables()?
        let client = djugular.testing.client()

        let page = client.get("/incidents/new/")
        assert page.status == 302
        assert page.header("Location") == .Some("/accounts/login/?next=/incidents/new/")
    }
}
```

`client.post(path, [("title", "Lights under the lake")])` sends a form, with a CSRF token. `djugular.auth.login_client(mut client, user)?` skips the login page, and `djugular.auth.mfa.login_2fa_client(mut client, user)?` the second step too. `client.keep(name, value)` gives the client a cookie. With `debug` off (the default in `Settings`), `Config` indexes `static_dirs` on first static access so tests exercise hashed static URLs without starting `runserver`. With `debug` on, templates calling `static(...)` check `static_dirs` on disk.

For a React, Vue or Svelte page, [`djugular.inertia.read_page`](inertia.md#test-it) reads its props.

## Fill the database

When a test needs a row and doesn't care what's in it, use [a specimen](specimens.md):

```blood
fn an_incident() -> Incident needs { djugular.hemorm.Db } fails { djugular.hemorm.Error } {
    djugular.specimens.create(Incident.specimen(1))?
}
```

## Test what a view does elsewhere

Provide something that remembers instead of acting:

| Provide | Then look at |
|---|---|
| `djugular.capillary.Memory` | `djugular.capillary.outbox()` |
| `djugular.cache.Memory(.{})` | `djugular.cache.get(..)?` / `fetch(..)?` |
| `djugular.drip.Immediate` | What the task did. It runs right away |
| `djugular.files.Memory` (and `djugular.files.Serve`, to fetch `/media/...`) | The name you got back, and `djugular.files.open(..)?` |

```blood
test "new counselors get a welcome" {
    provide { djugular.capillary.Memory } {
        welcome("robin@example.com")?
        assert djugular.capillary.outbox()[0].subject == "Welcome"
    }
}
```

A function that sends mail says so in its `needs`. A test that forgets to provide a mailer doesn't compile, so no test sends real mail by accident. `djugular.capillary.Memory`, `outbox()` and `djugular.capillary.deliver_mail()` come with the `djugular.capillary` package, so a test that looks at mail needs it in `test_deps` or `deps`.

What a view sends with `send_later` waits in the database, and in a test there's no `runserver` to send it. Do its rounds yourself. `deliver_mail` asks the `LetterBuilder` to write the account pages' letters, so provide `djugular.auth.Letters` (or `djugular.capillary.NoLetters`):

```blood
test "somebody forgot their password" {
    provide {
        djugular.Host
        djugular.Config(settings())
        djugular.hemorm.Memory
        djugular.templatelet.Dir("templates")
        djugular.capillary.Memory
        djugular.auth.Defaults
        djugular.auth.Middleware
        djugular.auth.Letters
        visitors.Server
    } {
        djugular.testing.create_tables()?
        let _ = djugular.auth.create_user("robin", "robin@example.com", "correct horse")?
        let client = djugular.testing.client()
        let _ = client.post("/accounts/password_reset/", [("email", "robin@example.com")])
        assert djugular.capillary.outbox().is_empty()

        djugular.capillary.deliver_mail()?
        assert djugular.capillary.outbox()[0].to == ["robin@example.com"]
    }
}
```
