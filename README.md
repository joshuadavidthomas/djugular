# djugular

An arteries included web framework written in [Blood](https://blood-lang.org).

> [!WARNING]
> None of this works yet. We're writing the docs first, to get the API right, and then building what they describe.

djugular is a port of [Django](https://www.djangoproject.com). If you know Django, you should feel at home: models, migrations, templates, and one command to manage them. Where Python and Blood pull in different directions, djugular goes with Blood.

## A small blog

Write your models. A model is a struct:

```blood
namespace blog

@derive(hemorm.Model)
pub struct User {
    id: i64 = 0
    name: str
}

@derive(hemorm.Model)
pub struct Post {
    id: i64 = 0
    @hemorm.Model(max_length: 200) title: str
    body: str
    votes: i64 = 0
    @hemorm.Model(on_delete: .Cascade) author: hemorm.ForeignKey<User>
}
```

Write a template, in the language you already know, as `templates/blog/post_detail.html`:

```html
{% extends "base.html" %}

{% block content %}
  <h1>{{ title }}</h1>
  <p>by {{ author|title }}, {{ votes }} vote{{ votes|pluralize }}</p>
  {{ body|linebreaks }}
{% endblock %}
```

Write a view, and give it a URL:

```blood
@derive(templatelet.Context)
struct PostDetail {
    title: str
    body: str
    author: str
    votes: i64
}

@derive(http.Api)
pub service Blog {
    @http.get(path: "/posts/{id}/")
    fn post_detail(id: i64) -> http.With<str> fails { djugular.Error, hemorm.Error }
}

layer BlogViews: Blog needs { hemorm.Db, templatelet.Templates } {
    fn post_detail(id: i64) -> http.With<str> fails { djugular.Error, hemorm.Error } {
        let post = djugular.get_object_or_404(Post.objects().filter(Post.f().id.eq(id)))?
        let author = post.author.get()?
        djugular.render("blog/post_detail.html", PostDetail {
            title: post.title
            body: post.body
            author: author.name
            votes: post.votes
        })?
    }
}
```

Put it together:

```blood
pub fn app() -> djugular.App {
    djugular.App {
        name: "blog"
        models: [User.model(), Post.model()]
        migrations: blog.migrations.all()
    }
}

pub fn main() needs { djugular.Host } fails { djugular.Error } {
    provide {
        hemorm.Sqlite("blog.db")
        templatelet.Dir("templates")
        BlogViews
        Blog.App
    } {
        djugular.manage([app()])?
    }
}
```

Then make the tables and run it:

```sh
blood run -- makemigrations
blood run -- migrate
blood run -- runserver
```

## The parts

- [**hemorm**](docs/hemorm.md), the ORM: models and queries, checked when you compile.
- [**bloodline**](docs/bloodline.md), migrations: change a model, and it writes the migration.
- [**templatelet**](docs/templatelet.md), templates: Django's template language.

Each one works without the others. Start with [the docs](docs/README.md), or go straight to [coming from Django](docs/README.md#coming-from-django).

## License

djugular is licensed under the MIT License. See the [LICENSE](./LICENSE) file for more information.

---

djugular is not associated with the Django Software Foundation.

Django is a registered trademark of the Django Software Foundation.
