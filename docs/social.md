# Log in with another site

Some counselors would rather not remember another password. `djugular.auth.social` lets people log in with GitHub, Google, GitLab, Microsoft, Apple or any OpenID Connect provider, and link those accounts to the one they have. It's a package of its own, on top of [`djugular.auth`](auth.md).

## Set it up

1. Add `Dep { name: "djugular.auth.social", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` to `deps` in your site's `package.blood`, next to `djugular.auth`.
2. Add `djugular.auth.social.app()` to `apps` in your settings, after `djugular.auth.app()`. It has the table for linked accounts and the page that lists them.
3. Provide `djugular.auth.social.Live([...])` with your providers, then `djugular.auth.social.Enabled` and `djugular.auth.social.DefaultHook`, in `main` after `djugular.auth.Defaults`. They need an `http.Client` to talk to the providers with.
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

`Enabled` takes the place of the `NoSignInProviders` in [`djugular.auth.Defaults`](auth.md#set-it-up), and tells auth's login and signup pages which buttons to show. The views that mount `Social` need its services as well as auth's:

```blood
@derive(djugular.Views)
pub service Site {
    @http.mount(path: "/accounts/social")
    fn social(mut r: http.At<djugular.auth.social.Social.Http.Routes>) -> http.Response
    @http.mount(path: "/accounts")
    fn accounts(mut r: http.At<djugular.auth.Accounts.Http.Routes>) -> http.Response
}

layer Urls: Site needs { djugular.Web, djugular.auth.SignInProviders, djugular.auth.SecondStep, djugular.auth.AccountHook, djugular.auth.BearerTokens, djugular.auth.Config, djugular.auth.social.Providers, djugular.auth.social.Hook, djugular.capillary.Mailer } {
    fn social(mut r: http.At<djugular.auth.social.Social.Http.Routes>) -> http.Response {
        provide { djugular.auth.social.SocialViews } { djugular.auth.social.Social.Http.handle(mut r) }
    }
    fn accounts(mut r: http.At<djugular.auth.Accounts.Http.Routes>) -> http.Response {
        provide { djugular.auth.AccountsViews } { djugular.auth.Accounts.Http.handle(mut r) }
    }
}
```

Each provider takes its client secret as a [`djugular.env.Secret`](env.md#djugularenvsecret), so [Secret Guard](env.md#secret-guard) keeps it out of responses and logs:

| Provider | How it works |
|---|---|
| `Provider.github(id, secret)` | OAuth2 using numeric user IDs and primary verified emails from `/user/emails` |
| `Provider.google(id, secret)` | OpenID Connect (`https://accounts.google.com`) |
| `Provider.gitlab(id, secret)` and `gitlab_at(issuer, id, secret)` | OpenID Connect |
| `Provider.microsoft(tenant, id, secret)` | OpenID Connect with an explicit tenant (`"common"`, `"organizations"`, or a tenant ID; emails aren't treated as verified unless you opt in) |
| `Provider.apple(service_id, team_id, key_id, private_key)` | OpenID Connect with ES256 client-secret JWTs and a `POST -> 303 -> GET` `form_post` handoff so `SameSite=Lax` sessions survive |
| `Provider.oidc(name, issuer, id, secret)` | Any OpenID Connect provider with lazy `/.well-known/openid-configuration` discovery and JWKS verification (`RS256`/`RS384`/`RS512`, `PS256`, `ES256`/`ES384`, `EdDSA`) |

Give each provider `/accounts/social/{provider}/callback/` as the callback URL, such as `https://camp.example.com/accounts/social/github/callback/`. Behind a proxy, set `site_url` in your [settings](project.md#settings), so the callback URL doesn't come from whatever `Host` header a visitor sends.

| URL | What it does |
|---|---|
| `POST /accounts/social/{provider}/` | Starts logging in. The login page's buttons post here |
| `/accounts/social/{provider}/callback/` | Where the provider sends people back |
| `GET /accounts/social/` | The linked accounts (`registration/connections.html`: `accounts`, `connectable`, `has_password`, `can_disconnect`, and `password_url`) |
| `POST /accounts/social/{provider}/connect/` | Links another account to whoever's logged in |
| `POST /accounts/social/{provider}/disconnect/{id}/` | Unlinks one |

A login from another site ends like any other, with [`djugular.auth.begin_login`](auth.md#ask-for-a-second-step): somebody with a [second step](mfa.md) takes it before they're logged in.

## Who gets in

- **Somebody new gets a new account.** The first time a `(provider, issuer, uid)` logs in, djugular makes an active `User` with no usable password (`user.has_usable_password()` is `false`).
- **An address that's taken isn't linked by itself.** If another site's address already belongs to a `User`, djugular asks the person to log in the usual way first, and link the other site from `/accounts/social/`.
- **Only a verified address counts.** `User.email` and `confirmed_email` are set only from an address the provider says it checked.
- **Nobody locks themselves out.** On `/accounts/social/`, people see their linked `SocialAccount`s, and can't unlink the last way they have in until they set a password or link another site. `/accounts/password_change/` doesn't ask somebody without a password for their old one.

Logging in starts with a `POST` to `/accounts/social/{provider}/`, with a CSRF token. djugular uses PKCE (`S256`) and a `state` that works once, for ten minutes, in the session that asked, with up to five tabs at a time. It checks OpenID Connect's `nonce`, `iss`, `aud`, `azp`, `exp` and `iat`, and only sends people on to a `next` on your own site.

### Provider options

| Option | What it does |
|---|---|
| `.with_label("...")` | Button label on the login and connections pages |
| `.add_scopes([...])` / `.with_scopes([...])` | Append to or replace default scopes (OIDC always keeps `"openid"`) |
| `.allow_signup(false)` | Reject unknown accounts (existing or pre-provisioned users only) |
| `.allowed_domains(["campredwater.org"])` | Case-insensitive domain match for signup, login, and linking (needs a verified email unless `.trust_unverified_email(true)` is set) |
| `.link_verified_email(true)` | Opt-in for trusted corporate SSO issuers to link pre-provisioned users on first verified sign-in. It links an account only if its email is confirmed, or if it has never been used: no password, no second step, and no past sign-in |
| `.store_tokens(true)` | Keeps the provider's `access_token` and `refresh_token`, encrypted with AES-256-GCM under a key made from `secret_key`, for `djugular.auth.social.social_access_token(account)?` to read. Off by default. A later sign-in without a `refresh_token` keeps the stored one, and a sign-in fails rather than store tokens it couldn't encrypt |

The admin shows linked accounts once you add `djugular.auth.social.admins()` to what you [register](morgue.md#set-it-up).

## Do something when people log in

To make a profile, read what the provider says about somebody (`identity.claims`, a `std.json.Value`), copy their roles, or turn them away with `djugular.Error.PermissionDenied`, provide a `djugular.auth.social.Hook` of your own instead of `DefaultHook`. Each of its three functions runs inside `djugular.hemorm.atomic`, before the session gets its new key, so if one fails, the new `User` and `SocialAccount` aren't saved either:

```blood
pub layer CampSocialHook: djugular.auth.social.Hook needs { djugular.hemorm.Db } {
    fn on_signup(user: djugular.auth.User, _account: djugular.auth.social.SocialAccount, _identity: djugular.auth.social.SocialIdentity) fails { djugular.Error, djugular.hemorm.Error } {
        let _ = user
    }
    fn on_connect(_user: djugular.auth.User, _account: djugular.auth.social.SocialAccount, _identity: djugular.auth.social.SocialIdentity) fails { djugular.Error, djugular.hemorm.Error } {}
    fn on_login(_user: djugular.auth.User, _account: djugular.auth.social.SocialAccount, _identity: djugular.auth.social.SocialIdentity) fails { djugular.Error, djugular.hemorm.Error } {}
}
```

## Test it

In a test, provide `djugular.auth.social.Fake(providers, exchanges)` instead of `Live`. Everything else runs as it does for real, from the pages, CSRF, `state` and PKCE to the provider options, account matching, lockouts and your `Hook`, without the network. Each `FakeExchange` is what one provider answers for one code:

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
