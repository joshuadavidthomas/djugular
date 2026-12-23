# Testing

> [!WARNING]
> This describes testing as it should be. None of it is built yet.

Tests are Blood tests, run with `blood test`. There's no test database to set up: provide `hemorm.Memory`, and each test has its own.

## Test a view

You don't need a URL or a server. Say what the request is, and call the view:

```blood
test "a post needs a title" {
    provide {
        djugular.Host
        djugular.Config(settings())
        hemorm.Memory
        templatelet.Memory([("blog/form.html", "{{ form.title.errors }}")])
    } {
        djugular.testing.create_tables()?
        let ada = djugular.auth.create_user("ada", "ada@example.com", "correct horse")?
        let request = djugular.testing.post("/posts/new/", [("title", "")]).as_user(ada)

        provide { djugular.Request.Of(request), BlogViews } {
            let page = Blog.create()?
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

        let page = client.get("/posts/new/")
        assert page.status == 302
        assert page.header("Location") == .Some("/accounts/login/?next=/posts/new/")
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
test "signing up sends a welcome" {
    provide { djugular.mail.Memory } {
        welcome("ada@example.com")?
        assert djugular.mail.outbox()[0].subject == "Welcome"
    }
}
```

A function that sends mail says so in its `needs`. A test that forgets to provide a mailer doesn't compile, so no test sends real mail by accident.
