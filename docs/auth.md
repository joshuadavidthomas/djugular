# Users, sessions and permissions

> [!WARNING]
> Users, sessions, permissions and messages work. Resetting a forgotten password isn't built, because it needs [mail](email.md), and neither are [logging in with another site](#log-in-with-another-site), [confirming an address](#confirm-an-email-address) and [a second step](#ask-for-a-second-step).

> [!CAUTION]
> Passwords are hashed with Blood's Argon2, and sessions are signed with its other cryptography. Blood says nobody has audited either, and not to use them in production. Don't ask real people for a password yet. Nothing slows down somebody who keeps guessing either.

## Set it up

1. Add `djugular.auth.app()` to `apps` in your settings. It has the tables for users, groups, permissions and sessions.
2. Run `blood run -- migrate`, then `blood run -- createsuperuser`.
3. [Mount](views.md#mount-an-app) `djugular.auth.Accounts` at `/accounts`, for [the login pages](#login-pages).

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
| `registration/login.html` | `form`, `next` |
| `registration/logged_out.html` | |
| `registration/password_change_form.html` | `form` |
| `registration/password_change_done.html` | |
| `registration/password_reset_form.html` | `form` |
| `registration/password_reset_done.html` | |
| `registration/password_reset_confirm.html` | `form`, or no `form` if the link is no good |
| `registration/password_reset_complete.html` | |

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

The login page links to `/accounts/password_reset/`, which asks for an address and sends a link to it. The pages come with `djugular.auth.Accounts`. They send mail, so a site that has them needs [a way to send it](email.md#say-how-to-send-it), or it doesn't compile. [The tutorial](tutorial.md#put-it-together) has all of it: `djugular.mail.Mailer` in the `needs` of `Urls` and `visitors`, and a `Sender` in `main`.

- **A link works once,** for three days, or `password_reset_timeout`. It also stops working if the person logs in or changes their password.
- **A stranger can't use it to find out who has an account.** The page says the same thing either way, and takes as long.
- **If several people share an address,** each gets a link of their own.
- **The link goes to the name the visitor used,** so list only your own in `allowed_hosts`.

To write the mail yourself, add these templates. They get `user`, `host` and `link`:

| Template | |
|---|---|
| `registration/password_reset_subject.txt` | One line |
| `registration/password_reset_email.txt` | The text |
| `registration/password_reset_email.html` | The same as HTML, if you want any |

## Log in with another site

List the sites in your settings, and the login page gets a button for each:

```blood
fn with_github() -> djugular.Settings needs { djugular.Host } fails { djugular.Error } {
    djugular.Settings {
        login_with: [djugular.auth.github(djugular.env("GITHUB_ID")?, djugular.env("GITHUB_SECRET")?)]
        ..settings()
    }
}
```

There's `github`, `google`, `gitlab`, `apple` and `microsoft`, and `openid(name, url, id, secret)` for any other that speaks OpenID Connect. Give the site this address to send people back to: `/accounts/github/callback/`.

A newcomer gets an account. Somebody whose address already has one has to log in the old way first and connect the two from their account page. Otherwise, anybody who could claim that address on another site could take the account.

## Confirm an email address

Anybody can type anybody's address. To find out whether it's theirs, send them a link when they sign up:

```blood
fn sign_up(data: SignUpForm) -> http.Response needs { djugular.Web, djugular.mail.Mailer } fails { djugular.Error, hemorm.Error } {
    let user = djugular.auth.create_user(data.email, data.email, data.password)?
    djugular.auth.send_confirmation(user)?
    djugular.messages.info("Check your mail. Do it before dark.")?
    djugular.redirect("/")
}
```

The link opens a page of `djugular.auth.Accounts` with a button to press, because some mail programs open every link before you do. It works for three days, and only for the address it was sent to. `user.has_confirmed_email()` says whether they pressed it. If somebody's address changes, they have to confirm the new one.

Set `confirm_email: true`, and nobody can log in before they've confirmed. Somebody who tries gets a new link, if the password is right. `createsuperuser` counts the address you give it as confirmed.

The page is `registration/confirm_email.html`, and the mail is `confirm_email_subject.txt` and `confirm_email.txt` in the same folder.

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
