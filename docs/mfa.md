# Two-factor auth and passkeys

A password can be guessed, and the camp's have been. `djugular.auth.mfa` gives people a second step to take when they log in: an authenticator app (TOTP), a passkey (WebAuthn), or one of ten recovery codes. It's a package of its own, on top of [`djugular.auth`](auth.md), whose [`second_step_required` and `fresh_auth_required`](auth.md#ask-for-a-second-step) insist on one.

## Set it up

1. Add `Dep { name: "djugular.auth.mfa", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` to `deps` in your site's `package.blood`, next to `djugular.auth`.
2. Add `djugular.auth.mfa.app()` to `apps` in your settings, after `djugular.auth.app()`. It has the tables for devices, passkeys and recovery codes, their pages' plain templates, and `/static/auth/passkeys.js`.
3. Provide `djugular.auth.mfa.DefaultConfig` (or `Configured(...)`, [below](#settings)) and `djugular.auth.mfa.Enabled` in `main`, after `djugular.auth.Defaults`, and let `djugular.auth.mfa.manage()` answer `reset2fa`.
4. [Mount](views.md#mount-an-app) `djugular.auth.mfa.TwoFactor` at `/accounts/two_factor` with `djugular.auth.mfa.TwoFactorViews`, next to `djugular.auth.Accounts` at `/accounts`. Its pages mail a [security alert](auth.md#security-alerts-and-account-hooks) when somebody adds or removes a factor, so they need [a way to send mail](capillary.md#set-it-up).

```blood
pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        tls.Unaudited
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

`Enabled` takes the place of the `NoSecondStep` in [`djugular.auth.Defaults`](auth.md#set-it-up). It tells auth where the second step's pages are, and whether somebody has one, so [`second_step_required`](auth.md#ask-for-a-second-step), the login pages and [the admin](morgue.md) all ask it. The views that mount `TwoFactor` need its settings as well as auth's:

```blood
@derive(djugular.Views)
pub service Site {
    @http.mount(path: "/accounts/two_factor")
    fn two_factor(mut r: http.At<djugular.auth.mfa.TwoFactor.Http.Routes>) -> http.Response
    @http.mount(path: "/accounts")
    fn accounts(mut r: http.At<djugular.auth.Accounts.Http.Routes>) -> http.Response
}

layer Urls: Site needs { djugular.Web, djugular.auth.SignInProviders, djugular.auth.SecondStep, djugular.auth.AccountHook, djugular.auth.BearerTokens, djugular.auth.Config, djugular.auth.mfa.Config, djugular.capillary.Mailer } {
    fn two_factor(mut r: http.At<djugular.auth.mfa.TwoFactor.Http.Routes>) -> http.Response {
        provide { djugular.auth.mfa.TwoFactorViews } { djugular.auth.mfa.TwoFactor.Http.handle(mut r) }
    }
    fn accounts(mut r: http.At<djugular.auth.Accounts.Http.Routes>) -> http.Response {
        provide { djugular.auth.AccountsViews } { djugular.auth.Accounts.Http.handle(mut r) }
    }
}

@derive(djugular.Serve)
fn visitors(mut req: http.Request) -> http.Response needs { djugular.Web, djugular.auth.SignInProviders, djugular.auth.SecondStep, djugular.auth.AccountHook, djugular.auth.BearerTokens, djugular.auth.Config, djugular.auth.mfa.Config, djugular.capillary.Mailer } {
    provide { Urls, Site.Http.App } { http.App.handle(mut req) }
}
```

## Settings

`djugular.auth.mfa.DefaultConfig` has the defaults, and `djugular.auth.mfa.Configured(...)` in its place says otherwise. It takes a `djugular.auth.mfa.Options`:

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

When somebody with `user.has_second_step()` logs in with a password, [by email](auth.md#log-in-by-email) or with [another site](social.md), [`djugular.auth.begin_login`](auth.md#ask-for-a-second-step) doesn't log them in yet. The session gets a new key and waits, for up to `pending_ttl_secs`, while they're sent to `/accounts/two_factor/verify/`. Until then, `djugular.auth.user()` is `.None`. Finishing checks again that they're active and still have the same password, gives the session another new key, and notes when they took the step.

Only wrong codes count against `max_verify_attempts` and `max_daily_attempts`. A right one gives a try back, so somebody who logs in often is never locked out.

### Authenticator apps

A `TotpDevice` gives RFC 6238 codes: HMAC-SHA1, six digits, a new one every 30 seconds, and the ones either side of it accepted. Each code works once (`last_used_step`), and each user has their own short and daily limits. The device's secret is encrypted with AES-256-GCM, under a key from `secret_key` that `Settings.secret_key_fallbacks` lets you rotate. The setup page draws its QR code itself, as an SVG, without fetching anything.

### Passkeys

A `Passkey` is WebAuthn Level 2, with `ES256`, `EdDSA` or `RS256` keys. Each challenge is for one purpose and works once, and djugular checks the `origin`, the `rpIdHash`, and whether the user was present and verified. A `sign_count` that goes backwards means a cloned key. Synced passkeys, which always count `0`, still work. The pages use `/static/auth/passkeys.js`, which works under a strict [Content Security Policy](middleware.md#content-security-policy).

With `allow_passkey_login: true` (the default), `/accounts/login/` and `/admin/login/` offer passkeys in the browser's autofill (`autocomplete="username webauthn"`) and on a "Sign in with a passkey" button, and either one counts as the second step. The autofill challenge is signed rather than saved, so opening a login page writes no session, and several tabs can be open at once. People can rename a passkey (`POST /accounts/two_factor/passkey/rename/{id}/`), and `/accounts/two_factor/` shows which are synced and when each was last used.

With `signup: .Passkey` or `.PasswordAndPasskey` in auth's [account settings](auth.md#let-people-sign-up), `/accounts/signup/` can make an account with a passkey and no password (`POST /accounts/two_factor/passkey/signup/begin/`, then `/finish/`). It picks a random 16-byte WebAuthn `user_handle`, and writes nothing if the visitor gives up. `/finish/` makes the `User`, the `Passkey` and ten recovery codes together.

### Recovery codes

A `RecoveryCode` is one of ten, each 80 random bits written as `XXXX-XXXX-XXXX-XXXX` in Crockford Base32, so `O` is read as `0`, and `I` and `L` as `1`. They're kept as keyed HMAC-SHA256s, and each works once. `passkeys.js` shows the codes for a new passkey, and waits for "I have saved these codes" before moving on.

### Add and remove factors

Adding or removing a factor, or making new codes, asks people to prove who they are again, and to take their second step again if they have one. It logs out their other sessions. Removing the last confirmed device removes the recovery codes with it. Somebody with no usable password, linked site or email login can't remove their only passkey, since it's their only way in.

`djugular.auth.mfa.admins()` shows `TotpDevice` and `Passkey` in [the admin](morgue.md#whats-already-in-the-admin), read-only. To rescue somebody who's locked out, the only superuser included, run `blood run -- reset2fa <username>`, or call `djugular.auth.mfa.reset_two_factor(user)?`. It removes their factors, sessions and API tokens.

## Test it

None of these needs the network:

- `djugular.auth.mfa.totp_code_at(secret_b32, unix_secs)? -> str` gives the code an authenticator app would show at that moment.
- `djugular.auth.mfa.FakeAuthenticator.new(rp_id, origin)` is a P-256 passkey. `create(options_json)` and `get(options_json)` answer the pages, and `uv`, `origin`, `sign_count` and `counts` can be set to try what goes wrong.
- `djugular.auth.login_client(mut client, user)?` logs a test client in without a second step taken, so `second_step_required()` sends it to take one. `djugular.auth.mfa.login_2fa_client(mut client, user)?` logs it in with the step taken, just now.
