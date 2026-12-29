# Log in with another site

`djugular.auth.social` lets people log in with GitHub, Google, GitLab, Microsoft, Apple, or any OpenID Connect provider, and link those accounts to the one they have. It's a package of its own, on top of [`djugular.auth`](auth.md).

## Set it up

1. Add `Dep { name: "djugular.auth.social", caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio] }` to `deps` in your site's `package.blood`, next to `djugular.auth`.
2. Add `djugular.auth.social.app()` to `apps` in your settings, after `djugular.auth.app()`. It has the table for linked accounts and the page that lists them.
3. Provide `djugular.auth.social.Live([...])` with your providers, `djugular.auth.social.Enabled` and `djugular.auth.social.DefaultHook` in `main`, beside `djugular.auth.Defaults`, and an `http.Client` for them to talk to the providers with.
4. [Mount](views.md#mount-an-app) `djugular.auth.social.Social` at `/accounts/social` with `djugular.auth.social.SocialViews`, next to `djugular.auth.Accounts` at `/accounts`.

```blood
fn camp_providers(github_id: str, github_secret: djugular.env.Secret, sso_id: str, sso_secret: djugular.env.Secret) -> Vec<djugular.auth.social.Provider> {
    [
        djugular.auth.social.Provider.github(github_id, github_secret)
            .with_label("Continue with GitHub")
        djugular.auth.social.Provider.oidc("headquarters", "https://sso.campredwater.org", sso_id, sso_secret)
            .with_label("Camp HQ")
            .allowed_domains(["campredwater.org"])
    ]
}
```

`Enabled` goes on top of `djugular.auth.Defaults`' `NoSignInProviders` in the same `provide`, and tells auth's login and signup pages which buttons to show. The views that mount `Social` need its services too:

```blood
@derive(djugular.Views)
pub service Site {
    @http.mount(path: "/accounts/social")
    fn social(mut r: http.At<djugular.auth.social.Social.Routes>) -> http.Response
    @http.mount(path: "/accounts")
    fn accounts(mut r: http.At<djugular.auth.Accounts.Routes>) -> http.Response
}

layer Urls: Site needs { djugular.Web, djugular.auth.SignInProviders, djugular.auth.SecondStep, djugular.auth.AccountHook, djugular.auth.BearerTokens, djugular.auth.Config, djugular.auth.social.Providers, djugular.auth.social.Hook, djugular.capillary.Mailer } {
    fn social(mut r: http.At<djugular.auth.social.Social.Routes>) -> http.Response {
        provide { djugular.auth.social.SocialViews } { djugular.auth.social.Social.handle(mut r) }
    }
    fn accounts(mut r: http.At<djugular.auth.Accounts.Routes>) -> http.Response {
        provide { djugular.auth.AccountsViews } { djugular.auth.Accounts.handle(mut r) }
    }
}
```

The built-in presets all take a [`djugular.env.Secret`](env.md#djugularsecret), so Secret Guard keeps client secrets out of responses and logs:

| Preset | Protocol and notes |
|---|---|
| `Provider.github(id, secret)` | OAuth2 using numeric user IDs and primary verified emails from `/user/emails` |
| `Provider.google(id, secret)` | OpenID Connect (`https://accounts.google.com`) |
| `Provider.gitlab(id, secret)` and `gitlab_at(issuer, id, secret)` | OpenID Connect |
| `Provider.microsoft(tenant, id, secret)` | OpenID Connect with an explicit tenant (`"common"`, `"organizations"`, or a tenant ID; emails aren't treated as verified unless you opt in) |
| `Provider.apple(service_id, team_id, key_id, private_key)` | OpenID Connect with ES256 client-secret JWTs and a `POST -> 303 -> GET` `form_post` handoff so `SameSite=Lax` sessions survive |
| `Provider.oidc(name, issuer, id, secret)` | Any OpenID Connect provider with lazy `/.well-known/openid-configuration` discovery and JWKS verification (`RS256`/`RS384`/`RS512`, `PS256`, `ES256`/`ES384`, `EdDSA`) |

Register `/accounts/social/{provider}/callback/` as the callback URL with your provider (for example, `https://camp.example.com/accounts/social/github/callback/`). Set `site_url` when running behind a proxy so callback URLs never trust an arbitrary `Host` header.

| URL | What it does |
|---|---|
| `POST /accounts/social/{provider}/` | Starts logging in. The login page's buttons post here |
| `/accounts/social/{provider}/callback/` | Where the provider sends people back |
| `GET /accounts/social/` | The linked accounts (`registration/connections.html`: `accounts`, `connectable`, `has_password`, `can_disconnect`, and `password_url`) |
| `POST /accounts/social/{provider}/connect/` | Links another account to whoever's logged in |
| `POST /accounts/social/{provider}/disconnect/{id}/` | Unlinks one |

A login from another site ends like any other, with [`djugular.auth.begin_login`](auth.md#login-pages): somebody with a [second step](mfa.md) takes it before they're logged in.

## Policy and account matching

Every provider starts fail-closed. A new `(provider, issuer, provider_uid)` creates an active `User` with an unusable password (`!user.has_usable_password()`). If the email already belongs to an existing `User`, djugular refuses to auto-link and asks the user to sign in the old way first and connect the provider on `/accounts/social/`. Unverified emails never claim an account: `User.email` and `confirmed_email` are only set from a provider-verified address.

On `/accounts/social/`, users see their linked `SocialAccount` rows and cannot disconnect their last remaining login method until they set a password (on `/accounts/password_change/`, which skips the old-password prompt for passwordless accounts) or connect another provider. Login starts with a CSRF-protected `POST /accounts/social/{provider}/` using PKCE (`S256`), a single-use session-bound `state` (10-minute TTL, up to 5 open tabs, consumed before exchanging the code), OIDC `nonce`, `iss`/`aud`/`azp`/`exp`/`iat` checks, and local-only `next` validation.

Per-provider builder options:

| Option | What it does |
|---|---|
| `.with_label("...")` | Button label on the login and connections pages |
| `.add_scopes([...])` / `.with_scopes([...])` | Append to or replace default scopes (OIDC always keeps `"openid"`) |
| `.allow_signup(false)` | Reject unknown accounts (existing or pre-provisioned users only) |
| `.allowed_domains(["campredwater.org"])` | Case-insensitive domain match for signup, login, and linking (needs a verified email unless `.trust_unverified_email(true)` is set) |
| `.link_verified_email(true)` | Opt-in for trusted corporate SSO issuers to link pre-provisioned users on first verified sign-in. It links an account only if its email is confirmed, or if it has never been used: no password, no second step, and no past sign-in |
| `.store_tokens(true)` | Off by default; encrypts `access_token` and `refresh_token` at rest with AES-256-GCM (HKDF-SHA256 from `secret_key`, versioned, AAD bound to `provider + issuer + uid`), decrypted via `djugular.auth.social.social_access_token(account)?`. A later sign-in that comes back without a `refresh_token` keeps the stored one, and a sign-in fails rather than storing tokens it couldn't encrypt |

The admin shows linked accounts once you add `djugular.auth.social.admins()` to what you [register](morgue.md#set-it-up).

## Provision profiles and enforce custom rules

Provide your own `djugular.auth.social.Hook` layer instead of `DefaultHook` to create app profiles, read provider claims (`identity.claims: std.json.Value`), sync roles, or reject sign-ins with `djugular.Error.PermissionDenied`. All three hooks run inside `djugular.hemorm.atomic` before the session is rotated, so a failure rolls back the `User` and `SocialAccount`:

```blood
pub layer CampSocialHook: djugular.auth.social.Hook needs { djugular.hemorm.Db } {
    fn on_signup(user: djugular.auth.User, _account: djugular.auth.social.SocialAccount, _identity: djugular.auth.social.SocialIdentity) fails { djugular.Error, djugular.hemorm.Error } {
        let _ = user
    }
    fn on_connect(_user: djugular.auth.User, _account: djugular.auth.social.SocialAccount, _identity: djugular.auth.social.SocialIdentity) fails { djugular.Error, djugular.hemorm.Error } {}
    fn on_login(_user: djugular.auth.User, _account: djugular.auth.social.SocialAccount, _identity: djugular.auth.social.SocialIdentity) fails { djugular.Error, djugular.hemorm.Error } {}
}
```

## Test social login offline

Swap `Live` for `djugular.auth.social.Fake(providers, exchanges)` in tests to run the full HTTP routes, CSRF, state, single-use authorization codes, PKCE `S256` verification, domain and signup policies, account matching, lockout guard, and `Hook` without network access:

```blood
fn fake_github() -> djugular.auth.social.FakeExchange {
    djugular.auth.social.FakeExchange {
        provider: "github"
        code: "gh-code-1"
        identity: djugular.auth.social.SocialIdentity {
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
