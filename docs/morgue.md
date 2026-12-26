# The admin

> [!WARNING]
> morgue isn't built yet. This page describes the plan.

morgue is the admin: a site for the people who run yours. It's staff only, every row has a drawer, and you go there to pull one out and look at it. It reads your models and gives staff pages to find, add, change and delete rows.

Only the package is called morgue. Its options have the names they have in Django, and the site itself still says "admin".

## Turn it on

[The tutorial](tutorial.md#put-it-together) shows this in place:

1. Add `djugular.morgue.app()` and `djugular.auth.app()` to `apps` in your settings. `morgue` has the table that keeps [history](#history).
2. Mount `djugular.morgue.Admin` at `/admin` (or another path) with `djugular.morgue.AdminViews`.
3. Run `blood run -- migrate` and `blood run -- createsuperuser`.

The admin has its own login, logout and password-change pages at `/admin/login/`, `/admin/logout/` and `/admin/password_change/`. `AdminViews` needs only `djugular.Web`, so a site without mail or public login pages can still have an admin.

Only active users with `is_staff` can log in. Each sees only the apps and models their [permissions](auth.md#permissions) allow: someone with only `view` can open a model and its rows read-only, with no Save, Add or Delete buttons.

## What's already in the admin

Two built-in apps register models of their own:

- **`djugular.auth.app()`** registers `User` and `Group`, so staff can manage accounts and hand out permissions. Adding a user asks for a password twice, checked with `password_problems` and stored hashed. Editing a user never shows the password hash; it links to a separate "Change password" page that logs out their other sessions. A staff user who isn't a superuser can't edit a superuser, change a superuser's password, or make anyone a superuser.
- **`djugular.mail.app()`** registers waiting mail (`Waiting`) read-only, with a **Try sending again** action and **Delete selected**, so staff can see why a letter gave up and retry or remove it.

To replace a built-in model's admin with your own, put a `ModelAdmin` for it in an app listed after that one in `settings.apps`. The later one wins.

## Add a model

List it in your app's `admin`:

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

`Weapon` gets working list, add, change, delete and history pages with no more than that. `Incident` has more to answer for:

```blood
pub fn incident_admin() -> djugular.morgue.ModelAdmin {
    let i = Incident.fields()
    djugular.morgue.ModelAdmin {
        model: Incident.model()
        list_display: [i.title.name(), i.reporter.name(), i.status.name(), "words"]
        list_filter: [i.status.name(), i.explained_at.name()]
        search_fields: [i.title.name(), i.report.name(), "reporter__username"]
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

`i.title.name()` is checked when you compile, so a typo doesn't build. Both field names (`"reporter"`) and column names (`i.reporter.name()`, which is `"reporter_id"`) work.

`runserver` checks every `ModelAdmin` before it starts and refuses to run if one names a field that doesn't exist, puts a `secret` or `ManyToMany` field where it can't go, or points an action at the wrong model.

## The list

| Option | What it does |
|---|---|
| `list_display` | The columns. Without it there's one, the model's `display` field (or its name and id). `ManyToMany` fields can't go here |
| `list_display_links` | Which columns link to the change page. The first column in `list_display` unless you say |
| `list_filter` | Filters down the side: booleans, choices, foreign keys, many-to-many fields, timestamps (by date range), and short text fields |
| `search_fields` | What the search box looks in. Splits what you type into words; every word has to match at least one field, ignoring capitals. Follow a foreign key with `__`, such as `"reporter__username"` |
| `list_editable` | Columns you can change right on the list page. Each must be in `list_display`, not in `list_display_links`, and editable |
| `ordering` | The default sort, such as `["-explained_at", "title"]`, if not the model's own. Staff can also click column headers to sort |
| `list_per_page` | How many rows per page, `100` unless you say |
| `date_hierarchy` | Drill down by UTC year, month and day above the list. Needs a `Timestamp` field |

The admin loads foreign keys in `list_display` in the same query, so a list of 100 rows is still one query for the rows and one for the count.

### A column of your own

A column that isn't a field is a [template filter](templatelet.md#add-a-filter-a-function-or-a-test) that's given the row as a `templatelet.Value`:

```blood
@derive(templatelet.Filter)
fn word_count(row: templatelet.Value, _args: templatelet.Args) -> templatelet.Value {
    let text = row.get("report").to_text().trim()
    .Int { value: if text.is_empty() { 0 } else { text.split(" ").len().to_i64() } }
}
```

Give `Column` a `label` if you want a heading other than the name: `.{ name: "words", filter: "word_count", label: "Word count" }`.

Provide `word_count.Filter` in `main`, after your templates. `row` has every non-secret field on the row, plus any foreign key loaded by `list_display`. Return `.Safe { value }` if the cell is HTML; anything else is escaped. A custom column can also be listed in `readonly_fields` to show it on the change page.

A filter can `needs { hemorm.Db }` if it catches its own `hemorm.Error`, though that runs a query per row and uses `main`'s database rather than a [per-mount rule](#limit-who-sees-which-rows).

### Actions

An action changes the rows that are ticked. You describe the change as you would for [`update`](hemorm.md#change-many-rows), and Blood checks the field names and types at compile time. Running one requires `change` permission on the model, updates the ticked rows through `hemorm.Db`, and records each row in [history](#history).

**Delete selected** is always available to staff with `delete` permission. It asks for confirmation first, lists every related row that would be removed along with them (`on_delete: .Cascade`), and refuses if any related row protects them (`on_delete: .Protect` or `.Restrict`) or if the staff member lacks `delete` permission on a cascaded model.

For something that isn't a change to the rows, such as sending mail or printing a report, write a [view](views.md) and link to it:

```blood
pub fn witness_admin() -> djugular.morgue.ModelAdmin {
    djugular.morgue.ModelAdmin {
        model: Witness.model()
        links: [
            ("Write to the next of kin", "/next-of-kin/")
            ("Print statement", "/witnesses/{id}/print/")
        ]
    }
}
```

A link without `{id}` appears on the model's list page. A link with `{id}` appears on each row's change page, with the row's id filled in.

## The form

Every field with `editable` on (and not `secret`) is in the form, with the label, help text, widget and validation its model asks for. Saving checks `intake`'s rules, `unique` and `unique_together`, and shows errors next to each field. Forms have **Save**, **Save and add another**, and **Save and continue editing**.

| Option | What it does |
|---|---|
| `fields` | Which fields, and in what order. Don't set both `fields` and `fieldsets` |
| `fieldsets` | Fields in groups with headings: `[("Findings", [i.status.name()])]`. An empty heading `""` leaves the title off |
| `readonly_fields` | Shown on the form, not changed. Works for `editable: false` fields (such as `created_at`) and for custom `columns` |
| `autocomplete_fields` | Search for related rows instead of a long menu, for `ForeignKey` and `ManyToMany` fields. The target model must be registered in the admin with `search_fields`, and the staff member needs `view` permission on it |
| `prepopulated_fields` | Fill one field from another as you type on the Add page, such as a slug from a title, stopping if you edit it yourself. Leaves existing values alone when editing |
| `added_by` | A `ForeignKey<djugular.auth.User>` filled in with whoever adds the row, left out of the Add form, and shown read-only on the Change form |
| `can_add`, `can_change`, `can_delete` | Turn off adding, editing or deleting for a model, even for superusers. All three are `true` by default |

Fields marked `secret: true` in `@hemorm.Model` are never shown in lists, forms, `readonly_fields`, search, filters or history.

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

| Inline option | What it does |
|---|---|
| `model` | The child model |
| `key` | The `ForeignKey` on the child model that points back to this one |
| `fields`, `readonly_fields` | Which child fields to show, and which are read-only |
| `extra` | How many blank rows to show, `3` unless you say |
| `max_num` | At most this many rows (`0` for no limit) |
| `stacked` | `false` by default (a table); `true` gives each row its own block |

The parent row, its `ManyToMany` selections and all inline rows save together in one `hemorm.atomic` transaction. Staff only see inlines for models they have permission to view or change, and only get Delete checkboxes on inlines they have permission to delete.

### Read-only models

For a table that staff should inspect (or act on) without creating or editing rows by hand:

```blood
pub fn weapon_log_admin() -> djugular.morgue.ModelAdmin {
    djugular.morgue.ModelAdmin {
        model: Weapon.model()
        can_add: false
        can_change: false
    }
}
```

## History

The admin records who added, changed or deleted what (and which fields changed, never the values of `secret` fields) in `admin_logentry`. Each row's **History** page shows its log, and the admin index shows your recent actions.

## Limit who sees which rows

Permissions say who may open a model. To limit which of its rows they see or change, put [a rule](hemorm.md#show-people-only-whats-theirs) around `hemorm.Db` where you mount the admin:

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

Every admin query — lists, counts, search, sidebar filters, autocomplete, change pages, inlines, actions and deletes — goes through `hemorm.Db`. A row a rule hides is a 404, even if somebody knows its address.

Make sure your rule lets `djugular.auth.Session` and `djugular.auth.User` queries through when nobody is logged in, so `/admin/login/` still works, as [`OwnSightings`](hemorm.md#show-people-only-whats-theirs) does.

## Change how it looks

The admin serves its own stylesheet and script, so it works out of the box with `debug` on or off.

Its templates are [Jinja](templatelet.md), under Django's admin names:

| Template | Used for |
|---|---|
| `admin/base_site.html` | Site title and header branding (extend `admin/base.html`) |
| `admin/index.html` | The admin home page and recent actions |
| `admin/app_index.html` | One app's models |
| `admin/change_list.html` | A model's list, search, filters and actions |
| `admin/change_form.html` | Add and change pages |
| `admin/delete_confirmation.html` | Confirm deleting one row |
| `admin/delete_selected_confirmation.html` | Confirm deleting selected rows |
| `admin/object_history.html` | A row's history |
| `admin/login.html` | The admin login page |

For one app or one model, put a template at `admin/<app>/<template>` or `admin/<app>/<model>/<template>`, such as `admin/camp/incident/change_form.html` extending `admin/change_form.html`.

## Differences from Django

- **Options are data.** There are no methods to override, such as `save_model`, `get_queryset` or `has_add_permission`, because Blood can't keep functions that use the database in a struct. A [rule around `hemorm.Db`](#limit-who-sees-which-rows), `added_by`, `can_add`/`can_change`/`can_delete`, `action`, template filters and `links` cover what people override them for.
- **`before_save` doesn't run from the admin.** Because morgue works from `ModelInfo` rather than the struct type, [`hemorm.Hooks.before_save`](hemorm.md#before-a-row-is-saved) runs only on `Model.create` and `Model.save`, not on `update` or from the admin. Field validation, `unique`, `unique_together`, database constraints and `hemorm.Db` layers all run. If a rule has to hold in the admin too, put it in a `hemorm.Db` layer.
- **No `raw_id_fields` or `filter_horizontal`.** Use `autocomplete_fields` for large relations; `ManyToMany` fields get a searchable checklist by default.
- **No `GenericTabularInline`.** djugular has no `contenttypes`.
- **It isn't for your visitors.** That's Django's advice too, but here you'll meet the limit sooner. When an option isn't enough, write a view.
