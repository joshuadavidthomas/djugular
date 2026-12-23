# Users, sessions and permissions

> [!WARNING]
> This describes users and sessions as they should be. None of it is built yet.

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
fn my_drafts() -> Vec<Post> needs { djugular.Web } fails { djugular.Error, hemorm.Error } {
    let user = djugular.auth.login_required()?
    Post.objects().filter { p => p.author.eq(user.key()) }.all()?
}
```

In a template, `user` is always there:

```html
{% if user.is_authenticated %}Hello, {{ user.username }}{% else %}<a href="{% url "accounts:login" %}">Log in</a>{% endif %}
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

## Make a user

`blood run -- createsuperuser` makes the first one. In code:

```blood
fn register(data: LoginForm) -> djugular.auth.User needs { djugular.Web, std.sys.Random } fails { hemorm.Error } {
    let user = djugular.auth.create_user(data.username, "ada@example.com", data.password)?
    user.first_name = "Ada"
    user.save()?
    user
}
```

`password` holds a hash, never the password. Change it with `user.set_password("..")`, then save.

## Keep more about a user

`djugular.auth.User` is the same for every project. Put anything else in a model of your own:

```blood
@derive(hemorm.Model)
pub struct Profile {
    id: i64 = 0
    @hemorm.Model(on_delete: .Cascade, unique: true) user: hemorm.ForeignKey<djugular.auth.User>
    bio: str = ""
}
```

## Permissions

Every model has four, made by `migrate`: `blog.view_post`, `blog.add_post`, `blog.change_post` and `blog.delete_post`. Give them to a user or a group in the admin. A superuser has them all.

```blood
fn publish(post: Post) needs { djugular.Web } fails { djugular.Error, hemorm.Error } {
    let _ = djugular.auth.permission_required("blog.change_post")?
    let _ = Post.objects().filter { p => p.id.eq(post.id) }.update { p => [p.status.set(.Published)] }?
}
```

Without the permission it's a 403. To ask instead of insist, use `user.has_perm("blog.change_post")?`.

## Sessions

A session keeps text for one visitor between requests:

```blood
fn add_to_cart(item: str) needs { djugular.Web } fails { hemorm.Error } {
    let cart = djugular.session.get("cart")? ?? ""
    djugular.session.set("cart", "$cart,$item")?
}
```

`djugular.session.delete("cart")?` forgets one thing, and `flush()?` forgets everything. Sessions are kept in the database, and last two weeks unless you change `session_cookie_age`. `blood run -- clearsessions` removes the old ones.

## Messages

A message is shown once, on the next page the visitor sees:

```blood
fn saved() -> http.Response needs { djugular.Web } fails { hemorm.Error } {
    djugular.messages.success("Your post is saved.")?
    djugular.redirect("/")
}
```

There's `info`, `success`, `warning` and `error`. Show them in your base template:

```html
{% for message in messages %}<p class="{{ message.tags }}">{{ message }}</p>{% endfor %}
```
