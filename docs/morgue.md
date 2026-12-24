# The admin

> [!WARNING]
> morgue isn't built yet. This page describes the plan.

morgue is the admin: a site for the people who run yours. It's staff only, every row has a drawer, and you go there to pull one out and look at it. It reads your models and gives staff pages to find, add, change and delete rows.

Only the package is called morgue. Its options have the names they have in Django, and the site itself still says "admin".

## Turn it on

[The tutorial](tutorial.md#put-it-together) shows this in place:

1. Add `djugular.morgue.app()` and `djugular.auth.app()` to `apps` in your settings.
2. Mount `djugular.morgue.Admin` at `/admin`.
3. Run `migrate` and `createsuperuser`.

Only users with `is_staff` can log in, and each sees only what their [permissions](auth.md#permissions) allow.

## Add a model

List it in the app's `admin`:

```blood
pub fn app() -> djugular.App {
    djugular.App {
        name: "camp"
        models: [Weapon.model(), Incident.model(), Witness.model()]
        admin: [
            .{ model: Weapon.model() }
            incident_admin()
        ]
    }
}
```

`Weapon` gets pages that work with no more than that. `Incident` has more to answer for:

```blood
pub fn incident_admin() -> djugular.morgue.ModelAdmin {
    let i = Incident.fields()
    djugular.morgue.ModelAdmin {
        model: Incident.model()
        list_display: [i.title.name(), i.reporter.name(), i.status.name(), "words"]
        list_filter: [i.status.name(), i.explained_at.name()]
        search_fields: [i.title.name(), i.report.name()]
        date_hierarchy: .Some(i.explained_at.name())
        prepopulated_fields: [(i.slug.name(), i.title.name())]
        autocomplete_fields: [i.reporter.name(), i.weapons.name()]
        columns: [.{ name: "words", filter: "word_count" }]
        actions: [
            djugular.morgue.action("Blame raccoons", [i.status.set(.Explained)])
            djugular.morgue.action("Forget the screams", [i.screams.set(0)])
        ]
    }
}
```

`i.title.name()` is just `"title"`, except that a typo doesn't compile.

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

A column that isn't a field is a [template filter](templatelet.md#add-a-filter-a-function-or-a-test) that's given the row:

```blood
@derive(templatelet.Filter)
fn word_count(row: templatelet.Value, _args: templatelet.Args) -> templatelet.Value {
    .Int { value: row.get("report").to_text().split(" ").len().to_i64() }
}
```

Provide `word_count.Filter` in `main`, after your templates. It can use the database if it `needs { hemorm.Db }`, but then the list runs a query for every row.

### Actions

An action changes the rows that are ticked. You describe the change, as you would for [`update`](hemorm.md#change-many-rows), and the admin makes it. `Delete selected` is always there for people allowed to delete.

For something that isn't a change to the rows, such as sending mail, write a [view](views.md) and link to it:

```blood
pub fn witness_admin() -> djugular.morgue.ModelAdmin {
    djugular.morgue.ModelAdmin {
        model: Witness.model()
        links: [("Write to the next of kin", "/next-of-kin/")]
    }
}
```

## The form

Every field with `editable` on is in the form, with the label, help text and input its model asks for.

| Option | What it does |
|---|---|
| `fields` | Which fields, and in what order |
| `fieldsets` | Fields in groups with headings: `[("Findings", [i.status.name()])]` |
| `readonly_fields` | Shown, but not changed |
| `autocomplete_fields` | Search for the related row instead of a long menu |
| `prepopulated_fields` | Fill one field from another as you type, such as a slug from a title |
| `added_by` | Set this foreign key to whoever adds the row, and leave it out of the form |

### Edit related rows on the same page

```blood
pub fn incident_with_witnesses() -> djugular.morgue.ModelAdmin {
    let w = Witness.fields()
    djugular.morgue.ModelAdmin {
        model: Incident.model()
        added_by: .Some(Incident.fields().reporter.name())
        inlines: [
            .{ model: Witness.model(), key: w.incident.name(), fields: [w.name.name(), w.statement.name()], extra: 1 }
        ]
    }
}
```

`key` is the foreign key that points back to this model. `extra` is how many empty rows to show, and `stacked: true` gives each one more room.

## History

The admin records who added, changed or deleted what, and shows it on each row's History page.

## Limit who sees which rows

Permissions say who may open a model. To limit which of its rows they see, put [a rule](hemorm.md#show-people-only-whats-theirs) around the database where you mount the admin:

```blood
@derive(djugular.Views)
pub service Office {
    @http.mount(path: "/admin")
    fn admin(mut r: http.At<djugular.morgue.Admin.Routes>) -> http.Response
}

pub layer OfficeUrls: Office needs { djugular.Web } {
    fn admin(mut r: http.At<djugular.morgue.Admin.Routes>) -> http.Response {
        provide { OwnSightings(), djugular.morgue.AdminViews } { djugular.morgue.Admin.handle(mut r) }
    }
}
```

The lists, the counts, the search and the menus all go through it, and so does saving. A row somebody can't see is a 404, even if they know its address.

## Change how it looks

It uses Django's template names. Put your own `admin/base_site.html` in your templates to change the title and colors, or `admin/camp/incident/change_form.html` for one model.

## Differences from Django

- **Options are data.** There are no methods to override, such as `save_model` or `get_queryset`, because Blood can't keep a list of functions that use the database. A [rule](#limit-who-sees-which-rows) does what most people override them for.
- **It isn't for your visitors.** That's Django's advice too, but here you'll meet the limit sooner. When an option isn't enough, write a view.
