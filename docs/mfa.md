# A second step: authenticator apps and passkeys

`djugular.auth.mfa` gives people a second step to take when they log in: an authenticator app (TOTP), a passkey (WebAuthn), or one of ten recovery codes. It's a package of its own, on top of [`djugular.auth`](auth.md), which keeps the [guards](auth.md#ask-for-a-second-step) that insist on one.

## Set it up

1. Add `Dep { name: "djugular.auth.mfa", caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio] }` to `deps` in your site's `package.blood`, next to `djugular.auth`.
2. Add `djugular.auth.mfa.app()` to `apps` in your settings, after `djugular.auth.app()`. It has the tables for devices, passkeys and recovery codes, their pages' plain templates, and `/static/auth/passkeys.js`.
3. Provide `djugular.auth.mfa.Enabled` and `djugular.auth.mfa.DefaultConfig` (or `Configured(...)`, below) in `main`, beside `djugular.auth.Defaults`, and let `djugular.auth.mfa.manage()` answer `reset2fa`.
4. [Mount](views.md#mount-an-app) `djugular.auth.mfa.TwoFactor` at `/accounts/two_factor` with `djugular.auth.mfa.TwoFactorViews`, next to `djugular.auth.Accounts` at `/accounts`. They mail a security alert when somebody adds or removes a factor, so they need [a way to send mail](capillary.md#set-it-up).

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
        djugular.auth.Configured(.{ admin_second_step: true })
        djugular.auth.mfa.Configured(.{ issuer: "Camp Redwater" })
        djugular.auth.mfa.Enabled
        djugular.auth.Middleware
        djugular.auth.Letters
        visitors.Server
    } {
        if djugular.capillary.manage()? { return }
        if djugular.auth.mfa.manage()? { return }
        if djugular.auth.manage()? { return }
        djugular.manage()?
    }
}
```

`Enabled` goes on top of `djugular.auth.Defaults`' `NoSecondStep` in the same `provide`. It tells auth where the second step's pages are, and whether somebody has one, so [`second_step_required`](auth.md#ask-for-a-second-step), the login pages and [the admin](morgue.md) all ask it. The views that mount `TwoFactor` need its settings too:

```blood
@derive(djugular.Views)
pub service Site {
    @http.mount(path: "/accounts/two_factor")
    fn two_factor(mut r: http.At<djugular.auth.mfa.TwoFactor.Routes>) -> http.Response
    @http.mount(path: "/accounts")
    fn accounts(mut r: http.At<djugular.auth.Accounts.Routes>) -> http.Response
}

layer Urls: Site needs { djugular.Web, djugular.auth.SignInProviders, djugular.auth.SecondStep, djugular.auth.AccountHook, djugular.auth.BearerTokens, djugular.auth.Config, djugular.auth.mfa.Config, djugular.capillary.Mailer } {
    fn two_factor(mut r: http.At<djugular.auth.mfa.TwoFactor.Routes>) -> http.Response {
        provide { djugular.auth.mfa.TwoFactorViews } { djugular.auth.mfa.TwoFactor.handle(mut r) }
    }
    fn accounts(mut r: http.At<djugular.auth.Accounts.Routes>) -> http.Response {
        provide { djugular.auth.AccountsViews } { djugular.auth.Accounts.handle(mut r) }
    }
}

@derive(djugular.Serve)
fn visitors(mut req: http.Request) -> http.Response needs { djugular.Web, djugular.auth.SignInProviders, djugular.auth.SecondStep, djugular.auth.AccountHook, djugular.auth.BearerTokens, djugular.auth.Config, djugular.auth.mfa.Config, djugular.capillary.Mailer } {
    provide { Urls, Site.App } { http.App.handle(mut req) }
}
```

## Settings

The second step's settings are its own. `djugular.auth.mfa.DefaultConfig` has the defaults, and `djugular.auth.mfa.Configured(...)` instead of it says otherwise. It takes a `djugular.auth.mfa.Options`:

| Field | Default | What it does |
|---|---|---|
| `issuer` | the site's host | The name authenticator apps show beside the code |
| `rp_id`, `rp_name` | the site's host, `issuer` | The passkeys' Relying Party: a domain, never an IP address |
| `origins` | `[site_url]` | Where passkeys may be used from |
| `allow_passkey_login` | `true` | "Sign in with a passkey" on the login pages, which counts as the second step too |
| `max_verify_attempts`, `verify_window_secs` | `5`, `300` | How many wrong codes somebody may type in five minutes |
| `max_daily_attempts` | `25` | How many wrong codes somebody may type in a day |
| `pending_ttl_secs` | `300` | How long a login may wait for its second step |

`admin_second_step` stays in [auth's settings](auth.md#settings): set it to make staff take their second step before they open the admin.

## Pages

| URL | Template | Gets |
|---|---|---|
| `/accounts/two_factor/` | `registration/two_factor.html` | `totp_devices`, `passkeys` (with synced badge, `last_used_at`, and rename URL), `recovery_remaining`, and `setup_url` |
| `/accounts/two_factor/setup/` | `registration/two_factor_setup.html` | `otpauth_uri`, `qr_svg`, `secret_display`, `form`, and `recovery_codes` (shown once after confirmation) |
| `/accounts/two_factor/verify/` | `registration/two_factor_verify.html` | `form`, `next`, `has_totp`, `has_passkey`, and `passkey_begin_url` |
| `/accounts/two_factor/reauth/` | `registration/two_factor_reauth.html` | `form`, `next`, `has_passkey`, and `passkey_begin_url` |

Somebody without a second step who's asked to prove who they are again goes to auth's own [`/accounts/reauth/`](auth.md#ask-for-a-second-step) instead, for their password or an emailed code: a password alone never makes a second step fresh again.

## How the factors work

When a user with `user.has_second_step()` signs in with a password, a magic link, or [another site](social.md), [`djugular.auth.begin_login`](auth.md#login-pages) rotates the session into a short-lived pending state (`user()` stays `.None`) and sends them to `/accounts/two_factor/verify/`. Finishing the second step re-checks `is_active` and the password hash, rotates the session key, and records when they took it. Only wrong codes count against `max_verify_attempts` (per `verify_window_secs`) and `max_daily_attempts`; a right one is given back, so somebody who signs in often is never locked out.

Authenticator apps (`TotpDevice`) use RFC 6238 HMAC-SHA1 (6 digits, 30s step, ±1 skew), atomic replay prevention (`last_used_step`), per-user short and daily rate limits, AES-256-GCM + HKDF encryption at rest (with `Settings.secret_key_fallbacks` rotation), and an offline pure-Blood inline SVG QR code.

Passkeys (`Passkey`) implement WebAuthn Level 2 registration and assertion (`ES256`, `EdDSA`, `RS256`, purpose-bound single-use challenges, `origin`, `rpIdHash`, `UP`/`UV`, and atomic `sign_count` clone detection supporting synced `0/0` passkeys) with a CSP-safe static script (`/static/auth/passkeys.js`). When `allow_passkey_login: true` (the default), `/accounts/login/` and `/admin/login/` support browser Conditional UI (`autocomplete="username webauthn"` using stateless HMAC-signed challenges so anonymous page loads never write DB sessions or break multiple open tabs) and a "Sign in with a passkey" button that satisfies `second_step_required()`. Users can rename passkeys (`POST /accounts/two_factor/passkey/rename/{id}/`) and see synced/device-bound badges and `last_used_at` on `/accounts/two_factor/`.

With `signup: .Passkey` or `.PasswordAndPasskey` in auth's [account settings](auth.md#sign-up-passwordless-email-lockout-and-account-lifecycle), `/accounts/signup/` can make an account with a passkey and no password (`POST /accounts/two_factor/passkey/signup/begin/` -> `/finish/`). It generates a random 16-byte WebAuthn `user_handle`, writes no rows if the visitor cancels, and on `/finish/` atomically creates the passwordless `User`, `Passkey`, and ten single-use recovery codes.

Recovery codes (`RecoveryCode`) are ten 80-bit Crockford Base32 codes (`XXXX-XXXX-XXXX-XXXX`, normalizing `O -> 0` and `I`/`L -> 1`), stored as keyed HMAC-SHA256 and spent atomically. Deleting a user's last confirmed device wipes all remaining recovery codes in the same transaction. Somebody without a usable password, a linked provider, or email login can't remove their only passkey, since it's their only way in. `passkeys.js` shows the recovery codes from a new passkey and waits for "I have saved these codes" before moving on. Enrolling, adding, deleting, or regenerating factors requires fresh authentication (and a fresh second step if a device already exists) and invalidates the user's other sessions.

`djugular.auth.mfa.admins()` shows `TotpDevice` and `Passkey` in [the admin](morgue.md), read-only. To rescue a locked-out user (or sole superuser), run `blood run -- reset2fa <username>`, or call `djugular.auth.mfa.reset_two_factor(user)?`, which removes their factors, sessions and API tokens.

## Test it offline

- `djugular.auth.mfa.totp_code_at(secret_b32, unix_secs)? -> str` generates deterministic RFC 6238 TOTP codes.
- `djugular.auth.mfa.FakeAuthenticator.new(rp_id, origin)` acts as an offline P-256 WebAuthn authenticator (`create(options_json)`, `get(options_json)`, with configurable `uv`, `origin`, `sign_count`, and `counts`).
- `djugular.auth.login_client(mut client, user)?` logs in without a second step taken (so `second_step_required()` redirects); `djugular.auth.mfa.login_2fa_client(mut client, user)?` logs in with it taken, and fresh.
