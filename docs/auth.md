# Users, sessions and permissions

> [!WARNING]
> Users, sessions and permissions aren't built yet. This page describes the plan.

> [!CAUTION]
> Password hashing will use Blood's Argon2, and signing will use its other cryptography. Blood says neither has been audited and not to use them in production.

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

[Mount](views.md#mount-an-app) `djugular.auth.Accounts` at `/accounts`, as [the tutorial](tutorial.md#put-it-together) does, and you have pages to log in, log out, change a password and reset a forgotten one. They use the same template names as Django, such as `registration/login.html`, so add yours to change how they look.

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

`login` gives the session a new key, and `logout` throws the session away.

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

Set `confirm_email: true`, and people who sign up can't log in until they open the link they're sent. It works for three days, and only once. Without it, treat `user.email` as something a stranger typed.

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
fn register(data: LoginForm) -> djugular.auth.User needs { djugular.Web, std.sys.Random } fails { hemorm.Error } {
    let user = djugular.auth.create_user(data.username, "robin@example.com", data.password)?
    user.first_name = "Robin"
    user.save()?
    user
}
```

`password` holds a hash, never the password. Change it with `user.set_password("..")`, then save.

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

Every model has four, made by `migrate`: `camp.view_incident`, `camp.add_incident`, `camp.change_incident` and `camp.delete_incident`. Give them to a user or a group in the admin. A superuser has them all.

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

`djugular.session.delete("bag")?` forgets one thing, and `flush()?` forgets everything. Sessions are kept in the database, and last two weeks unless you change `session_cookie_age`. `blood run -- clearsessions` removes the old ones.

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
