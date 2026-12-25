# Email

> [!WARNING]
> Email isn't built yet. This page describes the plan.

```blood
fn welcome(user: djugular.auth.User) needs { djugular.mail.Mailer } fails { djugular.Error } {
    djugular.mail.send(.{
        to: [user.email.clone()]
        subject: "Welcome to Camp Redwater"
        body: "Hello, ${user.username}. You have the last counselor's cabin. Please don't move anything."
    })?
}
```

`send` comes back once the mail server has taken the message. It can still bounce later, or land in spam.

## Say how to send it

Provide `djugular.mail.Sender` in `main`, and tell it which way your mail goes:

```blood
pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    let settings = settings()
    let way: djugular.mail.Way = if settings.debug { .Console } else { .Smtp(djugular.env("EMAIL_URL")?) }
    provide {
        djugular.Config(settings)
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        hemorm.Sql
        templatelet.Dir("templates")
        djugular.mail.Sender(way)
        visitors.Server
    } {
        djugular.manage()?
    }
}
```

| Way | What happens |
|---|---|
| `.Smtp("smtp://user:password@mail.example.com")` | Your mail service sends it |
| `.Console` | It's printed, while you work on your site |

In a test, provide [`djugular.mail.Memory`](testing.md#test-what-a-view-does-elsewhere) instead, and look at what would have been sent.

An address for `.Smtp` starts with one of these. Your mail service says which it wants:

| | Port, unless you say | Encryption |
|---|---|---|
| `smtp://` | 587 | Starts right after connecting. This is Django's `EMAIL_USE_TLS` |
| `smtps://` | 465 | From the first byte. This is `EMAIL_USE_SSL` |

- **Your password is never sent in the open.** If the server can't encrypt, `send` fails. The exception is a server on your own computer, such as [Mailpit](https://mailpit.axllent.org) at `smtp://localhost:1025`. For one somewhere else on a network you trust, add `?encrypt=no`.
- **The server needs TLS 1.3,** the only version Blood has. Most mail services have it. If yours doesn't, the error says so.
- **Write `%40` for an `@` in the user or password,** `%3A` for a `:` and `%2F` for a `/`.

> [!CAUTION]
> Nobody has audited Blood's TLS.

Try it before you need it:

```sh
blood run -- sendtestemail office@example.com
```

## What a message can have

| Field | |
|---|---|
| `to`, `cc`, `bcc` | Lists of addresses. Nobody sees who's in `bcc` |
| `subject`, `body` | |
| `html` | The body again, as HTML. Keep `body` for people whose mail is plain text |
| `from_email` | Who it's from, if that isn't `from_email` in your [settings](project.md#settings) |
| `reply_to` | Where an answer goes |
| `attachments` | Files to send along |
| `headers` | Any others, such as `("List-Unsubscribe", "<https://example.com/stop/>")` |

An address is `robin@example.com`, or `Robin <robin@example.com>`. When the name is one somebody typed, let `address` put them together, because names have commas and quotes in them:

```blood
fn condolences(user: djugular.auth.User, form: Vec<u8>) needs { djugular.mail.Mailer } fails { djugular.Error } {
    djugular.mail.send(.{
        to: [djugular.mail.address("${user.first_name} ${user.last_name}", user.email)]
        reply_to: ["office@example.com"]
        subject: "About your son's canoe"
        body: "We found the canoe. The form is attached. Please sign both copies."
        attachments: [.{ name: "form-13.pdf", bytes: form.clone() }]
    })?
}
```

A message with a line break in an address, a subject or a header isn't sent. That's how strangers use a contact form to send mail of their own.

## Write it as a template

Put the text in `templates/email/welcome.txt`, and the HTML, if you want any, next to it in `welcome.html`. `template` fills in `body` and `html`:

```blood
@derive(templatelet.Context)
struct Welcome { user: djugular.auth.User, cabin: str }

fn settle_in(user: djugular.auth.User) needs { djugular.mail.Mailer, templatelet.Templates } fails { djugular.Error } {
    djugular.mail.send(.{
        to: [user.email.clone()]
        subject: "Your cabin"
        ..djugular.mail.template("email/welcome", Welcome { user: user.clone(), cabin: "Heron" })?
    })?
}
```

Values are escaped in the HTML and left alone in the text, so O'Brien stays O'Brien in both.

## When it can't be sent

`send` fails with a `djugular.Error`. If the mail server won't take one of the addresses, that's `MailRefused`:

```blood
fn invite(address: str) -> str needs { djugular.mail.Mailer } fails { djugular.Error } {
    try {
        djugular.mail.send(.{ to: [address.clone()], subject: "Come back to camp", body: "The new counselors are lovely." })?
        "Sent."
    } catch {
        djugular.Error.MailRefused { address, .. } => "The mail server won't write to $address."
        e => fail e
    }
}
```

Then nobody gets the message, the other addresses included. Django sends it to the rest and doesn't tell you.

Anything else, such as a wrong password or a server that isn't there, is a `Broken` that says what happened. `send` gives up after 10 seconds.

## Don't keep people waiting

Sending can take a second or more, and the visitor waits for it. In a view, [queue a task](drip.md) that sends it.

## Hear about errors

`ErrorReports` writes to you when a page fails. This is Django's `ADMINS`. Provide it after the site:

```blood
provide {
    djugular.Config(settings())
    djugular.Workers
    sql.sqlite.Open("camp.db", readers: 4)
    hemorm.Sql
    templatelet.Dir("templates")
    djugular.mail.Sender(.Smtp(djugular.env("EMAIL_URL")?))
    visitors.Server
    djugular.mail.ErrorReports(["office@example.com"])
} {
    djugular.manage()?
}
```

A report has the error, the page's address and the time. It doesn't have what the visitor typed, their cookies, or anything after the `?`. You get one letter an hour for the same error on the same page, and the next one says how many there were. With `debug` on, nothing is sent.

It's for pages that fail with a 500. A mistake that ends the program, such as dividing by zero, leaves nobody to write the letter. Whatever [starts your site again](project.md#deploy) can tell you about those.
