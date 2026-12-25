# GPT-6.3 Astra's review of the mail docs

Written on 2026-12-25 by GPT-6.3 Astra, one of three models that reviewed the plan for email, forgotten passwords and confirming an address when [Josh asked for it](2026-12-25-josh-mail.md). It read commit `92645496`. The text is unchanged, except that links to files on the reviewer's computer are plain names.

**Build with changes.** The public sending API fits Blood, and the service/layer design already lets third parties supply their own transports. I would settle the account recovery contract, delivery failure semantics and error reporting integration before implementing any of them.

I reviewed commit `92645496` and ran six passing Blood experiments plus one intentionally failing compilation check. All used local, in-memory providers. I sent no mail, contacted no mail server and removed the experimental workspace.

## Findings

### 1. READ — Password reset promises timing protection the design cannot provide

auth.md:83–88 promises identical response times. email.md:132–136 describes synchronous delivery taking up to ten seconds. The accounts pages require only `Mailer`, and a matching address can belong to several users.

A request that sends mail will take materially longer. Delivery errors could also produce a different HTTP response. [Django explicitly documents this timing problem](https://docs.djangoproject.com/en/6.0/topics/auth/default/#django.contrib.auth.views.PasswordResetView).

Queue **the recovery request itself**, including requests for unknown addresses, before looking up users. Perform eligibility checks and delivery outside the request. Give callers the same response and redirect regardless of eligibility or delivery failure. Describe that behavior precisely, without promising identical elapsed times.

Apply per-address and per-source limits to reset requests and confirmation resends, including unknown addresses. Keep throttling independent of whether a matching account exists. [OWASP recommends these protections](https://cheatsheetseries.owasp.org/cheatsheets/Forgot_Password_Cheat_Sheet.html).

### 2. READ — Recovery links need a more complete lifecycle

auth.md:85–96, 128–130 defines some invalidation rules, but leaves several important cases unspecified.

I would write down these guarantees before choosing a token implementation.

- Only active users with a usable password and an eligible recovery address receive password resets.
- Bind each link to its purpose, account, address and issuance time. Invalidate it when the relevant account state changes, including an email change.
- A successful password reset invalidates every outstanding reset link and existing login session. Require ordinary login afterwards, including any additional authentication step.
- Opening a link never consumes it. A successful CSRF-protected POST consumes it, atomically with the change. Two concurrent submissions must produce one success.
- Confirmation applies to the address that was pending when the link was issued. Changing away from an address and back mustn't revive an earlier confirmation.
- Specify whether a resend replaces earlier links. A queued job must retain the original request's expiry and eligibility conditions.

The existing session hash and login code already supports password-based session invalidation. The password change view deliberately logs the current user back in. Recovery should omit that final step.

Three days is a defensible Django-compatible default. I would expose confirmation expiry separately and send a notification after a successful reset. [Django's reset behavior](https://docs.djangoproject.com/en/6.0/topics/auth/default/#django.contrib.auth.views.PasswordResetConfirmView) and [OWASP's recovery guidance](https://cheatsheetseries.owasp.org/cheatsheets/Forgot_Password_Cheat_Sheet.html) support these distinctions.

### 3. READ — Use a configured public origin for account mail

auth.md:88 says links use the name the visitor supplied. config.blood:120–151 permits wildcard hosts, suffix matches and arbitrary numeric ports. A site can legitimately answer to several names while having one public identity for accounts.

Add a setting such as this.

```blood
public_origin: "https://camp.example.com"
```

Build account links from that origin and the named route. This also works in a worker without a request.

For both workflows, redirect the initial link to a clean URL backed by a short-lived restricted session before rendering the form. Suppress caching and referrer disclosure on the initial response. Keep tokens out of application logs and reports.

The existing same-origin referrer policy still allows same-origin recipients to receive a URL. A clean form URL also preserves the HTTPS CSRF check's Referer fallback. Django already [redirects away from its reset token](https://github.com/django/django/blob/main/django/contrib/auth/views.py#L254-L269).

### 4. TESTED — `ErrorReports` can see the 500, but cannot see the error

email.md:140–159 promises a report containing the error. The proposed layer wraps `Website` after `visitors.Server`.

I made two views fail with different `Broken` messages. With production settings and a custom `500.html`, the outer layer received identical bodies, `oops`, for both. It could still read their status and route pattern.

That follows directly from views.blood:226–228 and pages.blood:9–41. `complete` finishes the response inside the generated server. Production rendering discards the detail.

Introduce an optional reporting service with a default implementation that does nothing. Capture the failure where it becomes a page, including a failure saving the session. Provide the reporting implementation **before** `visitors.Server`, so the generated server receives it.

```blood
djugular.mail.Sender(way)
djugular.mail.ErrorReports(["office@example.com"])
visitors.Server
```

The reporting layer needs configuration and a clock as well as mail delivery. Preserve the distinction between a framework failure and a deliberately returned HTTP 500, for which there may be no underlying error.

### 5. READ — Error reports need stronger privacy and volume boundaries

email.md:157 excludes query strings, cookies and submitted values. Raw paths can contain account links or personal information. Arbitrary `Broken` messages and database diagnostics may also contain submitted values.

Report the method, route **pattern**, timestamp, controlled error category, request identifier and a sanitized description. Omit raw paths, arbitrary exception text, mail credentials and recipient lists by default. [Django's error reporting documentation](https://docs.djangoproject.com/en/6.0/howto/error-reporting/#filtering-error-reports) illustrates why filtering requires explicit design.

Keep the hourly suppression, with these additions.

- Group by route pattern and stable error category.
- Bound the number of groups and total messages per hour.
- State whether suppression is per process or shared.
- Explain whether counts arrive on the next occurrence or in a scheduled summary.
- Make reporting best-effort, independent of the failed request and unable to report its own delivery failures.

A synchronous reporting attempt would also occupy one of the site's limited workers precisely when the site is already struggling.

### 6. READ — Recipient refusal and unknown delivery outcomes need separate meanings

email.md:114–132 makes an attractive promise, but SMTP can only uphold it at a particular stage.

I would keep the strict default **for recipient acceptance**. If any envelope recipient is refused, abort the transaction before transmitting the message. SMTP supports this through [RSET](https://www.rfc-editor.org/rfc/rfc5321.html#section-4.1.1.5).

Once the message has been transmitted, a connection failure while waiting for final acceptance has an uncertain outcome. Retrying can duplicate mail. [The SMTP specification explicitly warns about this](https://www.rfc-editor.org/rfc/rfc5321.html#section-4.5.3.2.6).

Give callers structured outcomes covering at least:

| Outcome | Appropriate action |
|---|---|
| Temporary refusal before submission | Retry later |
| Permanent refusal | Correct the address or configuration |
| Accepted | Record acceptance |
| Acceptance unknown | Reconcile or explicitly accept duplicate risk |

Carry the SMTP reply code, relevant stage and refused recipients where available. Keep credentials and raw server replies out of ordinary displayed errors.

For independent recipients, offer a separate operation returning per-recipient results or recommend individual messages. Never silently ignore partial refusal, as [Django's backend](https://github.com/django/django/blob/main/django/core/mail/backends/smtp.py#L190-L205) currently does with [the SMTP client's result](https://docs.python.org/3/library/smtplib.html#smtplib.SMTP.sendmail).

HTTP providers must document whether they can honor strict submission. Some can only offer independent submissions.

### 7. TESTED — A database rollback cannot undo a sent message

auth.md:120–125 saves an account and immediately sends confirmation. intake.md:60 also sends inside a view.

I created a row inside `hemorm.atomic`, sent through an in-memory mailer, then failed the transaction. The row count was zero and the outbox contained one message. The transaction implementation behaved correctly.

Sending inside a write transaction also holds database resources throughout network I/O. Sending immediately after creating the account leaves a saved account if delivery fails.

Use a durable transactional outbox or a database-backed task for account mail. Save the delivery intent alongside the account, then send after commit. Give each intent a stable identity and make retries aware of uncertain acceptance.

drip.md:54–58 also needs to reconcile `Immediate` running immediately with the guarantee that rolled-back tasks don't run. Django's [post-commit behavior](https://docs.djangoproject.com/en/6.0/topics/db/transactions/#performing-actions-after-commit) is worth preserving.

### 8. READ — Confirmation needs an account policy beyond the login page

auth.md:117–132 promises nobody can log in before confirmation. Existing authentication and session restoration and direct login are distinct paths.

Define one eligibility policy covering ordinary login, external providers, direct login, existing sessions and password recovery. Decide what happens when confirmation is enabled on an existing site.

I would keep the current confirmed address active while a replacement awaits confirmation, require reauthentication for a change, and notify the old address. [OWASP recommends explicit handling of email changes](https://cheatsheetseries.owasp.org/cheatsheets/Authentication_Cheat_Sheet.html#changing-a-users-registered-email-address).

Other practical omissions:

- `createsuperuser` currently accepts a blank address. Require one under mandatory confirmation or define an administrative exception.
- Add an explicit, throttled resend operation. A delivery failure shouldn't require signing up again.
- Document `confirm_email` in the settings table.
- The signup example uses the email as a unique username. The model permits 150 username characters and 254 email characters. That example also excludes shared addresses and skips the documented password checks.

Shared addresses are reasonable for Django compatibility. Explain that control of a shared mailbox provides recovery access to every eligible account using it. Send a separate message identifying each account, to its stored address.

### 9. READ — SMTP encryption, authentication and deadlines need an explicit contract

email.md:47–59, 132 combines a promise about never sending passwords in the clear with plaintext exceptions.

Specify the following behavior.

- `smtp://` requires STARTTLS, certificate-chain and hostname verification, then a fresh EHLO before authentication. Fail closed if upgrading fails.
- `smtps://` performs verified TLS immediately.
- Plaintext delivery is an explicit development or trusted-relay choice. Reject credentials in plaintext mode, including localhost.
- Document supported authentication mechanisms. Start with unauthenticated relay and advertised PLAIN over verified TLS. Add LOGIN for interoperability if required. Say whether OAuth is supported.
- Redact credentials from parsing errors, diagnostics and reports.

These distinctions follow [STARTTLS](https://www.rfc-editor.org/rfc/rfc3207.html#section-4.2), [SMTP authentication](https://www.rfc-editor.org/rfc/rfc4954.html#section-4) and [secure submission guidance](https://www.rfc-editor.org/rfc/rfc8314.html#section-3.3).

Blood's TLS package supports TLS 1.3. Its live DNS resolver uses OS `getaddrinfo` without a deadline argument. The TLS handshake has its own timeout.

Make ten seconds a configurable operational budget. Specify whether it includes DNS, connection, TLS and final acceptance. The proposed `Sender` also needs more capabilities than its current stub declares. Remove the unsupported assurance that most providers support Blood's TLS version or that every incompatible server can be diagnosed precisely.

### 10. READ — Centralize message preparation before dispatch

email.md:67–93 and the message signatures leave every transport responsible for interpreting arbitrary strings.

I would establish one preparation step shared by SMTP, console, memory and third-party providers.

- Parse exactly one mailbox per list element. Reject malformed values and empty recipient sets.
- Validate header names and values, subjects, sender, reply addresses, display names and attachment filenames. Reserve structural headers, including `Bcc`, `From`, `To`, `Content-Type` and their case variants.
- Separate envelope recipients from visible headers. Remove Bcc from serialized message headers.
- Define Unicode address support, safe MIME encoding, newline normalization and SMTP dot-stuffing.
- Resolve the default sender consistently. Reject or warn about `webmaster@localhost` on production deployment.

Keep `address(name, email)` as a convenience. A prepared message should contain parsed addresses so an HTTP provider never has to undo the formatting.

For practical use, add an optional attachment content type, inline disposition and content ID. Also consider a distinct envelope sender for bounces and automatic connection reuse across bulk sends. [Django supports MIME attachments and connection reuse](https://docs.djangoproject.com/en/6.0/topics/email/).

### 11. TESTED — `outbox()` needs its own service

The stub gives `Mailer` only a `send` operation, yet `outbox()` requires only `Mailer`. There's no operation through which it can retrieve the memory layer's state.

I verified that `outbox()` compiles under an unrelated custom mailer. I also built and ran a working alternative using a single layer that provides two services and shares a mutex-protected vector.

```blood
pub service Outbox {
    fn messages() -> Vec<Message>
}

pub fn outbox() -> Vec<Message> needs { Outbox } {
    Outbox.messages()
}

pub layer Memory: Mailer, Outbox {
    // Both operations use the same store.
}
```

This preserves the testing example and lets Blood reject inspection of a production transport.

Also narrow the assurance at testing.md:91. Blood can ensure a mailer was provided. It doesn't prove that the chosen provider is safe for tests.

### 12. TESTED — Plain-text mail needs a rendering API

email.md:97–112 promises unescaped text. I rendered `A & B` through the proposed `template` stub with a `.txt` template. The mailer received `A &amp; B`.

templatelet.render always enables escaping. The internal function already accepts an escaping flag.

Expose `templatelet.render_text(name, context)` and use it for plain text and subject templates. Keep HTML escaping on. Treat an absent optional HTML template differently from an unreadable, malformed or otherwise broken one.

## Remaining API decisions

### TESTED — Third-party HTTP delivery fits the current API

`Way` can remain a closed choice for built-in transports. The public extension point is `Mailer`.

I implemented a custom provider following this shape and ran it against Blood's `http.Client.Stub`, both directly and from a forked worker. Each recorded one HTTP request.

```blood
pub layer Provider(url: str): djugular.mail.Mailer needs { http.Client } {
    fn send(m: djugular.mail.Message) -> () fails { djugular.Error } {
        let request = http.ClientRequest.post(url).with_json(payload(m))
        let response = http.Client.execute(request) catch {
            _ => fail djugular.Error.Broken { message: "Delivery unknown" }
        }
        if response.status != 202 {
            fail djugular.Error.Broken { message: "Mail refused" }
        }
    }
}
```

`payload` represents the provider-specific conversion. The real implementation should use the structured failures discussed above.

Document this alternative alongside `Sender(way)`. No provider registry, additional enum variant or callback mechanism is needed.

### TESTED / OPINION — Requiring a mailer is correct for the full account pages

I verified that removing the mail provider from a site whose `visitors` declares `Mailer` produces a precise `missing_provider` diagnostic naming `visitors.Server`.

Keep that requirement for `Accounts` when it contains recovery and confirmation pages. Also offer a smaller mount for login, logout and password change alone, for sites that have no mail infrastructure.

The current AccountsViews declaration doesn't yet express the proposed dependency. The tutorial manually introduces it. Add a compilation test proving that the actual account mount requires it when implemented.

Keep `manage()` usable on mail-free sites. Adding `Mailer` directly to its existing global requirements just for `sendtestemail` would impose the dependency on every project.

### OPINION — Django compatibility worth leaving behind

I wouldn't reproduce `send_mass_mail` tuple arguments, `fail_silently`, separate simple and multipart message classes, `mail_managers`, or per-call backend overrides. Blood's message struct, failures and scoped providers cover these concerns more naturally.

The Django behavior I'd prioritize preserving is configurable delivery, interchangeable test backends, multipart alternatives, reusable connections, account template overrides and post-commit delivery.

## What I'd keep exactly as it is

- `djugular.mail.send(.{ ... })` and explicit `needs { djugular.mail.Mailer }`.
- `Sender(way)` with `.Smtp(url)` and `.Console`.
- `Memory` as a separate test provider.
- `..djugular.mail.template(...) ?` as the message construction pattern.
- `address(name, email)` as the everyday display-name helper.
- Plain text with optional HTML alongside it.
- The distinction between server acceptance and eventual delivery.
- Confirmation through an explicit button after opening the link.
- Error reporting as an opt-in layer configured in `main`, with debug suppression and duplicate suppression.
