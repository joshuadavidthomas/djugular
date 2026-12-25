# Claude Fable 5.2's review of the mail docs

Written on 2026-12-25 by Claude Fable 5.2, one of three models that reviewed the plan for email, forgotten passwords and confirming an address when [Josh asked for it](2026-12-25-josh-mail.md). It read commit `92645496`. The text is unchanged, except that links to files on the reviewer's computer are plain names.

**Verdict: build with changes.** The message API (`send(.{..})`, `template`, `Memory`, a compile-time `Mailer`) is good Blood and should stay. Three things need rethinking before code: the framework's own mail is sent inside the request, `ErrorReports` can't work as a layer around the site, and links in mail are built from the `Host` header.

My experiments are in `review-exp-fable/` (untracked, nothing committed).

## Findings

### 1. The framework's own mail goes out inside the request — READ
- **What's wrong:** `send` returns only after the mail server takes the message, up to 10 seconds (`docs/email.md:16`, `:132`). The reset page, `send_confirmation` and `ErrorReports` all call it from a worker, and there are 8 workers (`src/djugular/project.blood:30`).
- **What happens:**
  - "Takes as long" (`docs/auth.md:86`) can't be kept. A known address costs an SMTP round trip, an unknown one costs nothing, and a shared address costs one per account. Django's docs admit this leak; djugular promises it away.
  - Eight reset posts with the mail server down hold every worker for 10 seconds. Nothing throttles the form.
  - If `send` fails and the view passes it on, known addresses get a 500 and unknown ones a 200. Django fixed that as CVE-2024-45231.
- **Instead:** add a durable outbox that the account pages and error reports always use. It also answers "sending inside a transaction", because the row commits with the transaction.

```blood
djugular.mail.send_later(.{ to: [..], subject: "..", body: ".." })?   // a row in the database; `runworker` delivers it
```

- **Related:** `docs/email.md:136` says to queue mail from a view, yet every view example sends inline (`docs/auth.md:122`, `docs/intake.md:60`). Without `send_later`, each kind of mail needs a `Task` variant and a `Runner` arm.

### 2. `ErrorReports` can't see the error — TESTED
- **What's wrong:** with `debug` off, a layer around `visitors.Server` gets status 500 and the generic page. `src/djugular/pages.blood:17-23,35-38` throws the message away before the answer leaves `visitors.Server`. Test: `review-exp-fable/exp/site_tests.blood`.
- **Also (READ):** with `debug` off nothing writes a 500's cause anywhere. No `eprintln` exists outside `manage.blood` and the debug-only `Logged`. Mail would be the only record.
- **Instead:** make it a service that `complete` calls, with a default that writes to stderr. Mail becomes one layer for it, and Sentry another.

```blood
pub service Reports default Reports.Stderr { fn failed(report: Report) }   // status, method, route, path, detail
pub layer ErrorReports(to: Vec<str>): djugular.Reports needs { djugular.mail.Mailer }   // listed before visitors.Server
```

- **Limits to change:**
  - **Count per route, not per address.** `/incidents/1/` and `/incidents/2/` are different pages, so one bug behind a crawler sends thousands of letters. `req.route_pattern()` is available (TESTED). Add a total cap per hour.
  - **Don't promise "not what the visitor typed".** PostgreSQL error text includes the values (`Key (email)=(..) already exists`).
  - **Don't mail token paths.** The path can hold a reset token; report the route pattern for djugular's own token pages.
  - **Send through the outbox,** never inline.

### 3. Links are built from the `Host` header and need a request — READ
- **What's wrong:** `docs/auth.md:88` puts the defence on `allowed_hosts`, which accepts `*` and `.example.com` (`src/djugular/config.blood:148-149`). `send_confirmation` needs `djugular.Web` (`src/stubs/djugular/djugular.blood:29`).
- **What happens:**
  - With `*`, a stranger posts a victim's address with `Host: evil.example` and the victim's mail links there.
  - With `https` left `false` behind Caddy, the link is `http://`.
  - A drip task or a command can't send a confirmation or build any link.
- **Instead:** a `site_url: "https://camp.example"` setting, used for every link in mail and required when the account pages are mounted. Rails and Laravel both work this way.

### 4. Password reset and confirmation
- **Send to the stored address, never the typed one** (Django's CVE-2019-19844). `docs/auth.md:83` reads as the typed one. Say how addresses are matched; `tidy_email` lowers only the domain (`src/djugular/auth/passwords.blood:72`). READ.
- **Keep the token out of the URL after the first visit.** Django puts it in the session and redirects. `Referrer-Policy: same-origin` covers Referer, but not proxy logs, analytics scripts in the project's base template, or error reports. READ.
- **Say who gets a reset link.** Inactive users and users with no password (signed up through GitHub) aren't mentioned. OPINION.
- **Throttle by address.** One reset or confirmation per address per minute, as Laravel does. Today somebody can sign up with a victim's address and log in repeatedly to send unlimited confirmations (`docs/auth.md:130`). READ.
- **`confirm_email: true` is under-specified.** READ:
  - `authenticate` has no `Mailer` (`src/djugular/auth/login.blood:35`), so the check lives in the login view and a project's own login page skips it.
  - Turning it on locks out every existing user, and for good if their address is blank.
  - Users made in the admin or through another site aren't covered.
- **A changed address replaces the old one at once.** A typo locks the person out, and a hijacked session can move the account with no word to the old address. Keep the new address pending until confirmed, and tell the old one. OPINION.
- **"A link works once" needs qualifying.** A second request doesn't cancel the first link, and a link opened but not completed still works. Also say that changing the address cancels links, whether a reset logs you in, and that using a reset link confirms the address. OPINION.
- **The `sign_up` example answers 500 for a registered address.** `IntegrityError` maps to 500 (`src/djugular/views.blood:26`), which also reveals the account. If `send` fails after `create_user`, the user exists with no link. READ.

### 5. One refused recipient: all-or-nothing is right, but the error is too thin — OPINION
- **Why it's right:** SMTP answers each `RCPT` separately, so the client can stop before `DATA`. Then nobody has the message and a retry can't duplicate. Django's partial delivery can't be retried safely.
- **What's missing:**
  - **Collect every refusal.** Report them all, not the first.
  - **Tell 4xx from 5xx.** Greylisting is "try later"; a dead address isn't.
  - **Refusal often isn't tied to an address.** Most relays accept every recipient and reject after `DATA`, or bounce later.
  - **Duplicates come from the 10-second limit.** A timeout after the final `.` means "maybe sent". drip retries it and the person gets two. RFC 5321 suggests 10 minutes for that reply.
- **Instead:** give mail its own error, as hemorm and templatelet have. `Broken` can't tell a wrong password from a server that's down.

```blood
pub enum Error { Refused { addresses: Vec<Refusal>, temporary: bool }, Invalid { why: str }, Unreachable { why: str }, Login { why: str }, Unknown { why: str } }
```

- **Also:** add `send_many(messages) -> Vec<Result<..>>` over one connection, where each message stands alone. Django's `send_mass_mail` does this, and a new TLS login per message is slow.

### 6. Plugging in another way to send
- **It works today.** A project's own layer for `djugular.mail.Mailer` compiles, and so does one that wraps `Sender(.Console)` (TESTED, `review-exp-fable/exp/mailer.blood`). The docs don't say so.
- **`Way` is closed.** A package can't add a variant, so the "console here, real there" trick is only for SMTP. A URL scheme (`console:`, `smtp://`, `smtps://`) in one `EMAIL_URL` drops the enum and the `if`. A third-party layer can wrap `Sender` and pass on what isn't its own. OPINION.
- **Checks belong in `mail.send`, not in `Sender`.** The stub's `send` calls `Mailer.send` directly (`src/stubs/djugular/djugular.blood:60`). A custom mailer would get no line-break check and no default `from_email`. READ.
- **Give custom mailers the hard parts.** Parsed addresses and the finished MIME bytes would let an HTTP-API layer be twenty lines. OPINION.
- **`outbox()` needs `Mailer`, so it compiles against a real sender** and returns nothing (TESTED). One layer can serve two services (TESTED, `review-exp-fable/exp/outbox.blood`), so make it `needs { Outbox }`.
- **Postmark refused a TLS 1.3-only handshake on port 587.** Eleven of twelve services accepted, including Gmail, SES, SendGrid, Mailgun, Office 365, Fastmail and Resend. TESTED with `openssl -tls1_3`, handshake only, and not with Blood's TLS. Postmark users would need its HTTP API.

### 7. Mail itself — OPINION unless marked
- **STARTTLS:** fail if any bytes are buffered after the `220` (CVE-2011-0411), and if the server doesn't offer STARTTLS at all. `tls.io` takes an existing socket, so the upgrade is possible (READ, `pkg/tls/io/stream.blood:93`).
- **Header injection:** `docs/email.md:93` names addresses, subject and headers. Add header names, attachment names, `from_email`, `reply_to`, bare CR, bare LF and NUL. One string must hold exactly one address.
- **Password in the URL:** no error message may quote `EMAIL_URL`, or `ErrorReports` mails the password.
- **Local exception:** match `localhost`, `127.0.0.1` and `::1` literally and connect only to loopback.
- **`from_email` default:** real services refuse `webmaster@localhost`. Fail at startup when the way is SMTP and it's unset.
- **`.Console` in production:** it prints working reset links to the log and sends nothing. `check --deploy` should refuse it.
- **Inside `atomic` on SQLite:** `send` holds the only writer for up to 10 seconds, and other writers give up after 5 (READ, `docs/sqlite.md:35,53`).
- **Unspecified:** login methods (PLAIN and LOGIN only? Gmail and Office 365 want OAuth or app passwords), `Message-ID`, `Date`, the EHLO name, non-ASCII addresses, the 998-byte line limit, attachment content types, inline images.

### 8. Django, Rails, Laravel
- **People would miss:**
  - `deliver_later` (finding 1) and one connection for many messages.
  - A way to look at HTML mail while developing. Rails has previews, Django a file backend; a debug-only page over the outbox would do.
  - A separate sender address for error reports (`SERVER_EMAIL`) and a subject prefix.
  - Mail in the recipient's language rather than the request's.
- **Only there because Django has it:**
  - `webmaster@localhost`.
  - The reset timeout as bare seconds.
  - Error reports by mail as the first-class channel.
  - Subject templates for the framework's mail, which `template(..)` can't do for yours. Let it read a subject file too.

### 9. Docs
- `docs/email.md:51`: "Starts right after connecting" reads the same as "From the first byte". Say it connects in the open, then switches.
- `docs/email.md:132`: 10 seconds for what: connecting, or the whole send?
- `docs/auth.md:128`: `has_confirmed_email()` takes no database (`src/stubs/djugular/djugular.blood:30`), so it's a new column on `auth_user`. Say so; the table no longer matches Django's.

## Questions not covered above

**3. Requiring a Mailer.** Right cost. I tested all three ways to forget it (`review-exp-fable/c1`, `c2`, `c3`). Each error names `djugular.mail.Mailer`, the layer that needs it, and the fix. Keep it; just make `.Console` impossible to deploy by accident.

**4. `ErrorReports` position.** The placement compiles (stubs check passes it), but see finding 2: it has nothing to report from there.

## Keep exactly as is
- `send(.{..})` with defaulted fields, and `..template(..)?`; explicit fields win over the spread (TESTED).
- `Mailer` in `needs`, and `Memory` in tests.
- "Your password is never sent in the open", and the TLS caution.
- The confirmation button instead of a bare link.
- One link per account on a shared address, each naming its user.
- Reports that leave out form data, cookies and the query string.
- `sendtestemail`.
