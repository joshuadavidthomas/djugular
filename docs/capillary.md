# Email

capillary is email. Send a message from a view without making the visitor wait, or send it at once from a command or task.

```blood
fn welcome(user: djugular.auth.User) needs { djugular.hemorm.Db, djugular.capillary.Mailer } fails { djugular.Error, djugular.hemorm.Error } {
    djugular.capillary.send_later(.{
        to: [user.email.clone()]
        subject: "Welcome to Camp Redwater"
        body: "Hello, ${user.username}. You have the last counselor's cabin. Please don't move anything."
    })?
}
```

There are two ways to send a message:

| | |
|---|---|
| `send_later` | Saves it in your database, and `Draining` sends it a moment later, while `runserver` serves the site. Use this in views |
| `send` | Sends it now, and comes back when the mail server has taken it. Use this in a command or a [task](drip.md) |

`send_later` doesn't keep the visitor waiting, and the message is deleted once it's sent. In a [transaction](hemorm.md#transactions), the message is saved with everything else, so if that fails, nothing is sent. `send` can't be taken back, and on SQLite nobody else can save anything until your transaction ends, so don't use it in one.

A message that was taken can still bounce, or land in spam.

## Set it up

1. `djugular.capillary` is a package of its own, next to `djugular`. Add `Dep { name: "djugular.capillary", caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio] }` to `deps` in your site's `package.blood`. It has all of mail: what a message is, `Mailer`, `send`, `send_later`, `template`, `app()`, `Memory`, and what sends it: `Sender`, `Draining`, `ErrorReports` and `sendtestemail`.
2. Add `djugular.capillary.app()` to `apps` in your [settings](project.md#settings). It has the table where messages wait.
3. Set `site_url` to your site's address, such as `https://camp.example.com`. Links in mail start with it. With `debug` on you can leave it out, and they go to your own computer.
4. Provide `djugular.capillary.Sender` in `main`, and tell it which way your mail goes and who it's from. `djugular.capillary.Draining` sends what `send_later` saved while `runserver` serves the site, and the letters from [`ErrorReports`](#hear-about-errors). Without those, provide `djugular.capillary.NoErrorReports`. Some letters are written only when they're sent, such as [the account pages'](auth.md#forgotten-passwords), so `Draining` asks a `djugular.capillary.LetterBuilder` for them: provide `djugular.auth.Letters` with [`djugular.auth`](auth.md#set-it-up), or `djugular.capillary.NoLetters` without it. Call `djugular.capillary.manage()` before `djugular.manage()`: it runs `sendtestemail`, and checks `site_url` before `runserver` and `check`:

```blood
pub fn main() needs { djugular.Host } fails { djugular.Error, djugular.env.Error, sql.Error } {
    let settings = settings()
    let way: djugular.capillary.Way = if settings.debug { .Console } else { .Smtp(djugular.env.get("EMAIL_URL")?) }
    provide {
        djugular.Config(settings)
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        djugular.templatelet.Dir("templates")
        djugular.capillary.Sender(way, from: "Camp Redwater <office@example.com>")
        djugular.capillary.Draining
        djugular.capillary.NoErrorReports
        djugular.capillary.NoLetters
        visitors.Server
    } {
        if djugular.capillary.manage()? { return }
        djugular.manage()?
    }
}
```

| Way | What happens |
|---|---|
| `.Smtp("smtp://user:password@mail.example.com")` | Your mail service sends it |
| `.Console` | It's printed, while you work on your site. With `debug` off the program stops, because mail can have links in it that let people in |

In a test, provide [`djugular.capillary.Memory`](testing.md#test-what-a-view-does-elsewhere) instead, and look at what would have been sent.

An address for `.Smtp` starts with one of these. Your mail service says which it wants:

| | Port, unless you say | Encryption |
|---|---|---|
| `smtp://` | 587 | It connects without, then switches it on before anything is said. This is Django's `EMAIL_USE_TLS` |
| `smtps://` | 465 | On from the start. This is `EMAIL_USE_SSL` |

- **Your password is never sent in the open.** If the server can't encrypt, nothing is sent. The exception is a server on your own computer, such as [Mailpit](https://mailpit.axllent.org) at `smtp://localhost:1025`. For one somewhere else on a network you trust, add `?encrypt=no`.
- **The server needs TLS 1.3,** the only version Blood has. Most mail services have it. If yours doesn't, the error says so.
- **Write symbols in the user or password as codes:** `%40` for `@`, `%3A` for `:`, `%2F` for `/`, `%3F` for `?`, `%23` for `#` and `%25` for `%`.

> [!CAUTION]
> Nobody has audited Blood's TLS.

Try it before you need it. `djugular.capillary.manage()` runs this, and says it did, so `main` stops there:

```sh
blood run -- sendtestemail office@example.com
```

## What a message can have

| Field | |
|---|---|
| `to`, `cc`, `bcc` | Lists of addresses. Nobody sees who's in `bcc` |
| `subject`, `body` | A message needs a subject, and something in `body`, `html` or `attachments` |
| `html` | The body again, as HTML. Keep `body` for people whose mail is plain text |
| `from_email` | Who it's from, if not the one you gave `Sender` |
| `reply_to` | Where an answer goes |
| `attachments` | Files to send along. Each has a `name`, its `bytes`, and a `content_type` if the name doesn't say enough |
| `headers` | Any others, such as `("List-Unsubscribe", "<https://example.com/stop/>")` |

An address is `robin@example.com`, or `Robin <robin@example.com>`. When the name is one somebody typed, let `address` put them together, because names have commas and quotes in them:

```blood
fn condolences(user: djugular.auth.User, form: Vec<u8>) needs { djugular.hemorm.Db, djugular.capillary.Mailer } fails { djugular.Error, djugular.hemorm.Error } {
    djugular.capillary.send_later(.{
        to: [djugular.capillary.address(user.full_name(), user.email)]
        reply_to: ["office@example.com"]
        subject: "About your son's canoe"
        body: "We found the canoe. The form is attached. Please sign both copies."
        attachments: [.{ name: "form-13.pdf", bytes: form.clone() }]
    })?
}
```

A message with a line break anywhere but its body isn't sent, and neither is one with two addresses in one string. That's how strangers use a contact form to send mail of their own.

The part of an address before the `@` has to be in plain letters. After it, `bücher.example` is fine.

Everybody in `to` and `cc` sees the others. To write to all the parents, send each their own.

## Write it as a template

Put the text in `templates/email/welcome.txt`. If you want HTML too, put it next to that in `welcome.html`. `template` fills in `body` and `html`:

```blood
@derive(djugular.templatelet.Context)
struct Welcome { user: djugular.auth.User, cabin: str }

fn settle_in(user: djugular.auth.User) needs { djugular.hemorm.Db, djugular.templatelet.Templates, djugular.Configuration, djugular.capillary.Mailer } fails { djugular.Error, djugular.hemorm.Error } {
    djugular.capillary.send_later(.{
        to: [user.email.clone()]
        subject: "Your cabin"
        ..djugular.capillary.template("email/welcome", Welcome { user: user.clone(), cabin: "Heron" })?
    })?
}
```

- **Values are escaped in the HTML and left alone in the text,** so O'Brien stays O'Brien in both.
- **The subject can be a file too.** Call it `welcome_subject.txt` and leave out `subject`.
- **`url` and `static` give whole addresses,** such as `https://camp.example.com/incidents/4/`.
- **What your pages always get isn't there,** such as `user` and `messages`. A message has no visitor.

## When it can't be sent

`send` fails with a `djugular.capillary.Error`:

| Error | |
|---|---|
| `Invalid { message }` | Something is wrong with the message, such as nobody in `to` |
| `Refused { addresses, message, temporary }` | The mail server won't take these addresses. If there are none, it won't take the message. `temporary` says whether it might later |
| `Login { message }` | The user or password is wrong |
| `Unreachable { message }` | The server isn't there, doesn't answer, or can't encrypt |
| `Unsure { message }` | The connection broke after the whole message was handed over, so it may have been sent |

**If the server refuses one address, nobody gets the message.** Django sends it to the others and doesn't tell you. This way you can fix the address and send it again, and nobody gets it twice.

```blood
fn invite(address: str) -> str needs { djugular.capillary.Mailer } fails { djugular.capillary.Error } {
    try {
        djugular.capillary.send(.{ to: [address.clone()], subject: "Come back to camp", body: "The new counselors are lovely." })?
        "Sent."
    } catch {
        djugular.capillary.Error.Refused { temporary, .. } => if temporary { "Try $address again later." } else { "Nobody lives at $address any more." }
        e => fail e
    }
}
```

A server that says nothing for 10 seconds counts as `Unreachable`. Once it has the whole message it gets a minute to answer.

`send_later` fails at once, with a `djugular.Error`, only if something is wrong with the message. After that there's nobody to tell, so `Draining` tries again itself: after a minute, and then less and less often for a day. If the server refuses for good, it doesn't. Either way, when it gives up it says so in the terminal and in [your error reports](#hear-about-errors), and keeps the message, in the table `capillary_waiting`. After an `Unsure` it tries again too, so once in a while somebody gets the same message twice.

## Hear about errors

When a page fails with a 500, `runserver` prints why. `ErrorReports` also writes to you. This is Django's `ADMINS`. Provide it in `main` in place of `NoErrorReports`, before the site, and `Draining` sends the letters:

```blood
let settings = settings()
let way: djugular.capillary.Way = if settings.debug { .Console } else { .Smtp(djugular.env.get("EMAIL_URL")?) }
provide {
    djugular.Config(settings)
    djugular.Workers
    sql.sqlite.Open("camp.db", readers: 4)
    djugular.hemorm.Sql
    djugular.templatelet.Dir("templates")
    djugular.capillary.Sender(way, from: "Camp Redwater <office@example.com>")
    djugular.capillary.Draining
    djugular.capillary.ErrorReports(["robin@example.com"])
    djugular.capillary.NoLetters
    visitors.Server
} {
    if djugular.capillary.manage()? { return }
    djugular.manage()?
}
```

A letter has the error, the page's address and the time. It leaves out what the visitor typed, their cookies, and anything after the `?`. The error can still quote something: a database that refuses a row may say what was in it.

You get one letter an hour about the same view, and 20 an hour at most. If it kept failing, the next letter says how many times. With `debug` on, nothing is sent. The letters don't wait in your database, so you hear about it when that's what broke.

A mistake that ends the program, such as dividing by zero, leaves nobody to write the letter. Whatever [starts your site again](project.md#deploy) can tell you about those.

It also hears about messages that djugular gives up on. Those have no `method` or `path`.

To send errors somewhere else, write a layer for `djugular.Coroner`, and provide it in the same place:

```blood
pub layer Flagpole: djugular.Coroner needs { djugular.Coroner, std.sys.Fs } {
    fn failed(report: djugular.telemetry.Report) {
        // Still print it.
        djugular.Coroner.failed(report)
        let _: Option<()> = try std.sys.Fs.write("flagpole.txt", std.bytes.of_str("${report.method} ${report.path}: ${report.error}"))
    }
}
```

`failed` runs while the visitor waits for the error page, so keep it short.

## Send it another way

Some mail services would rather you used their API than SMTP. Write a layer for `djugular.capillary.Mailer`, and provide it in place of `Sender`. A layer of your own needs only `djugular`:

```blood
@derive(std.Json)
struct Letter { from: str, to: Vec<str>, subject: str, text: str }

pub layer CarrierPigeon(key: str, from: str): djugular.capillary.Mailer needs { http.Client } {
    fn send(m: djugular.capillary.Message) -> () fails { djugular.capillary.Error } {
        let letter = Letter { from: m.from_email.clone() ?? from.clone(), to: m.to.clone(), subject: m.subject.clone(), text: m.body.clone() }
        let request = http.ClientRequest.post("https://api.pigeon.example/send").with_json(letter)
        let answer = try { http.Client.execute(request.with_bearer(key)?)? } catch {
            _ => fail djugular.capillary.Error.Unreachable { message: "the pigeons didn't answer" }
        }
        if answer.status >= 400 {
            fail djugular.capillary.Error.Refused { addresses: [], message: "the pigeons said ${answer.status}", temporary: answer.status >= 500 }
        }
    }
}
```

`send_later`, templates, `Draining` and error reports all work with it. The message has been checked by the time it gets here. If the service would rather have the whole message as mail servers see it, `djugular.capillary.as_bytes(m)` makes it. It's in the `djugular.capillary` package, and needs `djugular.Configuration`.
