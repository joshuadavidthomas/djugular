# Email

> [!WARNING]
> This describes email as it should be. None of it is built yet.

```blood
fn welcome(user: djugular.auth.User) needs { djugular.mail.Mailer } fails { djugular.Error } {
    djugular.mail.send(djugular.mail.Message {
        to: [user.email.clone()]
        subject: "Welcome to Camp Redwater"
        body: "Hello, ${user.username}. You have the last counselor's cabin. Please don't move anything."
    })?
}
```

`html` adds an HTML version, and `from_email` changes who it's from. Otherwise that's `from_email` in your [settings](project.md#settings).

To write the body as a template, use `templatelet.render`, which gives you text rather than a response:

```blood
fn body(user: djugular.auth.User) -> str needs { templatelet.Templates } fails { templatelet.Error } {
    templatelet.render("email/welcome.txt", user)?
}
```

## Say how to send it

Provide one of these in `main`:

| Provide | What happens |
|---|---|
| `djugular.mail.Smtp("smtp://user:password@mail.example.com:587")` | It's sent |
| `djugular.mail.Console` | It's printed, while you work on your site |
| `djugular.mail.Memory` | It's kept, for [a test](testing.md#test-what-a-view-does-elsewhere) to look at |

Sending is slow. In a view, [queue a task](tasks.md) that sends it.
