# Mail

Django's `core.mail`, and the two account pages that need it: resetting a password and confirming an address. The docs are [Email](../../docs/email.md) and [Users](../../docs/auth.md#forgotten-passwords).

Not built.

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

## How to build it

Proposed by an agent, from the reviews and its own tests.

- **`runserver` does the rounds itself,** as it does [bloodbank's](bloodbank.md) copying. The derive that makes `visitors.Server` sees whether `visitors` needs a `Mailer`, and only then gives the server something to send with. A site without mail needs nothing. *Tested* in a copy: a mailer in one site, none in another, sent from a forked task. `sendtestemail` can go the same way, because `manage()` can't ask every site for a mailer.
- **Error reports wait in memory,** not in the database, which may be what broke.
- **A forgotten password waits as the address that was typed,** and `runserver` looks for the account and makes the link. Every request then costs the same, and no link is in the database or its backups.
- **The link's token goes into the session,** and the visitor to an address without it, as in Django. Until then it's in the path, so `Reports` and the log need the view's address in its place.
- **A token is signed over** what it's for, the user, their password, last login and address, and when it was made.
- **`hemorm` can't compare without capitals.** Matching addresses needs that.
- **`templatelet.render` always escapes.** Text needs a way not to. Its engine already has the switch.
- **SMTP by hand.** Blood's TLS can take over an open connection, which `smtp://` needs. Drop anything that arrives before the encryption starts, and say `EHLO` again after. Support `AUTH PLAIN` and `LOGIN`, because Office 365 only offers the second.
- **An error mustn't quote `EMAIL_URL`,** which has the password in it.
- **Blood can't give up on looking up a name,** so that can take longer than the 10 seconds.
- **Each message keeps its `Message-ID`** when it's tried again, so a mail program can tell that two are the same.

**TLS 1.3** on port 587, which is all Blood has, on 2026-12-25: 12 of 13 services took it. Gmail, Fastmail, Office 365, Amazon SES, Mailgun, SendGrid, Resend, Mailjet, Brevo, iCloud, Zoho and Mandrill did. Postmark didn't. This was tried with OpenSSL, connecting and hanging up, and not with Blood. Fable's own check agreed on Postmark.

## Open

- **Bounces:** should djugular hear about them? Each mail service has its own way. Proposed: leave it to [a package](../packages.md).
- **Pictures inside a message** need a `Content-ID` on an attachment. Proposed: wait until somebody asks.
- **A page to change your address:** Django has none, and there's only `change_email`. Proposed: leave it to the project.
- **Guessing who has an account by signing up:** a form that says an address is taken gives it away. The docs' `sign_up` does.
