# djugular

An arteries included web framework written in [Blood](https://blood-lang.org).

> [!WARNING]
> Almost none of this works yet. We wrote the docs first, to get the API right, and now we're building what they describe. So far that's [part of templatelet](docs/templatelet.md).

djugular is a port of [Django](https://www.djangoproject.com). If you know Django, you should feel at home: models, migrations, templates, forms, the admin, and one command to manage them. Where Python and Blood pull in different directions, djugular goes with Blood.

## A taste

A model is a struct:

```blood
@derive(hemorm.Model)
@hemorm.Model(ordering: "-published_at", display: "title")
pub struct Post {
    id: i64 = 0
    @hemorm.Model(max_length: 200) title: str
    body: str
    published_at: Option<std.time.Timestamp> = .None
    @hemorm.Model(on_delete: .Cascade) author: hemorm.ForeignKey<djugular.auth.User>
}
```

A few lines put it in the admin:

```blood
pub fn post_admin() -> djugular.admin.ModelAdmin {
    let p = Post.fields()
    djugular.admin.ModelAdmin {
        model: Post.model()
        list_display: [p.title.name(), p.author.name(), p.published_at.name()]
        search_fields: [p.title.name(), p.body.name()]
    }
}
```

URLs are a service, and views are what it does:

```blood
@derive(djugular.Views)
pub service Blog {
    @http.get(path: "/")
    fn index() -> http.Response fails { djugular.Error, hemorm.Error }

    @http.get(path: "/posts/{id}/")
    fn post_detail(id: i64) -> http.Response fails { djugular.Error, hemorm.Error }
}

@derive(templatelet.Context)
struct Index { posts: Vec<Post> }

@derive(templatelet.Context)
struct PostDetail { post: Post }

pub layer BlogViews: Blog needs { djugular.Web } {
    fn index() -> http.Response fails { djugular.Error, hemorm.Error } {
        let posts = Post.objects()
            .filter { p => p.published_at.is_not_null() }
            .select_related { p => p.author }
            .limit(10)
            .all()?
        djugular.render("blog/index.html", Index { posts })?
    }

    fn post_detail(id: i64) -> http.Response fails { djugular.Error, hemorm.Error } {
        let post = djugular.get_object_or_404(
            Post.objects().filter { p => p.id.eq(id) }.select_related { p => p.author },
        )?
        djugular.render("blog/post_detail.html", PostDetail { post })?
    }
}
```

Templates are Django's:

```html
{% extends "base.html" %}

{% block content %}
  <h1>{{ post.title }}</h1>
  <p>by {{ post.author.username }}, {{ post.published_at|date:"j F Y" }}</p>
  {{ post.body|linebreaks }}
{% endblock %}
```

And so are the commands:

```sh
blood run -- makemigrations
blood run -- migrate
blood run -- createsuperuser
blood run -- runserver
```

[The tutorial](docs/tutorial.md) builds the rest of this blog: the project around it, logging in, and writing and editing posts.

## What's included

- **[hemorm](docs/hemorm.md)**, the ORM: models and queries, checked when you compile.
- **[bloodline](docs/bloodline.md)**, migrations: change a model, and it writes the migration.
- **[templatelet](docs/templatelet.md)**, templates: Django's template language.
- **[Forms](docs/forms.md)**, from a struct, with errors people can fix.
- **[Views](docs/views.md)** and **[middleware](docs/middleware.md)**, on Blood's own HTTP server.
- **[Users, sessions and permissions](docs/auth.md)**, with login pages.
- **[The admin](docs/admin.md)**, built from your models.
- [Email](docs/email.md), [caching](docs/cache.md), [background tasks](docs/tasks.md), [uploads](docs/files.md), [translation](docs/i18n.md), and [feeds and sitemaps](docs/feeds.md).

Start with [the docs](docs/README.md), or go straight to [coming from Django](docs/README.md#coming-from-django).

## License

djugular is licensed under the MIT License. See the [LICENSE](./LICENSE) file for more information.

Anything copied or adapted from Django is under Django's BSD 3-Clause License, in [LICENSE-django](./LICENSE-django). The [test cases](./templatelet/cases/README.md) from Django Rusty Templates are under [the same license from its contributors](./templatelet/cases/LICENSE).

---

djugular is not associated with the Django Software Foundation.

Django is a registered trademark of the Django Software Foundation.
