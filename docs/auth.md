# Users, sessions and permissions

> [!CAUTION]
> Passwords are hashed with Blood's Argon2, and sessions are signed with its other cryptography. Blood says nobody has audited either, and not to use them in production. Don't ask real people for a password yet.

## Set it up

1. `djugular.auth` is a package of its own, next to `djugular`. Add `Dep { name: "djugular.auth", caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio] }` to `deps` in your site's `package.blood`.
2. Add `djugular.auth.app()` to `apps` in your settings. It has the tables for users, groups, permissions and sessions, the login pages' plain templates, and `passkeys.js`.
3. Provide its layers in `main`, and let `djugular.auth.manage()` answer its commands, as below.
4. Run `blood run -- migrate`, then `blood run -- createsuperuser`.
5. [Mount](views.md#mount-an-app) `djugular.auth.Accounts` at `/accounts`, for [the login pages](#login-pages). They send mail, so [set that up](capillary.md#set-it-up) too.

```blood
pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        djugular.Config(settings())
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        djugular.templatelet.Dir("templates")
        djugular.capillary.Sender(.Console, from: "Camp Redwater <office@example.com>")
        djugular.capillary.Draining
        djugular.capillary.NoErrorReports
        djugular.auth.Defaults
        djugular.auth.Configured(.{ login_redirect_url: "/camp/" })
        djugular.auth.Middleware
        djugular.auth.Letters
        visitors.Server
    } {
        if djugular.capillary.manage()? { return }
        if djugular.auth.manage()? { return }
        djugular.manage()?
    }
}
```

`djugular.auth.Defaults` is no [social login](#log-in-with-another-site), the default [hooks](#provision-profiles-and-enforce-custom-rules), no [Bearer tokens](api.md#turn-it-on), and the default [settings](#settings). Swap any of the first four for your own: list `djugular.auth.NoSocial`, `DefaultSocialHook`, `DefaultAccountHook`, `NoBearerTokens` and `DefaultConfig` one by one, and replace the one you want. Views that mount `Accounts` (and [the admin](morgue.md), which needs `djugular.morgue.Registry` as well) need those services too, so write them next to `djugular.Web`:

```blood
@derive(djugular.Serve)
fn visitors(mut req: http.Request) -> http.Response needs { djugular.Web, djugular.auth.Social, djugular.auth.SocialHook, djugular.auth.AccountHook, djugular.auth.BearerTokens, djugular.auth.Config, djugular.capillary.Mailer } {
    provide { Urls, Site.App } { http.App.handle(mut req) }
}
```

`djugular.auth.Middleware` runs on every request, after CSRF. It reads Bearer tokens, enforces [impersonation](#view-the-site-as-another-user-staff-impersonation), adds its banner, and gives templates `user` and `impersonation`. `runserver` and `check` refuse to start without it. `djugular.auth.Letters` writes the mail the account pages leave for [capillary](capillary.md), such as password resets and security alerts.

`djugular.auth.manage()` answers `migrate` (and then makes [permissions](#permissions) for new models), `createsuperuser`, `changepassword`, `reset2fa` and `unlock`, and checks the account settings before `runserver` and `check`.

## Settings

Auth's settings are its own, not `djugular.Settings`. `djugular.auth.Defaults` has the defaults, and `djugular.auth.Configured(...)` in the same `provide` says otherwise, as `main` above does. It takes a `djugular.auth.Options`:

| Field | Default | What it does |
|---|---|---|
| `login_url`, `login_redirect_url` | `/accounts/login/`, `/` | Where people are sent to log in, and where they go afterwards. See [login pages](#login-pages) |
| `password_reset_timeout` | `3600` | How long a link to [reset a password](#forgotten-passwords) works. An hour, in seconds |
| `confirm_email` | `false` | Nobody can log in before they've [confirmed their address](#confirm-an-email-address) |
| `admin_second_step` | `false` | Staff need a [second step](#ask-for-a-second-step) for the admin |
| `two_factor` | `TwoFactorOptions {}` | Authenticator apps, passkeys, and how many wrong codes count. See [a second step](#ask-for-a-second-step) |
| `account` | `AccountOptions {}` | Signup, email login, lockout, impersonation and security alerts. See [account lifecycle](#sign-up-passwordless-email-lockout-and-account-lifecycle) |

Anything that asks who's logged in reads them, so its `needs` names `djugular.auth.Config` next to `djugular.Web`, as `visitors` above does. A test provides `djugular.auth.Defaults`, and `Configured` beside it to change them.

## Who is asking

```blood
fn greeting() -> str needs { djugular.Web, djugular.auth.Config } fails { djugular.hemorm.Error } {
    match djugular.auth.user()? {
        .Some(user) => "Hello, ${user.username}"
        .None => "Hello, stranger"
    }
}
```

To insist on somebody, use `login_required`. A stranger is sent to log in, and brought back afterwards:

```blood
fn my_reports() -> Vec<Incident> needs { djugular.Web, djugular.auth.Config } fails { djugular.Error, djugular.hemorm.Error } {
    let user = djugular.auth.login_required()?
    Incident.objects().filter { i => i.reporter.eq(user.key()) }.all()?
}
```

In a template, `user` is always there, once `djugular.auth.Middleware` is [in `main`](#set-it-up):

```html
{% if user.is_authenticated %}Hello, {{ user.username }}{% else %}<a href="{{ url("accounts:login") }}">Log in</a>{% endif %}
```

## Login pages

Mount `djugular.auth.Accounts` at `/accounts`, as [the tutorial](tutorial.md#put-it-together) does, and you have pages to log in, log out, change a password and [reset a forgotten one](#forgotten-passwords). They're plain until you add your own, under the names Django uses:

| Template | Gets |
|---|---|
| `registration/login.html` | `form`, `next`, `can_reset`, `allow_signup`, `allow_magic_link`, `allow_passkey_login`, and `providers`: configured social providers (`name`, `label`, `start_url`) |
| `registration/signup.html` | `form`, `next`, `allow_password_signup`, `allow_passkey_signup`, and `providers` |
| `registration/magic_login.html` | `form`, `sent`, and `mode` |
| `registration/magic_verify.html` | `form`, `has_link_token`, `account_label`, and `next` |
| `registration/connections.html` | `accounts`, `connectable`, `has_password`, and `can_disconnect` |
| `registration/two_factor.html` | `totp_devices`, `passkeys` (with synced badge, `last_used_at`, and rename URL), `recovery_remaining`, and `setup_url` |
| `registration/two_factor_setup.html` | `otpauth_uri`, `qr_svg`, `secret_display`, `form`, and `recovery_codes` (shown once after confirmation) |
| `registration/two_factor_verify.html` | `form`, `next`, `has_totp`, `has_passkey`, and `passkey_begin_url` |
| `registration/two_factor_reauth.html` | `form`, `next`, `has_second_step`, `has_password`, `has_passkey`, `can_email_reauth`, and `passkey_begin_url` |
| `registration/sessions.html` | `sessions` (`SessionInfo`: `id`, `is_current`, `device`, `ip_address`, `created_at`, `last_seen_at`, `revoke_url`) |
| `registration/tokens.html` | `tokens` (`TokenInfo`), `scopes`, `created_token` (shown once), `default_lifetime_days`, and `max_lifetime_days`. The page is there with [`djugular.api.Tokens`](api.md#turn-it-on) provided and `enabled` on in [`djugular.api.TokenOptions`](api.md#scoped-personal-access-tokens) |
| `registration/email_change.html` | `form` and `current_email` |
| `registration/delete_account.html` | `form` and `username` |
| `registration/logged_out.html` | |
| `registration/password_change_form.html` | `form` (or a set-password form without `old_password` for social-only accounts) |
| `registration/password_change_done.html` | |
| `registration/password_reset_form.html` | `form` |
| `registration/password_reset_done.html` | |
| `registration/password_reset_confirm.html` | `form`, or no `form` if the link is no good |
| `registration/password_reset_complete.html` | |
| `registration/confirm_email.html` | `address`, or no `address` if the link is no good |
| `registration/confirm_email_done.html` | |

If your site has no mail, mount `djugular.auth.Logins` instead. It has only the pages to log in, log out and change a password, so a forgotten one is yours to fix, with `blood run -- changepassword robin`.

To log out, send a form:

```html
<form method="post" action="{{ url("accounts:logout") }}">{{ csrf_input }}<button>Log out</button></form>
```

After logging in, people go back to the page that sent them, or to `login_redirect_url` in auth's [settings](#settings). If you mount the pages somewhere else, set `login_url` too.

To write your own, there are three functions:

```blood
fn log_in(data: LoginForm) -> bool needs { djugular.Web, djugular.auth.Config } fails { djugular.hemorm.Error } {
    match djugular.auth.authenticate(data.username, data.password)? {
        .Some(user) => { djugular.auth.login(user)?; true }
        .None => false
    }
}

fn log_out() needs { djugular.Web } fails { djugular.hemorm.Error } {
    djugular.auth.logout()?
}
```

`login` gives the session a new key, and `logout` throws the session away. When somebody changes their password, every other place they were logged in is logged out.

## Forgotten passwords

The login page links to `/accounts/password_reset/`, which asks for an address and sends a link to it. The page comes with `djugular.auth.Accounts`, which needs [a way to send mail](capillary.md#set-it-up), or it doesn't compile. [The tutorial](tutorial.md#put-it-together) shows where that goes.

- **A link works once,** for an hour, or `password_reset_timeout` in auth's [settings](#settings). Opening it doesn't use it up, but choosing a password does. It also stops working if the person logs in, or changes their password or address.
- **A new password logs them out everywhere,** and they log in with it.
- **A stranger can't use the page to find out who has an account.** It only makes a note of the address and says the same thing to everybody. `runserver` looks for the account afterwards.
- **The link goes to the address on the account,** not the one that was typed. Capitals don't matter.
- **If several people share an address,** each gets a link of their own, with their username in it.
- **Some people don't get one:** those with `is_active` off, and those who log in with another site and have no password.
- **An address gets one letter a minute, and five an hour** (`account.lockout.max_email_requests_per_hour` in auth's [settings](#settings); `0` lifts the hourly cap), so nobody can use the page to fill somebody's inbox.

To write the mail yourself, add these templates. They get `user` and `link`:

| Template | |
|---|---|
| `email/password_reset.txt` | The text |
| `email/password_reset.html` | The same as HTML, if you want any |
| `email/password_reset_subject.txt` | One line |

Django keeps these in `registration/`, next to the pages. Here all mail is in `email/`.

## Log in with another site

Provide `djugular.auth.SocialProviders([...])` in `main` (alongside `http.Client`), and the login page on `djugular.auth.Accounts` or `Logins` gets a button for each provider:

```blood
fn camp_providers(github_id: str, github_secret: djugular.env.Secret, sso_id: str, sso_secret: djugular.env.Secret) -> Vec<djugular.auth.Provider> {
    [
        djugular.auth.Provider.github(github_id, github_secret)
            .with_label("Continue with GitHub")
        djugular.auth.Provider.oidc("headquarters", "https://sso.campredwater.org", sso_id, sso_secret)
            .with_label("Camp HQ")
            .allowed_domains(["campredwater.org"])
    ]
}
```

Built-in presets all take a [`djugular.env.Secret`](env.md#djugularsecret) so Secret Guard keeps client secrets out of responses and logs:

| Preset | Protocol and notes |
|---|---|
| `Provider.github(id, secret)` | OAuth2 using numeric user IDs and primary verified emails from `/user/emails` |
| `Provider.google(id, secret)` | OpenID Connect (`https://accounts.google.com`) |
| `Provider.gitlab(id, secret)` and `gitlab_at(issuer, id, secret)` | OpenID Connect |
| `Provider.microsoft(tenant, id, secret)` | OpenID Connect with an explicit tenant (`"common"`, `"organizations"`, or a tenant ID; emails aren't treated as verified unless you opt in) |
| `Provider.apple(service_id, team_id, key_id, private_key)` | OpenID Connect with ES256 client-secret JWTs and a `POST -> 303 -> GET` `form_post` handoff so `SameSite=Lax` sessions survive |
| `Provider.oidc(name, issuer, id, secret)` | Any OpenID Connect provider with lazy `/.well-known/openid-configuration` discovery and JWKS verification (`RS256`/`RS384`/`RS512`, `PS256`, `ES256`/`ES384`, `EdDSA`) |

Register `/accounts/social/{provider}/callback/` as the callback URL with your provider (for example, `https://camp.example.com/accounts/social/github/callback/`). Set `site_url` when running behind a proxy so callback URLs never trust an arbitrary `Host` header.

### Policy and account matching

Every provider starts fail-closed. A new `(provider, issuer, provider_uid)` creates an active `User` with an unusable password (`!user.has_usable_password()`). If the email already belongs to an existing `User`, djugular refuses to auto-link and asks the user to sign in the old way first and connect the provider on `/accounts/connections/`. Unverified emails never claim an account: `User.email` and `confirmed_email` are only set from a provider-verified address.

On `/accounts/connections/`, users see their linked `SocialAccount` rows and cannot disconnect their last remaining login method until they set a password (on `/accounts/password_change/`, which skips the old-password prompt for passwordless accounts) or connect another provider. Login starts with a CSRF-protected `POST /accounts/social/{provider}/` using PKCE (`S256`), a single-use session-bound `state` (10-minute TTL, up to 5 open tabs, consumed before exchanging the code), OIDC `nonce`, `iss`/`aud`/`azp`/`exp`/`iat` checks, and local-only `next` validation.

Per-provider builder options:

| Option | What it does |
|---|---|
| `.with_label("...")` | Button label on the login and connections pages |
| `.add_scopes([...])` / `.with_scopes([...])` | Append to or replace default scopes (OIDC always keeps `"openid"`) |
| `.allow_signup(false)` | Reject unknown accounts (existing or pre-provisioned users only) |
| `.allowed_domains(["campredwater.org"])` | Case-insensitive domain match for signup, login, and linking (needs a verified email unless `.trust_unverified_email(true)` is set) |
| `.link_verified_email(true)` | Opt-in for trusted corporate SSO issuers to link pre-provisioned users on first verified sign-in. It links an account only if its email is confirmed, or if it has never been used: no password, passkey, authenticator, recovery codes, or past sign-in |
| `.store_tokens(true)` | Off by default; encrypts `access_token` and `refresh_token` at rest with AES-256-GCM (HKDF-SHA256 from `secret_key`, versioned, AAD bound to `provider + issuer + uid`), decrypted via `djugular.auth.social_access_token(account)?`. A later sign-in that comes back without a `refresh_token` keeps the stored one, and a sign-in fails rather than storing tokens it couldn't encrypt |

### Provision profiles and enforce custom rules

Provide a `djugular.auth.SocialHook` layer to create app profiles, read provider claims (`identity.claims: std.json.Value`), sync roles, or reject sign-ins with `djugular.Error.PermissionDenied`. All three hooks run inside `djugular.hemorm.atomic` before the session is rotated, so a failure rolls back the `User` and `SocialAccount`:

```blood
pub layer CampSocialHook: djugular.auth.SocialHook needs { djugular.hemorm.Db } {
    fn on_signup(user: djugular.auth.User, _account: djugular.auth.SocialAccount, _identity: djugular.auth.SocialIdentity) fails { djugular.Error, djugular.hemorm.Error } {
        let _ = user
    }
    fn on_connect(_user: djugular.auth.User, _account: djugular.auth.SocialAccount, _identity: djugular.auth.SocialIdentity) fails { djugular.Error, djugular.hemorm.Error } {}
    fn on_login(_user: djugular.auth.User, _account: djugular.auth.SocialAccount, _identity: djugular.auth.SocialIdentity) fails { djugular.Error, djugular.hemorm.Error } {}
}
```

### Test social login offline

Swap `SocialProviders` for `djugular.auth.FakeSocial(providers, exchanges)` in tests to run the full HTTP routes, CSRF, state, single-use authorization codes, PKCE `S256` verification, domain and signup policies, account matching, lockout guard, and `SocialHook` without network access:

```blood
fn fake_github() -> djugular.auth.FakeExchange {
    djugular.auth.FakeExchange {
        provider: "github"
        code: "gh-code-1"
        identity: djugular.auth.SocialIdentity {
            provider: "github"
            issuer: "https://github.com"
            uid: "101"
            email: "robin@example.com"
            email_verified: true
            name: "Robin"
            username: "robin"
        }
    }
}
```

## Confirm an email address

Anybody can type anybody's address. To find out whether it's theirs, send them a link when they sign up:

```blood
fn sign_up(data: SignUpForm) -> http.Response needs { djugular.Web, djugular.auth.Config, djugular.capillary.Mailer } fails { djugular.Error, djugular.hemorm.Error } {
    let user = djugular.auth.create_user(data.email, data.email, data.password)?
    djugular.auth.send_confirmation(user)?
    djugular.messages.info("Check your mail. Do it before dark.")?
    djugular.redirect("/")
}
```

The link opens a page of `djugular.auth.Accounts` with a button to press, because some mail programs open every link before you do. It works for three days. `user.has_confirmed_email()` says whether they pressed the button. Resetting a password with a link confirms the address too.

When somebody moves, call `change_email`:

```blood
fn new_address(address: str) needs { djugular.Web, djugular.auth.Config, djugular.capillary.Mailer } fails { djugular.Error, djugular.hemorm.Error } {
    let user = djugular.auth.login_required()?
    djugular.auth.change_email(user, address)?
}
```

It sends a link to the new address, and keeps the old one until they press the button. A typo doesn't lock them out. The old address is told about it, in case it wasn't them. If you change `user.email` yourself, the new one isn't confirmed.

To insist on it, set `confirm_email: true` in auth's [settings](#settings): `djugular.auth.Configured(.{ confirm_email: true })`. Then:

- **`authenticate` gives nothing for somebody who hasn't confirmed,** as if they were inactive. If they had the right password, the login page sends them a new link and says so.
- **It counts for people who have an account already.** They're logged out, and get a link when they log in again. Somebody without an address can't get one, so give them one first.
- **Superusers can always log in,** so you can't lock yourself out.

An address gets as many of these as it gets [password links](#forgotten-passwords): one a minute, and five an hour.

The mails are `email/confirm_email` and `email/email_changed`, each with a `.txt`, an `.html` if you want one, and a `_subject.txt`. They get `user`, and the first one gets `link`. The second goes to the old address and gets `address`, the new one.

## Ask for a second step

People can add an authenticator app (TOTP) or a passkey (WebAuthn) from `/accounts/two_factor/`, and get ten single-use recovery codes to print once their first device is confirmed. To insist on a second step for one view:

```blood
fn personnel_files() -> djugular.auth.User needs { djugular.Web, djugular.auth.Config } fails { djugular.Error, djugular.hemorm.Error } {
    djugular.auth.second_step_required()?
}
```

Somebody who hasn't set up a second step is sent to `/accounts/two_factor/setup/?next=...`; somebody who has one but hasn't verified in this session is sent to `/accounts/two_factor/verify/?next=...`; API requests using `Authorization: Bearer` fail closed with `403 PermissionDenied`.

For sensitive actions that need recent confirmation, use `fresh_auth_required(max_age_secs)` or combine both checks in one `AuthPolicy`:

```blood
fn shred_personnel_files() -> djugular.auth.User needs { djugular.Web, djugular.auth.Config } fails { djugular.Error, djugular.hemorm.Error } {
    djugular.auth.auth_required(djugular.auth.AuthPolicy {
        second_step: true
        max_age_secs: .Some(300)
    })?
}
```

Set `admin_second_step: true` in auth's [settings](#settings) to require `second_step_required()` across [morgue](morgue.md), and configure WebAuthn / rate limits in `two_factor`. Provide them with `djugular.auth.Configured(two_factor_options())`:

```blood
fn two_factor_options() -> djugular.auth.Options {
    djugular.auth.Options {
        admin_second_step: true
        two_factor: djugular.auth.TwoFactorOptions {
            issuer: "Camp Redwater"
            rp_id: "localhost"
            origins: ["http://localhost:8000"]
        }
    }
}
```

How the factors work:

When a user with `user.has_second_step()` signs in with a password or [another site](#log-in-with-another-site), djugular rotates the session into a short-lived pending state (`user()` stays `.None`) and sends them to `/accounts/two_factor/verify/`. Finishing the second step re-checks `is_active` and the password hash, rotates the session key, and records `_auth_2fa_at` and `_auth_fresh_at`. Only wrong codes count against `two_factor.max_verify_attempts` (per `verify_window_secs`) and `max_daily_attempts`; a right one is given back, so somebody who signs in often is never locked out.

Authenticator apps (`TotpDevice`) use RFC 6238 HMAC-SHA1 (6 digits, 30s step, ±1 skew), atomic replay prevention (`last_used_step`), per-user short and daily rate limits (5 per 5 minutes and 25 per 24 hours), AES-256-GCM + HKDF encryption at rest (with `Settings.secret_key_fallbacks` rotation), and an offline pure-Blood inline SVG QR code.

Passkeys (`Passkey`) implement WebAuthn Level 2 registration and assertion (`ES256`, `EdDSA`, `RS256`, purpose-bound single-use challenges, `origin`, `rpIdHash`, `UP`/`UV`, and atomic `sign_count` clone detection supporting synced `0/0` passkeys) with a CSP-safe static script (`/static/auth/passkeys.js`). When `allow_passkey_login: true` (the default), `/accounts/login/` and `/admin/login/` support browser Conditional UI (`autocomplete="username webauthn"` using stateless HMAC-signed challenges so anonymous page loads never write DB sessions or break multiple open tabs) and a "Sign in with a passkey" button that satisfies `second_step_required()`. Users can rename passkeys (`POST /accounts/two_factor/passkey/rename/{id}/`) and see synced/device-bound badges and `last_used_at` on `/accounts/two_factor/`.

Recovery codes (`RecoveryCode`) are ten 80-bit Crockford Base32 codes (`XXXX-XXXX-XXXX-XXXX`, normalizing `O -> 0` and `I`/`L -> 1`), stored as keyed HMAC-SHA256 and spent atomically. Deleting a user's last confirmed 2FA device wipes all remaining recovery codes in the same transaction. Somebody without a usable password, a linked provider, or email login can't remove their only passkey, since it's their only way in. `passkeys.js` shows the recovery codes from a new passkey and waits for "I have saved these codes" before moving on. Enrolling, adding, deleting, or regenerating factors requires fresh authentication (and fresh 2FA if a device already exists) and invalidates the user's other sessions. `TotpDevice` and `Passkey` are read-only in `morgue`'s `djugular.morgue.auth_admins()`; to rescue a locked-out user (or sole superuser), run `blood run -- reset2fa <username>`.

### Test two-factor auth offline

- `djugular.auth.totp_code_at(secret_b32, unix_secs)? -> str` generates deterministic RFC 6238 TOTP codes.
- `djugular.auth.FakeAuthenticator.new(rp_id, origin)` acts as an offline P-256 WebAuthn authenticator (`create(options_json)`, `get(options_json)`, with configurable `uv`, `origin`, `sign_count`, and `counts`).
- `djugular.auth.login_client(mut client, user)?` logs in without 2FA verified (so `second_step_required()` redirects); `djugular.auth.login_2fa_client(mut client, user)?` logs in with 2FA and fresh auth verified.

## Sign up, passwordless email, lockout, and account lifecycle

Configure self-service signup, passkey-first signup, passwordless magic links and 6-digit email codes, brute-force lockout, and account lifecycle through `account` in auth's [settings](#settings):

```blood
fn account_options() -> djugular.auth.Options {
    djugular.auth.Options {
        account: djugular.auth.AccountOptions {
            signup: .PasswordAndPasskey
            email_login: .LinkAndCode
            allow_email_change: true
            allow_account_delete: true
            security_alerts: true
            lockout: djugular.auth.LockoutOptions {
                max_attempts: 5
                window_secs: 900
                cooloff_secs: 900
                backoff_factor: 2
            }
        }
    }
}
```

Self-service signup lives at `/accounts/signup/`. `SignupMode` is `.Closed` (default), `.Password`, `.Passkey`, or `.PasswordAndPasskey`. Passkey signup (`POST /accounts/signup/passkey/begin/` -> `/finish/`) generates a random 16-byte WebAuthn `user_handle`, writes no rows if the visitor cancels, and on `/finish/` atomically creates the passwordless `User`, `Passkey`, and ten single-use recovery codes.

Magic links and 6-digit email codes live at `/accounts/magic/`. `EmailLoginMode` is `.Disabled` (default), `.LinkOnly`, `.CodeOnly`, or `.LinkAndCode`. Only a single active account whose `confirmed_email` matches gets mail; unknown, unconfirmed, or shared addresses see the same "Check your email" page. Opening the link (`GET /accounts/magic/verify/?token=...`) redirects to a clean URL and shows the account name on a CSRF-protected `POST` confirmation button so email scanners never consume it and login CSRF is blocked. The 6-digit code is stored as a keyed HMAC-SHA256 bound to the requesting browser (up to 5 attempts). Completing email login always goes through `begin_login`, so users with 2FA still pass their second step. Passwordless users without 2FA can also reauthenticate via email code on `/accounts/two_factor/reauth/`.

Database brute-force lockout (`account.lockout`) is on by default for password login, `/admin/login/`, password reset, signup, and magic-link requests, with progressive per-account cooldowns (counting unknown usernames the same way and never blocking passkeys). Set `trust_proxy_headers: true` in `djugular.Settings` behind a reverse proxy (or use `client.from_ip(...)` in tests) to add per-IP flood caps. Inspect or clear lockouts with `djugular.auth.is_locked_out(username, ip)?`, `djugular.auth.unlock_user(username)?`, `djugular.auth.unlock_ip(ip)?`, `morgue`'s superuser-only `AuthLockout` view, or `blood run -- unlock --user <name> | --ip <ip> | --all`.

Active sessions live at `/accounts/sessions/`. `Session` keeps indexed `user_id`, `ip_address`, `user_agent`, `created_at`, and throttled `last_seen_at` (updated at most once per `djugular.Settings.session_touch_secs`, without extending expiry). Users can inspect active devices, revoke one session (`POST /accounts/sessions/revoke/{id}/`), or sign out all other devices (`POST /accounts/sessions/revoke_others/`). In code, `djugular.auth.active_sessions(user)? -> Vec<djugular.auth.SessionInfo>` returns summaries without session keys or payloads, and `djugular.auth.revoke_session(user, id)? -> bool` revokes one.

Email change (`/accounts/email/change/`) and account deletion (`/accounts/delete/`) both require `fresh_auth_required(300)`. Email change reuses `change_email` and `/accounts/confirm_email/{token}/`, rejecting addresses already confirmed on another account, alerting the old address, and invalidating open magic-link tokens once confirmed. Account deletion requires typing the username, refuses deleting the last active superuser, removes all sessions and credentials, and logs out.

When `Accounts` is mounted and `security_alerts: true` (the default), djugular sends post-commit `capillary` alerts (`email/security_alert.txt` and `_subject.txt`) on password change or reset, email change, 2FA changes, token creation or rotation, and account deletion. Provide a `djugular.auth.AccountHook` layer to check invite codes, create app profiles atomically on signup, authorize impersonation (`before_impersonate`), block or clean up deletes, or record `AuthEvent` audit logs (passwords and CSRF tokens are stripped from `req.extra`):

```blood
pub layer CampAccountHook: djugular.auth.AccountHook needs { djugular.hemorm.Db } {
    fn before_signup(req: djugular.auth.SignupRequest) -> Option<(str, str)> fails { djugular.hemorm.Error } {
        let _ = req
        .None
    }
    fn after_signup(user: djugular.auth.User, _req: djugular.auth.SignupRequest) fails { djugular.Error, djugular.hemorm.Error } {
        let _ = user
    }
    fn before_impersonate(_actor: djugular.auth.User, _target: djugular.auth.User, reason: str) -> Option<str> fails { djugular.hemorm.Error } {
        if reason.starts_with("TICKET-") { .None } else { .Some("Enter a support ticket starting with TICKET-.") }
    }
    fn before_delete(_user: djugular.auth.User) -> Option<str> fails { djugular.hemorm.Error } { .None }
    fn on_event(_event: djugular.auth.AuthEvent) {}
}
```

## View the site as another user (staff impersonation)

Support staff can inspect the site as a user from [morgue](morgue.md) (`POST /admin/auth/user/{id}/impersonate/`) or via `djugular.auth.start_impersonation(target, reason)?` when opted in through `account.impersonation` in auth's [settings](#settings):

```blood
fn impersonation_options() -> djugular.auth.Options {
    djugular.auth.Options {
        account: djugular.auth.AccountOptions {
            impersonation: djugular.auth.ImpersonationOptions {
                enabled: true
                require_superuser: true
                require_second_step: true
                require_reason: true
                read_only: true
                max_duration_secs: 900
            }
        }
    }
}
```

Only superusers may impersonate by default. Setting `require_superuser: false` allows active staff with `auth.impersonate_user`, who still cannot impersonate staff, superusers, or anyone holding permissions the actor lacks. Nobody can impersonate a superuser, an inactive user, or themselves, and impersonations cannot be nested.

With `read_only: true` (the default), mutating requests (`POST`, `PUT`, `PATCH`, `DELETE`) answer `403` except `POST /accounts/impersonate/stop/` and `POST /accounts/logout/`. Set `allow_writes: true` to offer an explicit per-session "Allow writes" opt-in recorded on `ImpersonationLog`. Even when writes are allowed, `/admin/*` and sensitive account routes (`/accounts/password_change/`, `/email/change/`, `/two_factor/*`, `/connections/*`, `/tokens/*`, `/sessions/*`, `/delete/`) return `403`, and `fresh_auth_required()` and `second_step_required()` fail closed with `403`.

During impersonation, `djugular.auth.user()` returns the impersonated user so views and row-level `djugular.hemorm.Db` layers see their exact perspective, `djugular.auth.real_user()` returns the staff actor, and `djugular.auth.is_impersonating()` reports whether impersonation is active. Every request re-checks the actor's active status, password hash, permission, and deadline, ending impersonation if expired or revoked. Starting and stopping write an immutable `ImpersonationLog` row (read-only, superuser-only in `morgue`).

Templates receive `impersonation` (`active`, `actor_username`, `target_username`, `read_only`, `stop_url`), and `auto_banner: true` (default) injects a CSP-safe top banner with a CSRF-protected Stop button into full HTML responses (skipping Inertia, htmx, JSON, and redirects). Stopping (`POST /accounts/impersonate/stop/` or `djugular.auth.stop_impersonation()?`) clears target session state, restores the actor's session with a rotated key (without refreshing freshness), and stamps `ImpersonationLog.ended_at`.

## Make a user

`blood run -- createsuperuser` makes the first one. In code:

```blood
fn register(data: LoginForm) -> djugular.auth.User needs { djugular.Web } fails { djugular.hemorm.Error } {
    let user = djugular.auth.create_user(data.username, "robin@example.com", data.password)?
    user.first_name = "Robin"
    user.save()?
    user
}
```

`password` holds a hash, never the password, and templates don't get it. Change it with `user.set_password("..")?`, then save. `blood run -- changepassword robin` does it from the terminal.

`create_user` takes any password. In a form where people choose their own, ask what's wrong with it first:

```blood
fn choose(user: djugular.auth.User, password: str) -> Vec<str> { djugular.auth.password_problems(password, user) }
```

It's Django's rules: at least 8 characters, not only numbers, not one of the common ones, and not too much like the person's name or address. The login pages and `createsuperuser` use it too.

## Keep more about a user

`djugular.auth.User` is the same for every project. Put anything else in a model of your own:

```blood
@derive(djugular.hemorm.Model)
pub struct Counselor {
    id: i64 = 0
    @djugular.hemorm.Model(on_delete: .Cascade, unique: true) user: djugular.hemorm.ForeignKey<djugular.auth.User>
    cabin: str = ""
    last_seen: Option<std.time.Timestamp> = .None
}
```

## Permissions

Every model has four, which `migrate` makes: `camp.view_incident`, `camp.add_incident`, `camp.change_incident` and `camp.delete_incident`. Give them to a user or a group in the admin. A superuser has them all.

```blood
fn explain(incident: Incident) needs { djugular.Web, djugular.auth.Config } fails { djugular.Error, djugular.hemorm.Error } {
    let _ = djugular.auth.permission_required("camp.change_incident")?
    let _ = Incident.objects().filter { i => i.id.eq(incident.id) }.update { i => [i.status.set(.Explained)] }?
}
```

Without the permission it's a 403. To ask instead of insist, use `user.has_perm("camp.change_incident")?`.

## Sessions

A session keeps text for one visitor between requests:

```blood
fn pack(item: str) needs { djugular.Web } fails { djugular.hemorm.Error } {
    let bag = djugular.session.get("bag")? ?? ""
    djugular.session.set("bag", "$bag,$item")?
}
```

`djugular.session.delete("bag")?` forgets one thing, and `flush()?` forgets everything. A session is saved once, when the page is done, and not if the page failed with a 500. Sessions are kept in the database, in `djugular.Session` rows that `djugular.auth.app()` makes the table for, and last two weeks unless you change `session_cookie_age`. A visitor whose session is never used doesn't have one, or a cookie. `blood run -- clearsessions` removes the old ones.

## Messages

A message is shown once, on the next page the visitor sees:

```blood
fn saved() -> http.Response needs { djugular.Web } fails { djugular.hemorm.Error } {
    djugular.messages.success("Your report is filed. Lock your cabin door.")?
    djugular.redirect("/")
}
```

There's `info`, `success`, `warning` and `error`. Show them in your base template:

```html
{% for message in messages %}<p class="{{ message.tags }}">{{ message }}</p>{% endfor %}
```
