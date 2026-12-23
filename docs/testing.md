# Testing

> [!WARNING]
> This describes testing as it should be. None of it is built yet.

Tests are Blood tests, run with `blood test`. There's no test database to set up: provide `hemorm.Memory`, and each test has its own.

## Test a view

You don't need a URL or a server. Say what the request is, and call the view:

```blood
test "an incident needs a title" {
    provide {
        djugular.Host
        djugular.Config(settings())
        hemorm.Memory
        templatelet.Memory([("camp/form.html", "{{ form.title.errors }}")])
    } {
        djugular.testing.create_tables()?
        let robin = djugular.auth.create_user("robin", "robin@example.com", "correct horse")?
        let request = djugular.testing.post("/incidents/new/", [("title", "")]).as_user(robin)

        provide { djugular.Request.Of(request), IncidentViews } {
            let page = Incidents.create()?
            assert page.status == 200
        }
    }
}
```

## Test the whole site

`djugular.testing.client()` goes through your URLs and middleware, and keeps cookies between requests:

```blood
test "strangers are sent to log in" {
    provide {
        djugular.Host
        djugular.Config(settings())
        hemorm.Memory
        templatelet.Dir("templates")
        Urls
        Site.App
        djugular.Middleware()
    } {
        djugular.testing.create_tables()?
        let client = djugular.testing.client()

        let page = client.get("/incidents/new/")
        assert page.status == 302
        assert page.header("Location") == .Some("/accounts/login/?next=/incidents/new/")
    }
}
```

`client.login(user)` skips the login page. The client sends a CSRF token for you.

## Test what a view does elsewhere

Provide something that remembers instead of acting:

| Provide | Then look at |
|---|---|
| `djugular.mail.Memory` | `djugular.mail.outbox()` |
| `djugular.cache.Memory` | `djugular.cache.get(..)?` |
| `djugular.tasks.Immediate` | What the task did. It runs right away |
| `djugular.files.Memory` | The name you got back |

```blood
test "new counselors get a welcome" {
    provide { djugular.mail.Memory } {
        welcome("robin@example.com")?
        assert djugular.mail.outbox()[0].subject == "Welcome"
    }
}
```

A function that sends mail says so in its `needs`. A test that forgets to provide a mailer doesn't compile, so no test sends real mail by accident.
