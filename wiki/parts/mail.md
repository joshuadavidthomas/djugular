# capillary (Mail & Coroner)

Django's `core.mail`, error reporting (`djugular.Coroner`), and the two account pages that need mail: resetting a password and confirming an address. Renamed from `djugular.mail` / `djugular.Reports` to `djugular.capillary` / `djugular.Coroner` ([source](../sources/2026-12-28-josh-naming.md)). The docs are [Email](../../docs/capillary.md) and [Users](../../docs/auth.md#forgotten-passwords).

All of it works. The code is in `src/djugular/capillary/` (and `src/djugular/coroner.blood`), and the account pages are in `src/djugular/auth/`.

## What the reviews changed

[Three models](../sources/2026-12-25-josh-mail.md) read the first draft. Josh agreed to all of this.

| The first draft | Why it changed | Now |
|---|---|---|
| `ErrorReports` was a layer around the site | By then the error is a finished page that doesn't say why. All three | A layer for `djugular.Reports`, which hears about the error first |
| Views sent mail while the visitor waited | It kept a worker busy for up to 10 seconds, told strangers who has an account, and couldn't be undone with the transaction. All three | `send_later` |
| Links used the name in the visitor's request | With `*` in `allowed_hosts`, a stranger could have a link to their own site mailed to somebody. All three | `site_url` |
| `MailRefused` in `djugular.Error` | It named one address, and nothing said whether to try again | `djugular.mail.Error` |
| `outbox()` compiled without `Memory` | It then always said nothing was sent | A service of its own, `Outbox` |
| `from_email` was a setting, `webmaster@localhost` unless you said | Real services refuse that. Fable and Neon | `Sender(way, from: ..)`, which can't be left out |
| A page and a mail were both `confirm_email.html` | Neon | All mail is in `templates/email/` |
| A reset link lasted three days | Django's number. Laravel has an hour, [says Neon](../raw/2026-12-25-mail-review-neon.md) | An hour |

They all liked `send(.{ .. })`, the template spread into a message, a mailer that has to be provided, and that one refused address stops the message.

Not followed:

- **An address such as `console:` in place of `Way`** (Fable). A `Way` can't be misspelled.
- **`subject` and `body` that can't be left out** (Neon). A template couldn't fill them in then. An empty message is refused when it's sent.
- **`send_many`** (Fable, Neon). `runserver` can send everything that waits over one connection.
- **A note after every password change** (Astra). Nobody else asked for it.

## In the framework today

- **`runserver` does the rounds itself,** once a second, as it does [bloodbank's](bloodbank.md) copying. When it stops, mail goes first, so the last copy has what mail changed.
- **The derive that makes `visitors.Server` sees whether `visitors` needs a `Mailer`,** and only then gives the server something to send with. A site without mail needs nothing. `sendtestemail` goes the same way, because `manage()` can't ask every site for a mailer.
- **Two programs can share a database,** such as while a new version takes over. Each takes a message for 10 minutes before it sends it. If it stops in the middle, another sends it after that.
- **A message that waits is in `capillary_waiting` as JSON, whole.** One that's been given up on stays there, and nothing deletes it.
- **A letter with a link waits without the link.** The row says who it's for, and the link is made as it's sent, so no link is in the database or its backups. The row stays for an hour, to count them.
- **A forgotten password waits as the address that was typed,** and `runserver` looks for the account. Every request then costs the same.
- **The link's token goes into the session,** and the visitor to an address without it, as in Django. Reports write the view's address in place of a path with a `{token}`. With `debug` on, the terminal still shows the path.
- **A token is signed over** what it's for, the user, their password, last login and address, and when it was made. One that confirms an address is signed over both addresses, and not the last login.
- **Error reports wait in memory,** not in the database, which may be what broke.
- **SMTP is ours.** Anything that arrives before the encryption starts ends the connection. It speaks `AUTH PLAIN` and `LOGIN`, because Office 365 only offers the second. No error quotes `EMAIL_URL`, which has the password in it.
- **Blood can't give up on looking up a name,** so that can take longer than the 10 seconds.
- **Each message keeps its `Message-ID`** when it's tried again, so a mail program can tell that two are the same.
- **[hemorm](../../docs/hemorm.md) gained `iexact`,** and templatelet can write text without escaping it, which only mail uses.

## How it was tested

On 2026-12-25:

- **Python's `email` parser** read back 400 random messages, and each was what went in.
- **[Mailpit](https://mailpit.axllent.org),** a mail server for testing, took messages with accents, HTML and a 3 MB attachment, over an encrypted connection. A whole site sent it a reset link, and the link worked.
- **Gmail, Fastmail and Office 365** agreed on encryption with Blood's own TLS. Nothing was sent. No real service has delivered a message yet.
- **The tests** have a mail server of their own, which refuses, hangs up and says nothing.

**TLS 1.3** on port 587, which is all Blood has, on 2026-12-25: 12 of 13 services took it. Gmail, Fastmail, Office 365, Amazon SES, Mailgun, SendGrid, Resend, Mailjet, Brevo, iCloud, Zoho and Mandrill did. Postmark didn't. This was tried with OpenSSL, connecting and hanging up. Blood got the same answer from the four it tried, Postmark among them. Fable's own check agreed on Postmark.

## Open

- **Letters outside ASCII before the `@`** need `SMTPUTF8`, which isn't there. Proposed: wait until somebody asks.
- **Bounces:** should djugular hear about them? Each mail service has its own way. Proposed: leave it to [a package](../packages.md).
- **Pictures inside a message** need a `Content-ID` on an attachment. Proposed: wait until somebody asks.
- **A page to change your address:** Django has none, and there's only `change_email`. Proposed: leave it to the project.
- **Guessing who has an account by signing up:** a form that says an address is taken gives it away. The docs' `sign_up` does.
