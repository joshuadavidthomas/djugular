# Users, sessions and permissions

> [!WARNING]
> [A second step](#ask-for-a-second-step) isn't built yet. Everything else on this page is.

> [!CAUTION]
> Passwords are hashed with Blood's Argon2, and sessions are signed with its other cryptography. Blood says nobody has audited either, and not to use them in production. Don't ask real people for a password yet. Nothing slows down somebody who keeps guessing either.

## Set it up

1. Add `djugular.auth.app()` to `apps` in your settings. It has the tables for users, groups, permissions and sessions.
2. Run `blood run -- migrate`, then `blood run -- createsuperuser`.
3. [Mount](views.md#mount-an-app) `djugular.auth.Accounts` at `/accounts`, for [the login pages](#login-pages). They send mail, so [set that up](capillary.md#set-it-up) too.

## Who is asking

```blood
fn greeting() -> str needs { djugular.Web } fails { hemorm.Error } {
    match djugular.auth.user()? {
        .Some(user) => "Hello, ${user.username}"
        .None => "Hello, stranger"
    }
}
```

To insist on somebody, use `login_required`. A stranger is sent to log in, and brought back afterwards:

```blood
fn my_reports() -> Vec<Incident> needs { djugular.Web } fails { djugular.Error, hemorm.Error } {
    let user = djugular.auth.login_required()?
    Incident.objects().filter { i => i.reporter.eq(user.key()) }.all()?
}
```

In a template, `user` is always there:

```html
{% if user.is_authenticated %}Hello, {{ user.username }}{% else %}<a href="{{ url("accounts:login") }}">Log in</a>{% endif %}
```

## Login pages

Mount `djugular.auth.Accounts` at `/accounts`, as [the tutorial](tutorial.md#put-it-together) does, and you have pages to log in, log out, change a password and [reset a forgotten one](#forgotten-passwords). They're plain until you add your own, under the names Django uses:

| Template | Gets |
|---|---|
| `registration/login.html` | `form`, `next`, `can_reset`, and `providers`: configured social providers (`name`, `label`, `start_url`) |
| `registration/connections.html` | `accounts`, `connectable`, `has_password`, and `can_disconnect` |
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

After logging in, people go back to the page that sent them, or to `login_redirect_url`. If you mount the pages somewhere else, set `login_url` too.

To write your own, there are three functions:

```blood
fn log_in(data: LoginForm) -> bool needs { djugular.Web } fails { hemorm.Error } {
    match djugular.auth.authenticate(data.username, data.password)? {
        .Some(user) => { djugular.auth.login(user)?; true }
        .None => false
    }
}

fn log_out() needs { djugular.Web } fails { hemorm.Error } {
    djugular.auth.logout()?
}
```

`login` gives the session a new key, and `logout` throws the session away. When somebody changes their password, every other place they were logged in is logged out.

## Forgotten passwords

The login page links to `/accounts/password_reset/`, which asks for an address and sends a link to it. The page comes with `djugular.auth.Accounts`, which needs [a way to send mail](capillary.md#set-it-up), or it doesn't compile. [The tutorial](tutorial.md#put-it-together) shows where that goes.

- **A link works once,** for an hour, or `password_reset_timeout`. Opening it doesn't use it up, but choosing a password does. It also stops working if the person logs in, or changes their password or address.
- **A new password logs them out everywhere,** and they log in with it.
- **A stranger can't use the page to find out who has an account.** It only makes a note of the address and says the same thing to everybody. `runserver` looks for the account afterwards.
- **The link goes to the address on the account,** not the one that was typed. Capitals don't matter.
- **If several people share an address,** each gets a link of their own, with their username in it.
- **Some people don't get one:** those with `is_active` off, and those who log in with another site and have no password.
- **An address gets one letter a minute, and five an hour,** so nobody can use the page to fill somebody's inbox.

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
fn camp_providers(github_id: str, github_secret: djugular.Secret, sso_id: str, sso_secret: djugular.Secret) -> Vec<djugular.auth.Provider> {
    [
        djugular.auth.Provider.github(github_id, github_secret)
            .with_label("Continue with GitHub")
        djugular.auth.Provider.oidc("headquarters", "https://sso.campredwater.org", sso_id, sso_secret)
            .with_label("Camp HQ")
            .allowed_domains(["campredwater.org"])
    ]
}
```

Built-in presets (all taking a [`djugular.Secret`](env.md#typed-secrets) so the Secret Guard keeps client secrets out of responses and logs):

- `Provider.github(id, secret)` — OAuth2 using numeric user IDs and primary verified emails from `/user/emails`
- `Provider.google(id, secret)` — OpenID Connect (`https://accounts.google.com`)
- `Provider.gitlab(id, secret)` and `Provider.gitlab_at(issuer, id, secret)` — OpenID Connect
- `Provider.microsoft(tenant, id, secret)` — OpenID Connect with an explicit tenant (`"common"`, `"organizations"`, or a tenant ID; emails aren't trusted as verified unless you opt in)
- `Provider.apple(service_id, team_id, key_id, private_key)` — OpenID Connect with ES256 client-secret JWTs and a `POST → 303 → GET` `form_post` handoff so `SameSite=Lax` sessions still work
- `Provider.oidc(name, issuer, id, secret)` — any OpenID Connect provider with lazy `/.well-known/openid-configuration` discovery and JWKS signature verification (`RS256`/`RS384`/`RS512`, `PS256`, `ES256`/`ES384`, `EdDSA`)

Register this callback URL with the provider: `/accounts/social/{provider}/callback/` (for example, `https://camp.example.com/accounts/social/github/callback/`). Set `site_url` in your settings when running behind a proxy so callback URLs never trust an arbitrary `Host` header.

### Policy and account matching

Every provider starts fail-closed:

- **No silent account takeover:** a brand-new `(provider, issuer, provider_uid)` creates an active `User` with an unusable password (`!user.has_usable_password()`). If the email already belongs to an existing `User`, djugular refuses to auto-link and tells verified callers to log in the old way first and connect the provider from `/accounts/connections/`.
- **Unverified emails never claim an account:** `User.email` and `confirmed_email` are only populated from a provider-verified email.
- **No self-lockout:** `/accounts/connections/` lists linked `SocialAccount` rows and refuses disconnecting the user's last remaining configured login method until they set a password (on `/accounts/password_change/`, which skips the old-password prompt for passwordless accounts) or link another configured provider.
- **Protocol checks:** initiation is a CSRF-protected `POST /accounts/social/{provider}/` with PKCE (`S256`), single-use session-bound `state` (10-minute TTL, up to 5 open tabs, consumed before exchanging the code), OIDC `nonce`, `iss`/`aud`/`azp`/`exp`/`iat` checks, and local-only `next` validation.

Per-provider builder options:

- `.with_label("...")` — button label shown on the login and connections pages
- `.add_scopes([...])` / `.with_scopes([...])` — append to or replace default scopes (OIDC always retains `"openid"`)
- `.allow_signup(false)` — reject unknown accounts (existing or pre-provisioned users only)
- `.allowed_domains(["campredwater.org"])` — exact case-insensitive domain match applied to signup, login, and linking (requires verified email unless `.trust_unverified_email(true)` is also set)
- `.link_verified_email(true)` — explicit opt-in for trusted corporate SSO issuers to link pre-provisioned users on first verified sign-in
- `.store_tokens(true)` — off by default; encrypts `access_token` / `refresh_token` at rest with AES-256-GCM (HKDF-SHA256 from `secret_key`, versioned, AAD bound to `provider + issuer + uid`), decrypted explicitly via `djugular.auth.social_access_token(account)? -> Option<djugular.Secret>`

### Provision profiles and enforce custom rules

Provide a `djugular.auth.SocialHook` layer to create app profiles, read provider claims (`identity.claims: std.json.Value`), sync roles, or reject sign-ins with `djugular.Error.PermissionDenied`. All three hooks run inside `hemorm.atomic` before the session is rotated—a failure rolls back the `User` and `SocialAccount`:

```blood
pub layer CampSocialHook: djugular.auth.SocialHook needs { hemorm.Db } {
    fn on_signup(user: djugular.auth.User, _account: djugular.auth.SocialAccount, _identity: djugular.auth.SocialIdentity) fails { djugular.Error, hemorm.Error } {
        let _ = user
    }
    fn on_connect(_user: djugular.auth.User, _account: djugular.auth.SocialAccount, _identity: djugular.auth.SocialIdentity) fails { djugular.Error, hemorm.Error } {}
    fn on_login(_user: djugular.auth.User, _account: djugular.auth.SocialAccount, _identity: djugular.auth.SocialIdentity) fails { djugular.Error, hemorm.Error } {}
}
```

### Test social login offline

Swap `SocialProviders` for `djugular.auth.FakeSocial(providers, exchanges)` in tests to run the full HTTP routes, CSRF, state, single-use authorization codes, PKCE `S256` verification, domain/signup policies, account matching, lockout guard, and `SocialHook` without network access:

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
fn sign_up(data: SignUpForm) -> http.Response needs { djugular.Web, djugular.capillary.Mailer } fails { djugular.Error, hemorm.Error } {
    let user = djugular.auth.create_user(data.email, data.email, data.password)?
    djugular.auth.send_confirmation(user)?
    djugular.messages.info("Check your mail. Do it before dark.")?
    djugular.redirect("/")
}
```

The link opens a page of `djugular.auth.Accounts` with a button to press, because some mail programs open every link before you do. It works for three days. `user.has_confirmed_email()` says whether they pressed the button. Resetting a password with a link confirms the address too.

When somebody moves, call `change_email`:

```blood
fn new_address(address: str) needs { djugular.Web, djugular.capillary.Mailer } fails { djugular.Error, hemorm.Error } {
    let user = djugular.auth.login_required()?
    djugular.auth.change_email(user, address)?
}
```

It sends a link to the new address, and keeps the old one until they press the button. A typo doesn't lock them out. The old address is told about it, in case it wasn't them. If you change `user.email` yourself, the new one isn't confirmed.

To insist on it, set `confirm_email: true` in your settings. Then:

- **`authenticate` gives nothing for somebody who hasn't confirmed,** as if they were inactive. If they had the right password, the login page sends them a new link and says so.
- **It counts for people who have an account already.** They're logged out, and get a link when they log in again. Somebody without an address can't get one, so give them one first.
- **Superusers can always log in,** so you can't lock yourself out.

An address gets as many of these as it gets [password links](#forgotten-passwords): one a minute, and five an hour.

The mails are `email/confirm_email` and `email/email_changed`, each with a `.txt`, an `.html` if you want one, and a `_subject.txt`. They get `user`, and the first one gets `link`. The second goes to the old address and gets `address`, the new one.

## Ask for a second step

People can add an authenticator app or a passkey from their account page, and get ten recovery codes to print. To insist on it, for one view:

```blood
fn personnel_files() -> djugular.auth.User needs { djugular.Web } fails { djugular.Error, hemorm.Error } {
    djugular.auth.second_step_required()?
}
```

Somebody who hasn't set one up is asked to. Set `admin_second_step: true` to ask it of everyone who opens the admin.

## Make a user

`blood run -- createsuperuser` makes the first one. In code:

```blood
fn register(data: LoginForm) -> djugular.auth.User needs { djugular.Web } fails { hemorm.Error } {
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
@derive(hemorm.Model)
pub struct Counselor {
    id: i64 = 0
    @hemorm.Model(on_delete: .Cascade, unique: true) user: hemorm.ForeignKey<djugular.auth.User>
    cabin: str = ""
    last_seen: Option<std.time.Timestamp> = .None
}
```

## Permissions

Every model has four, which `migrate` makes: `camp.view_incident`, `camp.add_incident`, `camp.change_incident` and `camp.delete_incident`. Give them to a user or a group in the admin. A superuser has them all.

```blood
fn explain(incident: Incident) needs { djugular.Web } fails { djugular.Error, hemorm.Error } {
    let _ = djugular.auth.permission_required("camp.change_incident")?
    let _ = Incident.objects().filter { i => i.id.eq(incident.id) }.update { i => [i.status.set(.Explained)] }?
}
```

Without the permission it's a 403. To ask instead of insist, use `user.has_perm("camp.change_incident")?`.

## Sessions

A session keeps text for one visitor between requests:

```blood
fn pack(item: str) needs { djugular.Web } fails { hemorm.Error } {
    let bag = djugular.session.get("bag")? ?? ""
    djugular.session.set("bag", "$bag,$item")?
}
```

`djugular.session.delete("bag")?` forgets one thing, and `flush()?` forgets everything. A session is saved once, when the page is done, and not if the page failed with a 500. Sessions are kept in the database, and last two weeks unless you change `session_cookie_age`. A visitor whose session is never used doesn't have one, or a cookie. `blood run -- clearsessions` removes the old ones.

## Messages

A message is shown once, on the next page the visitor sees:

```blood
fn saved() -> http.Response needs { djugular.Web } fails { hemorm.Error } {
    djugular.messages.success("Your report is filed. Lock your cabin door.")?
    djugular.redirect("/")
}
```

There's `info`, `success`, `warning` and `error`. Show them in your base template:

```html
{% for message in messages %}<p class="{{ message.tags }}">{{ message }}</p>{% endfor %}
```
