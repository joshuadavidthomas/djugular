# Gemini 4 Neon's review of the mail docs

Written on 2026-12-25 by Gemini 4 Neon, one of three models that reviewed the plan for email, forgotten passwords and confirming an address when [Josh asked for it](2026-12-25-josh-mail.md). It read commit `92645496`. The text is unchanged, except that links to files on the reviewer's computer are plain names.

**Verdict: Build with changes.** The core Blood shape — an explicit `Mailer` service, `Sender(.Smtp / .Console)` for runtime switching inside a static `provide`, `Memory` for tests, and atomic `RSET` refusal on bad recipients — is sound, but three architectural assumptions break against the code already in `src/djugular` (`ErrorReports` loses the error message when `debug` is off, `sendtestemail` in `manage()` contradicts the compile-time `Mailer` check, and `outbox()` cannot work on a single-method `Mailer`), and the password-reset/confirmation design has concrete security gaps and unkeepable promises. Fix those in the docs and stubs before writing mail code.

---

### Findings

#### 1. `ErrorReports` after `visitors.Server` cannot see the error when `debug` is off — **TESTED**
- **What is wrong:** `ErrorReports` is specified as `layer ErrorReports(to: Vec<str>): djugular.Website needs { djugular.Website, Mailer }` provided after `visitors.Server` (docs/email.md:122-140, src/stubs/djugular/djugular.blood:67-70). In the real implementation, `visitors.Server` runs `djugular.complete` → `finish` → `finished` (src/djugular/views.blood:224-225, src/djugular/pages.blood:9-36). When `Configuration.debug()` is `false` — the *only* mode where `ErrorReports` sends mail — both `own_page(500)` and `problem(500, detail)` discard `detail` and return `500.html` / `<h1>Server Error</h1>` or `{"detail":"Server Error"}`.
- **Test:** Ran a spy `djugular.Website` layer after `visitors.Server` against `src/djugular` with `debug: false` and views failing `Error.Broken { message: "cabin 42 caught fire" }` and `"api 42 exploded"`. Both returned `status == 500`, `req.route_pattern() == .Some("/boom/{id}/")`, and generic bodies with the error messages completely gone.
- **Additional issues in `ErrorReports`:**
  - Stub `needs` omits `djugular.Configuration` (required for `debug()` and `now()`).
  - Sending synchronously in `handle` delays every 500 response and holds one of the 8 request workers (src/djugular/server.blood) for up to 10 seconds if SMTP is slow or unreachable; an SMTP failure must also be caught and logged to stderr rather than failing/looping.
  - Reports omit the **HTTP method** (`GET` vs `POST` on the same path) and **Host** header.
  - Deduplication by raw path or raw error string is bypassable (DoS + unbounded memory growth): `/boom/1/`…`/boom/10000/` or dynamic error text like `"cabin 42 caught fire"` defeats "one letter an hour for the same error on the same page". Also, "the next one says how many there were" means a burst of 500 errors that stops (or restarts the server) never reports the 499 suppressed errors.
- **What happens to a user:** Production error emails either can't include the error message at all, or djugular has to stuff internal errors into response headers (risking leaks if `ErrorReports` isn't wired). Under a 500 spike + slow SMTP, the site's 8 workers lock up.
- **What to do instead:** Introduce a dedicated service with a no-op default in `djugular.Host` (like `djugular.Shared default NoShared` and `djugular.bloodbank.Copies default NoBackups`), invoked inside `djugular.finished` *before* `detail` is discarded. Key throttling on `(method, route_pattern ?? path)` with a bounded table + global hourly cap, include `method` and `host`, and don't block the response if SMTP is slow (or document the trade-off and use a short timeout/background channel). This also lets users swap email for Sentry/webhooks/logs later:
  ```blood
  pub struct ErrorEvent {
      pub method: http.Method
      pub path: str
      pub route: Option<str>
      pub host: str
      pub detail: str
      pub at: std.time.Timestamp
  }
  pub service ErrorReporter default NoErrorReports {
      fn report(event: ErrorEvent)
  }
  // Provided in main in any order (no Website wrapping needed):
  pub layer ErrorReports(to: Vec<str>): djugular.ErrorReporter
      needs { Mailer, djugular.Configuration, std.sys.Stdio } { ... }
  ```

---

#### 2. Password reset and email confirmation have unkeepable promises and concrete security holes — **READ**
From docs/auth.md:78-136, src/djugular/config.blood:119-148, src/djugular/csrf.blood:83, src/djugular/manage.blood:116, and src/stubs/djugular/djugular.blood:28:

- **Unkeepable timing promise (docs/auth.md:86):** Promises that password reset "takes as long" whether or not an account exists. With synchronous SMTP (docs/email.md:119: "Sending can take a second or more"), an existing address does DNS + TCP + TLS 1.3 + AUTH + `DATA` (hundreds of ms to 10s, multiplied by N if N accounts share the address), while a missing address does zero network I/O (~1 ms). Worse, if `Mailer.send` fails with `MailRefused` or `Broken`, an existing address returns 500 while a missing address returns 302 — an instant account-existence oracle.
  - *Fix:* Either drop the "takes as long" promise until reset mail is queued via `drip`, or send reset mail asynchronously / absorb `Mailer` failures on the reset view (logging/reporting them rather than returning 500 for existing accounts only).
- **Host header port injection, `http://` scheme leak, and broken background sending (docs/auth.md:88, src/djugular/config.blood:119-148):**
  - `host_name()` strips the port before checking `allowed_hosts`, so `Host: example.com:9999` passes `allowed_hosts: ["example.com"]`. Wildcards like `["*"]` or `[".example.com"]` allow Host-header poisoning into reset links.
  - Scheme isn't documented: if `settings.https` is `false` behind nginx (which docs/middleware.md:166 notes doesn't add `X-Forwarded-Proto`), reset links are emitted as `http://`.
  - Because `send_confirmation` requires `djugular.Web` (src/stubs/djugular/djugular.blood:28) to read `Request` for the host, you **cannot** call it from a `drip` background task — directly contradicting docs/email.md:119 ("In a view, queue a task that sends it").
  - *Fix:* Add an explicit `site_url: Option<str> = .None` (e.g. `"https://camp.example.com"`) to `Settings`. Prefer `site_url` over `Host` (and require it outside a request, or fall back to `https://` + `a_host()`), and narrow `send_confirmation` to `needs { djugular.Configuration, templatelet.Templates, djugular.mail.Mailer }` so it works in `drip` tasks and CLI commands.
- **Referer / log / cache leaks and mail-scanner prefetching on password reset (docs/auth.md:53, 85, 128):**
  - `confirm_email` thoughtfully uses a confirmation button against email-client link prefetchers, but `password_reset_confirm` says nothing about: (a) **never consuming the token on `GET`** (only on `POST`, otherwise Safe Links / Proofpoint breaks every reset); (b) **redirecting the token out of the URL into the session** (`/accounts/reset/<uid>/<token>/` → 302 → `/accounts/reset/<uid>/set-password/`, as Django does) plus `Referrer-Policy: no-referrer` and `Cache-Control: no-store`, so external CSS/fonts/links on `password_reset_confirm.html` (or `confirm_email.html`) never leak the token in `Referer`; and (c) redacting reset/confirm tokens in `Logged()` (src/djugular/manage.blood:116).
- **Token invalidation gaps & 3-day lifetime (docs/auth.md:85, docs/project.md:85):**
  - **72 hours (`259200`s)** is pure Django legacy backwards-compat (Laravel: 60 min, Rails 8: 15 min, OWASP: ≤1 hour). Default `password_reset_timeout` to `3600` (1 hour); keep 72h only for email confirmation if desired.
  - **Changing `user.email` must also invalidate pending password reset tokens** (include `user.email` in the token HMAC, as Django added in 3.1). `docs/auth.md:85` only mentions login and password change.
  - Specify behavior for `is_active: false` users (never send, reject existing tokens), OAuth/unusable-password users (reject or allow explicitly), and post-reset sessions (note that src/djugular/auth/login.blood:7 hashes `u.password` into `_auth_user_hash`, so resetting the password already logs out all existing sessions — document this under "Forgotten passwords", and flush any *other* user's active session if User A completes a reset link for User B).
- **No rate limiting + shared-email amplification + confirmation resend gaps (docs/auth.md:87, 128-131):**
  - Unauthenticated `POST /accounts/password_reset/` has no per-email or per-IP throttle. Because `User.email` is not unique (src/djugular/auth/models.blood:10) and "each gets a link of their own", an attacker can trigger N SMTP sends per POST — both email-bombing a victim and exhausting all 8 server workers.
  - Email lookup case-sensitivity: `tidy_email` (src/djugular/auth/passwords.blood:64) only lowercases the domain, and `hemorm` has no `iexact` lookup (docs/hemorm.md:196). Matching `Robin@example.com` vs `robin@example.com` must be explicitly handled (case-insensitive match or lowercasing).
  - With `confirm_email: true`, "Somebody who tries gets a new link, if the password is right" has no cooldown (repeated logins spam the inbox, and the SMTP latency reveals whether the password was right even before any message renders) and there is no standalone resend route when `confirm_email: false` or for an already-logged-in user changing their email.
  - Also: changing `user.email` immediately invalidates `has_confirmed_email()`, which with `confirm_email: true` locks the user out if they mistype the new address. Consider a pending-email flow or document the lockout clearly.

---

#### 3. `sendtestemail` in `djugular.manage()` contradicts the compile-time `Mailer` guarantee — **READ** & **TESTED**
- **What is wrong:** docs/email.md:59 and docs/project.md:126 make `sendtestemail` a `djugular.manage()` command. In src/djugular/manage.blood:10, `manage()` lists every service its commands need.
  - If `djugular.mail.Mailer` has **no default** (as required so sites with `Accounts` and tests without `Memory` fail to compile, docs/auth.md:83, docs/testing.md:88), then adding `Mailer` to `manage()` breaks **every** project that doesn't use mail — including docs/project.md:16-32, docs/middleware.md:39-51, docs/sqlite.md:17-29, docs/hemorm.md:364-377, and src/camp/main.blood.
  - If instead you put `NoMailer` in `djugular.Host` (as src/djugular/bloodbank/bloodbank.blood:17 does with `NoBackups`), **TESTED**: providing `Host` silently satisfies `Mailer`, so forgetting `Sender` in `main` or `Memory` in a test compiles without error — defeating the core promise.
- **What happens to a user:** Either non-mail projects fail to compile until they provide a dummy mailer, or `Accounts` silently compiles with a no-op mailer and fails at runtime.
- **What to do instead:** Pick one explicitly:
  - *Preferred:* Keep `Mailer` with **no default** (not in `Host`), and either have `Sender` additionally satisfy a separate `MailTest default NoMailTest` service (used only by `manage()`'s `sendtestemail`), or expose `sendtestemail` as a helper `djugular.mail.command()` hooked before `manage()` (the pattern already shown at docs/project.md:130-137) so custom `Mailer` layers work with `sendtestemail` too.

---

#### 4. `outbox()` cannot work as stubbed, and custom HTTP mailers are undocumented and boxed out by `Way` — **TESTED** & **READ**
- **What is wrong:**
  1. In src/stubs/djugular/djugular.blood:59,65-66, `pub service Mailer` only has `fn send(message: Message)`, yet `pub fn outbox() -> Vec<Message> needs { Mailer }`. There is no way for `outbox()` to read `Memory`'s sent messages without polluting `Mailer` with a test-only method that silently returns `[]` under `Sender`.
  2. docs/email.md never mentions that `djugular.mail.Mailer` is a public service you can implement for Resend/Postmark/Mailgun/SES HTTP APIs. And because `Way` is a closed enum (`Smtp(str) | Console`) and Blood `provide` blocks are static, a user who writes `layer Resend(key): Mailer` cannot use `Sender` to switch between `.Console` in dev and `Resend` in prod without duplicating their `provide` block or writing their own switching layer.
  3. Validation & `from_email` defaulting live in `Sender` (`Sender` needs `djugular.Configuration`; `send` and `Memory` do not — src/stubs/djugular/djugular.blood:60,64-65). That means custom `Mailer` layers and `Memory` bypass `from_email` defaulting and header-injection checks unless they re-implement them (and `Configuration` doesn't expose `from_email()` yet). Meanwhile `Sender(.Console)` pulls in `std.sys.Net` (and for real SMTP: `Dns`, `TlsRoots`, `Clock`, `Random`, `Poll`) even when it only prints to stdout.
- **Test:** Verified in Blood that a bare layer without parens (`provide { Memory }`) can hold `Shared<Mutex<Vec<Message>>>` with `defer`, work across `fork` tasks, and provide **two** services (`Mailer, Outbox`).
- **What to do instead:**
  - Make `Memory` provide `Mailer` and `Outbox`, so `outbox()` and `clear_outbox()` require `Outbox` (calling `outbox()` without `Memory` becomes a compile error, and `Mailer` stays a single-method service):
    ```blood
    pub service Mailer { fn send(message: Message) -> () fails { djugular.Error } }
    pub service Outbox { fn messages() -> Vec<Message>; fn clear() }
    pub layer Memory: Mailer, Outbox { ... }
    pub fn outbox() -> Vec<Message> needs { Outbox } { Outbox.messages() }
    pub fn clear_outbox() needs { Outbox } { Outbox.clear() }
    ```
  - Do validation (non-empty recipients, header/CRLF/NUL checks) in `djugular.mail.send` (so every backend — `Sender`, `Memory`, and custom HTTP APIs — enforces the same rules), and expose `djugular.Configuration.from_email()`.
  - Document writing a custom `Mailer` layer (e.g. an HTTP API using Blood's `http.Client`), and offer a wrapping `ConsoleInDebug(): Mailer needs { Mailer, Configuration, std.sys.Stdio }` or keep `Console` as a separate net-free layer alongside `Sender(way)`.

---

#### 5. `..djugular.mail.template(..)` breaks compile-time checks on `Message`, lacks `url()`/`debug` reload, and `templatelet` currently escapes `.txt` — **TESTED** & **READ**
- **What is wrong:**
  1. To make `..djugular.mail.template(..)?` compile (docs/email.md:100), `Message` gives **every** field a default (`to: []`, `subject: ""`, `body: ""` — src/stubs/djugular/djugular.blood:54-57). **TESTED:** `djugular.mail.send(.{})?` compiles cleanly with no recipients, no subject, and no body; and passing `body: "x"` alongside `..template(..)` silently overrides only `body` while keeping `html` from the template.
  2. `djugular.mail.template` only `needs { templatelet.Templates }` (src/stubs/djugular/djugular.blood:61). Unlike `djugular.render` (src/djugular/response.blood:18-48), it does not wire `ProjectTemplates` or `Configuration.debug()` — so email templates **cannot call `url(...)` or `static(...)`** and don't reload in debug mode.
  3. docs/email.md:105 promises "Values are escaped in the HTML and left alone in the text, so O'Brien stays O'Brien in both." **TESTED:** `templatelet.render("email/welcome.txt", Person { name: "O'Brien" })` currently returns `"Hello O&#x27;Brien"`, because `templatelet.render` hardcodes `autoescape: true` (src/templatelet/render.blood:24-26) and docs/templatelet.md:46,213 states "Values are always escaped."
  4. When probing for the optional `.html` sibling template, only `TemplateDoesNotExist` for *that exact file* should mean "no HTML part" — a missing `{% extends "email/base.html" %}` or a syntax error in `.html` must fail, not silently drop the HTML part.
- **What happens to a user:** Typos or forgotten `subject`/`body`/`to` slip past the compiler; `{{ url(...) }}` fails inside email templates; plain-text emails get HTML entities unless `templatelet` adds a plain render API.
- **What to do instead:** Add `templatelet.render_plain` (and note it in `docs/templatelet.md`), wire `url`/`static` (without request-only vars like `csrf_input`/`user`/`messages`) + debug reload in mail rendering, keep `subject` and `body` required on `Message`, and provide `send_template` (or a `Body` enum):
  ```blood
  pub struct Message {
      pub to: Vec<str> = []
      pub cc: Vec<str> = []
      pub bcc: Vec<str> = []
      pub subject: str          // required
      pub body: str             // required
      pub html: Option<str> = .None
      ...
  }
  pub struct Envelope {
      pub to: Vec<str> = []
      pub cc: Vec<str> = []
      pub bcc: Vec<str> = []
      pub subject: str
      pub from_email: Option<str> = .None
      pub reply_to: Vec<str> = []
      pub attachments: Vec<Attachment> = []
      pub headers: Vec<(str, str)> = []
  }
  djugular.mail.send_template("email/welcome", Welcome { user, cabin: "Heron" }, .{
      to: [user.email.clone()]
      subject: "Your cabin"
  })?
  ```

---

#### 6. `MailRefused` loses multi-recipient refusals, hides 4xx vs 5xx, and pollutes `djugular.Error` — **READ** & **OPINION**
- **What is wrong:** docs/email.md:107-115 defines `djugular.Error.MailRefused { address, .. }` (singular) and aborts delivery to all recipients.
  - Stopping on the first refused `RCPT TO` hides other bad recipients on the same message.
  - Conflating **4xx temporary refusals** (greylisting, mailbox full, rate limit — very common in SMTP) with **5xx permanent refusals** (no such user, syntax error) causes `drip` retries to either give up on transient failures or retry permanent failures forever, and tells users `"The mail server won't write to $address"` on a transient 451.
  - Sending `ErrorReports(["a@x", "gone@x", "b@x"])` as one multi-recipient message means one deactivated admin address prevents *all* admins from receiving error alerts.
  - Adding `MailRefused` directly to `djugular.Error` (src/djugular/views.blood:3) forces every exhaustive `match` on `djugular.Error` to handle a mail variant, whereas `hemorm` and `templatelet` have their own `Error` types with `impl djugular.Failure`.
- **What to do instead:** Keep atomic `RSET` before `DATA` as the default (see Question 2 below), but issue all `RCPT TO` commands first so you report **all** refused recipients with their SMTP code and `temporary: bool` (`code / 100 == 4`). Consider a dedicated `djugular.mail.Error` (with `impl djugular.Failure` → 500) if you want structured mail errors (`Refused { recipients }`, `Timeout`, `AuthFailed`, `TlsUnsupported`, `InvalidMessage`) without bloating `djugular.Error`. Have `ErrorReports` either send per-recipient or retry without permanently refused addresses.

---

#### 7. SMTP, MIME, timeout, and transaction pitfalls missing from the spec — **READ** & **OPINION**
From docs/email.md, docs/sqlite.md:46-56, `$S/up21/src/pkg/tls/README.md`, and `std.sys.Dns`:
- **Sending inside `hemorm.atomic` (not warned in `docs/email.md`):** On SQLite, `hemorm.atomic` holds the sole `BEGIN IMMEDIATE` write lock with a 5s `busy_ms` (docs/sqlite.md:36,46,53), while `mail.send` can block for 10s — starving every other write on the site into `DatabaseError`, AND sending phantom emails if the transaction later rolls back. `docs/email.md` must warn explicitly never to call `send` inside `atomic` (and point to `drip` / committing first).
- **10-second timeout is rigid, ambiguous, and DNS isn't bounded:** `std.sys.Dns.resolve(host)` has no timeout parameter (READ via `blood show --sig std.sys.Dns`), so a stuck DNS lookup can hang past 10s anyway. Meanwhile, 10s is too short for attachments or slow `DATA`-phase spam/DKIM checks (RFC 5321 allows minutes), and timing out *after* sending `<CRLF>.<CRLF>` creates duplicate emails on retry because the server may still deliver it. Make timeout configurable (e.g. connect timeout vs total/write timeout).
- **Header & address injection edge cases (docs/email.md:80,88):**
  - Reject `\0` as well as `\r` and `\n` in addresses, subjects, header names/values, and attachment names.
  - Validate header names are RFC 5322 `ftext` (ASCII 33–126 excluding `:`) and reject/forbid overriding framing headers (`From`, `To`, `Cc`, `Bcc`, `Subject`, `MIME-Version`, `Content-Type`, `Content-Transfer-Encoding`) via `headers`.
  - `address(name, email)` returns raw `str` and cannot reject bad `email` values like `a@b.com>, <evil@b.com`; `send` must strictly parse each list element as a *single* mailbox (no comma-separated multi-recipient smuggling) and RFC 2047-encode non-ASCII display names / subjects and RFC 2231-encode attachment filenames.
  - `address` should trim `name` and return bare `email` when empty: docs/email.md:80 passes `"${user.first_name} ${user.last_name}"`, which is `" "` for users without names (note `user.full_name()` already exists in src/djugular/auth/models.blood:60).
- **TLS / STARTTLS & AUTH details (docs/email.md:45-53):**
  - Blood's `pkg/tls` is TLS 1.3 only, no TLS 1.2, unaudited, with 21 `x509-limbo` `false_accept` xfails (READ in Blood's pkg/tls/README.md:30,145). Good that `email.md` flags TLS 1.3 and the audit status; note that some older SMTP relays are TLS 1.2-only.
  - On STARTTLS: must discard any buffered plaintext bytes before the handshake (CVE-2011-0411) and re-issue `EHLO` after TLS is up before trusting `AUTH`/`SIZE`. Define the `localhost` exception precisely (exact `localhost` / `127.0.0.1` / `[::1]`, and what happens if Mailpit advertises STARTTLS with a self-signed cert).
  - Document and support **both `AUTH PLAIN` and `AUTH LOGIN`** (Exchange/Office 365 and some relays require `LOGIN`, and skip `AUTH` when no credentials are in the URL).
  - URL encoding note (docs/email.md:53) omits `%25` (`%`), `%3F` (`?` — collides with `?encrypt=no`!), and `%23` (`#`), and AWS SES SMTP passwords routinely contain `/` and `+`. Offer a structured `SmtpOptions` alternative to URL strings.
- **Missing real-world features people will hit quickly:**
  - `Attachment` (src/stubs/djugular/djugular.blood:53) has no `content_type: Option<str> = .None` (needed for `.ics` invites or extensionless files) and no `content_id: Option<str> = .None` (inline HTML images `cid:...`).
  - No connection reuse / `send_many` (opening a new TCP + TLS 1.3 + AUTH session per message hits provider connection-rate limits when sending digests or bulk alerts).
  - Spec doesn't mention generating `Date` and `Message-ID` headers (required for deliverability and threading) or flagging the default `from_email: "webmaster@localhost"` (docs/project.md:84) in `check --deploy` / `Sender(.Smtp(..))`.

---

#### 8. Contradictions and gaps across the docs — **READ**
- **Template filename collision (docs/auth.md:132 vs docs/email.md:93):** `docs/auth.md:132` names the confirmation **web page** `registration/confirm_email.html` and the **email** `registration/confirm_email.txt`. That collides with `djugular.mail.template`'s `name.txt` + `name.html` convention — making an HTML confirmation email impossible (and risking emailing the `<form>` web page as the HTML body!). Rename the email templates to `registration/confirm_email_body.txt`/`.html` or `registration/confirm_email_email.txt`/`.html` (matching `password_reset_confirm.html` vs `password_reset_email.txt`/`.html`).
- **Missing confirmation template docs (docs/auth.md:45-55, 132):** `registration/confirm_email.html` is absent from the `Accounts` template table, and neither its context variables nor the confirmation email's context variables or post-confirm redirect/done page are documented.
- **Broken test example (docs/testing.md:38-53):** "Test the whole site" mounts `visitors.Server` and hits `/incidents/new/` → `/accounts/login/`, but omits `djugular.mail.Memory` (unlike docs/tutorial.md:371), so it won't compile on the tutorial project. It only passed `check.blood` because `fill_in.blood`'s `visitors` doesn't mount `Accounts`.
- **Broken dev `main` in `ErrorReports` example (docs/email.md:133):** Hardcodes `djugular.mail.Sender(.Smtp(djugular.env("EMAIL_URL")?))` instead of `way`, which crashes on startup in local dev without `EMAIL_URL`.
- **Django legacy baggage vs modern expectations (Question 7, OPINION):**
  - *Keep out (only there because Django has it):* 3-day `password_reset_timeout`, `"webmaster@localhost"` default `from_email`, building auth links from `Host` instead of `site_url`, and `ErrorReports` as a mail-only middleware rather than a general `ErrorReporter` hook.
  - *Missing compared to Django/Laravel/Rails:* first-class HTTP mail API guidance/extensibility, connection reuse/`send_many`, attachment `content_type` + inline `cid:` images, dev HTML email preview (beyond raw stdout), separate error-report sender (`SERVER_EMAIL` or explicit `from_email` on `ErrorReports`), and a throttled resend-confirmation flow.

---

### Answers to Questions 1–4 (where not already fully covered)

1. **API & plugging in HTTP mail APIs:** Covered in Findings 4 & 5. `send(.{..})` is ergonomic Blood, and `Sender(way)` is a pragmatic response to Blood's static `provide`, *provided* `Mailer` is documented as the public extension service for HTTP APIs (Resend, Postmark, Mailgun, SES), `Memory` exposes a separate `Outbox` service, `send` owns validation/defaulting, and `Message` stops defaulting `subject`/`body` just for `..template(..)`.
2. **All-or-nothing refusal vs Django's partial delivery (OPINION):** All-or-nothing (`RSET` before `DATA`) is **better than Django's silent partial delivery**. With retries (especially `drip` tasks, which retry on failure), partial delivery + returning an error causes duplicate emails to everyone who was accepted, while Django's behavior (swallowing `smtplib`'s refused-recipient dict) silently drops mail with zero signal. Make it even better by checking *all* `RCPT TO`s before `RSET`, returning the full refused list with 4xx/5xx classification, and recommending one-message-per-recipient (or catching and removing refused recipients) for broadcasts and `ErrorReports`.
3. **Requiring a `Mailer` whenever `Accounts` is mounted (OPINION):** **Right cost for password reset, too blunt if bundled unconditionally with login.** Catching an unconfigured mailer at compile time eliminates a classic Django production bug (forgetting `EMAIL_BACKEND` and discovering it when the first user clicks "Forgot password?"). However, forcing every site that only wants login/logout (internal tools, SSO-only sites, early prototypes) to thread `djugular.mail.Mailer` through `Urls`, `visitors`, `main`, and *every* whole-site test is heavy — and conflicts with `manage()` unless Finding 3 is resolved. Splitting `Accounts` (or offering a `PasswordReset` mount alongside login/logout, or keeping `Accounts` all-in-one while also providing `SignIn` without mail) gives compile-time safety without taxing sites that don't expose password reset.
4. **`ErrorReports` as a layer after `visitors.Server`:** Covered in Finding 1 — does not work as designed against `src/djugular/pages.blood` (`debug: false` discards the error before `Website` returns) and should become a `djugular.ErrorReporter` service called inside `finished`.

---

### What I'd keep as written
- **`djugular.mail.Mailer` as an effect/service with no runtime-default SMTP-to-localhost fallback**, and `djugular.mail.Memory` for isolated, zero-config tests that never touch the network.
- **Fail-closed STARTTLS by default on `smtp://` (port 587)** and implicit TLS on `smtps://` (port 465), refusing to send credentials in cleartext unless explicitly opted into (`?encrypt=no` or loopback).
- **Atomic `RSET` on recipient refusal** instead of Django's silent partial drop (upgraded to return all refused recipients + 4xx/5xx).
- **A `POST` confirmation button on `confirm_email`** to defend against email clients and security scanners that prefetch `GET` links.
- **Keeping `ErrorReports` stripped of POST bodies, cookies, and query strings by default** so secrets and PII aren't emailed in cleartext.
- **Single-URL SMTP config + `.Console` dev mode + Mailpit guidance** (with structured options added alongside URLs for awkward passwords).
