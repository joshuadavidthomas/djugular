# Tutorial: a blog

> [!WARNING]
> This describes djugular as it should be. None of it is built yet.

You'll build a blog where people log in, write posts and edit their own. It uses most of djugular, and each step links to the page with the details.

It assumes you've written a little Blood. If you haven't, `blood guide language` is a good start.

## Start a project

```sh
blood new blog
cd blog
```

Then add djugular to `package.blood`. There's nothing to add yet, so this step gets written when there is.

A djugular project is an ordinary Blood program. Here is where things will go:

```text
blog/
  package.blood
  main.blood            settings, URLs and main
  models.blood
  views.blood
  forms.blood
  admin.blood
  migrations/
  templates/
```

## Write a model

In `models.blood`:

```blood
namespace blog

@derive(Eq, Show, hemorm.Choices)
pub enum Status { Draft, Published }

@derive(hemorm.Model)
@hemorm.Model(ordering: "-created_at", display: "title")
pub struct Post {
    id: i64 = 0
    @hemorm.Model(max_length: 200) title: str
    body: str
    status: Status = .Draft
    @hemorm.Model(auto_now_add: true) created_at: Option<std.time.Timestamp> = .None
    @hemorm.Model(on_delete: .Cascade) author: hemorm.ForeignKey<djugular.auth.User>
}

pub fn Post.published() -> hemorm.QuerySet<Post, Post.Fields> {
    Post.objects().filter { p => p.status.eq(.Published) }
}
```

`Post.published()` is an ordinary function. It does the job of a custom manager in Django. More in [models and queries](hemorm.md).

## Add it to the admin

In `admin.blood`:

```blood
namespace blog

pub fn post_admin() -> djugular.admin.ModelAdmin {
    let p = Post.fields()
    djugular.admin.ModelAdmin {
        model: Post.model()
        list_display: [p.title.name(), p.author.name(), p.status.name()]
        list_filter: [p.status.name()]
        search_fields: [p.title.name(), p.body.name()]
        actions: [djugular.admin.action("Publish", [p.status.set(.Published)])]
    }
}
```

`p.title.name()` is just `"title"`, except that a typo doesn't compile. More in [the admin](admin.md).

## Describe the form

In `forms.blood`:

```blood
namespace blog

@derive(forms.Form)
pub struct PostForm {
    title: str
    @forms.Form(widget: .Textarea) body: str
    status: Status
}
```

These are the fields a person may change. `author` isn't one, so nobody can post as somebody else. More in [forms](forms.md).

## Write the views

In `views.blood`, start with the URLs:

```blood
namespace blog

@derive(djugular.Views)
pub service Blog {
    @http.get(path: "/")
    fn index() -> http.Response fails { djugular.Error, hemorm.Error }

    @http.get(path: "/posts/{id}/")
    fn detail(id: i64) -> http.Response fails { djugular.Error, hemorm.Error }

    @http.get(path: "/posts/new/")
    fn new() -> http.Response fails { djugular.Error, hemorm.Error }
    @http.post(path: "/posts/new/")
    fn create() -> http.Response fails { djugular.Error, hemorm.Error }

    @http.get(path: "/posts/{id}/edit/")
    fn edit(id: i64) -> http.Response fails { djugular.Error, hemorm.Error }
    @http.post(path: "/posts/{id}/edit/")
    fn update(id: i64) -> http.Response fails { djugular.Error, hemorm.Error }
}
```

Then what each template gets:

```blood
@derive(templatelet.Context)
struct IndexPage { posts: djugular.Page<Post> }

@derive(templatelet.Context)
struct DetailPage { post: Post }

@derive(templatelet.Context)
struct FormPage { form: forms.Bound<PostForm> }
```

And the views:

```blood
pub layer BlogViews: Blog needs { djugular.Web } {
    fn index() -> http.Response fails { djugular.Error, hemorm.Error } {
        let posts = djugular.paginate(Post.published().select_related { p => p.author }, 10)?
        djugular.render("blog/index.html", IndexPage { posts })?
    }

    fn detail(id: i64) -> http.Response fails { djugular.Error, hemorm.Error } {
        let post = djugular.get_object_or_404(
            Post.published().filter { p => p.id.eq(id) }.select_related { p => p.author },
        )?
        djugular.render("blog/detail.html", DetailPage { post })?
    }

    fn new() -> http.Response fails { djugular.Error, hemorm.Error } {
        let _ = djugular.auth.login_required()?
        djugular.render("blog/form.html", FormPage { form: PostForm.blank().model(Post.model()) })?
    }

    fn create() -> http.Response fails { djugular.Error, hemorm.Error } {
        let user = djugular.auth.login_required()?
        let form = PostForm.bind(djugular.Request.post()).model(Post.model())
        match form.clean() {
            .Some(data) => {
                let post = Post.objects().create(Post {
                    title: data.title
                    body: data.body
                    status: data.status
                    author: user.key()
                })?
                djugular.messages.success("Your post is saved.")?
                djugular.redirect(Blog.Url {}.edit(post.id))
            }
            .None => djugular.render("blog/form.html", FormPage { form })?
        }
    }

    fn edit(id: i64) -> http.Response fails { djugular.Error, hemorm.Error } {
        let post = own_post(id)?
        let form = PostForm.initial(PostForm { title: post.title, body: post.body, status: post.status })
        djugular.render("blog/form.html", FormPage { form: form.model(Post.model()) })?
    }

    fn update(id: i64) -> http.Response fails { djugular.Error, hemorm.Error } {
        let post = own_post(id)?
        let form = PostForm.bind(djugular.Request.post()).model(Post.model())
        match form.clean() {
            .Some(data) => {
                post.title = data.title
                post.body = data.body
                post.status = data.status
                post.save()?
                djugular.messages.success("Your changes are saved.")?
                djugular.redirect(Blog.Url {}.edit(post.id))
            }
            .None => djugular.render("blog/form.html", FormPage { form })?
        }
    }
}

/// The post, if it's the logged-in person's own. Anyone else gets a 404.
fn own_post(id: i64) -> Post needs { djugular.Web } fails { djugular.Error, hemorm.Error } {
    let user = djugular.auth.login_required()?
    djugular.get_object_or_404(Post.objects().filter { p => p.id.eq(id).and(p.author.eq(user.key())) })?
}
```

Two things to notice:

- **A bad form isn't an error.** `clean` gives you the data or nothing. When it's nothing, the form remembers what was typed and what was wrong, so you render it again.
- **`own_post` is an ordinary function.** It can log somebody in or answer 404, because `?` passes that on to the view, and the view passes it on to djugular.

More in [views](views.md).

## Write the templates

`templates/blog/form.html` serves both forms:

```html
{% extends "base.html" %}

{% block content %}
  <form method="post">
    {% csrf_token %}
    {{ form }}
    <button>Save</button>
  </form>
{% endblock %}
```

`templates/blog/index.html` lists the posts:

```html
{% extends "base.html" %}

{% block content %}
  {% for post in posts %}
    <h2><a href="{% url "blog:detail" post.id %}">{{ post.title }}</a></h2>
    <p>by {{ post.author.username }}</p>
  {% empty %}
    <p>Nothing yet.</p>
  {% endfor %}

  {% if posts.has_next %}<a href="?page={{ posts.next_page_number }}">Older posts</a>{% endif %}
{% endblock %}
```

`base.html` can use `user` and `messages`, which every template gets. More in [templates](templatelet.md).

## Put it together

In `main.blood`, list the apps and give each one a place:

```blood
namespace blog

pub fn app() -> djugular.App {
    djugular.App {
        name: "blog"
        models: [Post.model()]
        migrations: blog.migrations.all()
        admin: [post_admin()]
    }
}

@derive(http.Api)
pub service Site {
    @http.mount(path: "/")
    fn blog(mut r: http.At<Blog.Routes>) -> http.Response
    @http.mount(path: "/accounts")
    fn accounts(mut r: http.At<djugular.auth.Accounts.Routes>) -> http.Response
    @http.mount(path: "/admin")
    fn admin(mut r: http.At<djugular.admin.Admin.Routes>) -> http.Response
}

layer Urls: Site needs { djugular.Project } {
    fn blog(mut r: http.At<Blog.Routes>) -> http.Response {
        provide { djugular.Request.Of(djugular.incoming(r)), BlogViews } {
            djugular.finish(Blog.handle(mut r))
        }
    }

    fn accounts(mut r: http.At<djugular.auth.Accounts.Routes>) -> http.Response {
        provide { djugular.Request.Of(djugular.incoming(r)), djugular.auth.AccountsViews } {
            djugular.finish(djugular.auth.Accounts.handle(mut r))
        }
    }

    fn admin(mut r: http.At<djugular.admin.Admin.Routes>) -> http.Response {
        provide { djugular.Request.Of(djugular.incoming(r)), djugular.admin.AdminViews } {
            djugular.finish(djugular.admin.Admin.handle(mut r))
        }
    }
}
```

This is your root `urls.py`. Each function gives one app's views the request they're answering.

Then the settings, and `main`:

```blood
pub fn settings(secret_key: str) -> djugular.Settings {
    djugular.Settings {
        apps: [djugular.auth.app(), djugular.admin.app(), app()]
        urls: Site.contract()
        secret_key: secret_key.clone()
        debug: true
    }
}

pub fn main() needs { djugular.Host } fails { djugular.Error } {
    let secret_key = djugular.env("SECRET_KEY")?
    provide {
        djugular.Config(settings(secret_key))
        hemorm.Sqlite("blog.db")
        templatelet.Dir("templates")
        Urls
        Site.App
        djugular.Middleware()
    } {
        djugular.manage()?
    }
}
```

More in [project](project.md).

## Run it

```sh
export SECRET_KEY=only-for-development
blood run -- makemigrations
blood run -- migrate
blood run -- createsuperuser
blood run -- runserver
```

Log in at <http://localhost:8000/admin/>, then write a post at <http://localhost:8000/posts/new/>.

## Test it

```blood
test "a post needs a title" {
    provide {
        djugular.Host
        djugular.Config(settings("test"))
        hemorm.Memory
        templatelet.Dir("templates")
        Urls
        Site.App
        djugular.Middleware()
    } {
        djugular.testing.create_tables()?
        let ada = djugular.auth.create_user("ada", "ada@example.com", "correct horse")?
        let client = djugular.testing.client()
        client.login(ada)

        let bad = client.post("/posts/new/", [("title", ""), ("body", "Hi"), ("status", "Draft")])
        assert bad.status == 200
        assert Post.objects().count()? == 0

        let good = client.post("/posts/new/", [("title", "Hello"), ("body", "Hi"), ("status", "Draft")])
        assert good.status == 302
        assert Post.objects().count()? == 1
    }
}
```

More in [testing](testing.md).
