# The admin

> [!WARNING]
> This describes the admin as it should be. None of it is built yet.

The admin is a site for the people who run yours. It reads your models and gives staff pages to find, add, change and delete rows.

## Turn it on

[The tutorial](tutorial.md#put-it-together) shows this in place:

1. Add `djugular.admin.app()` and `djugular.auth.app()` to `apps` in your settings.
2. Mount `djugular.admin.Admin` at `/admin`.
3. Run `migrate` and `createsuperuser`.

Only users with `is_staff` can log in, and each sees only what their [permissions](auth.md#permissions) allow.

## Add a model

List it in the app's `admin`:

```blood
pub fn app() -> djugular.App {
    djugular.App {
        name: "blog"
        models: [Tag.model(), Post.model(), Comment.model()]
        admin: [
            .{ model: Tag.model() }
            post_admin()
        ]
    }
}
```

`Tag` gets pages that work with no more than that. `Post` has more to say:

```blood
pub fn post_admin() -> djugular.admin.ModelAdmin {
    let p = Post.fields()
    djugular.admin.ModelAdmin {
        model: Post.model()
        list_display: [p.title.name(), p.author.name(), p.status.name(), "words"]
        list_filter: [p.status.name(), p.published_at.name()]
        search_fields: [p.title.name(), p.body.name()]
        date_hierarchy: .Some(p.published_at.name())
        prepopulated_fields: [(p.slug.name(), p.title.name())]
        autocomplete_fields: [p.author.name(), p.tags.name()]
        columns: [.{ name: "words", show: word_count }]
        actions: [
            djugular.admin.action("Publish", [p.status.set(.Published)])
            djugular.admin.action("Reset votes", [p.votes.set(0)])
        ]
    }
}
```

`p.title.name()` is just `"title"`, except that a typo doesn't compile.

## The list

| Option | What it does |
|---|---|
| `list_display` | The columns. Without it there's one, the model's `display` field |
| `list_filter` | Filters down the side |
| `search_fields` | What the search box looks in |
| `list_editable` | Columns you can change without opening the row |
| `ordering` | The order, if it isn't the model's own |
| `list_per_page` | How many rows, `100` unless you say |
| `date_hierarchy` | Drill down by year, month and day |

The admin loads foreign keys in `list_display` along with the rows, so a long list is still one query.

### A column of your own

A column that isn't a field is a function of the row:

```blood
fn word_count(row: templatelet.Value) -> templatelet.Value {
    .Int { value: row.get("body").to_text().split(" ").len().to_i64() }
}
```

It can't use the database.

### Actions

An action changes the rows that are ticked. You describe the change, as you would for [`update`](hemorm.md#change-many-rows), and the admin makes it. `Delete selected` is always there for people allowed to delete.

For something that isn't a change to the rows, such as sending mail, write a [view](views.md) and link to it:

```blood
pub fn comment_admin() -> djugular.admin.ModelAdmin {
    djugular.admin.ModelAdmin {
        model: Comment.model()
        links: [("Email the authors", "/comments/email/")]
    }
}
```

## The form

Every field with `editable` on is in the form, with the label, help text and input its model asks for.

| Option | What it does |
|---|---|
| `fields` | Which fields, and in what order |
| `fieldsets` | Fields in groups with headings: `[("Publishing", [p.status.name()])]` |
| `readonly_fields` | Shown, but not changed |
| `autocomplete_fields` | Search for the related row instead of a long menu |
| `prepopulated_fields` | Fill one field from another as you type, such as a slug from a title |
| `added_by` | Set this foreign key to whoever adds the row, and leave it out of the form |

### Edit related rows on the same page

```blood
pub fn post_with_comments() -> djugular.admin.ModelAdmin {
    let c = Comment.fields()
    djugular.admin.ModelAdmin {
        model: Post.model()
        added_by: .Some(Post.fields().author.name())
        inlines: [
            .{ model: Comment.model(), key: c.post.name(), fields: [c.name.name(), c.body.name()], extra: 1 }
        ]
    }
}
```

`key` is the foreign key that points back to this model. `extra` is how many empty rows to show, and `stacked: true` gives each one more room.

## History

The admin records who added, changed or deleted what, and shows it on each row's History page.

## Change how it looks

It uses Django's template names. Put your own `admin/base_site.html` in your templates to change the title and colors, or `admin/blog/post/change_form.html` for one model.

## Differences from Django

- **Options are data.** There are no methods to override, such as `save_model` or `get_queryset`. Blood can't keep a list of functions that use the database.
- **It isn't for your visitors.** That's Django's advice too, but here you'll meet the limit sooner. When an option isn't enough, write a view.
