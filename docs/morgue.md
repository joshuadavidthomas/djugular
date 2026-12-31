# The admin

morgue is the admin: a site for the people who run yours. It's staff only, every row has a drawer, and you go there to pull one out and look at it. It reads your models and gives staff pages to find, add, change and delete rows.

Only the package is called morgue. Its options have the names they have in Django, and the site itself still says "admin".

## Set it up

`djugular.morgue` is a package of its own, next to `djugular`. What the admin shows is a list of `djugular.morgue.ModelAdmin`s, plain data that you give `djugular.morgue.Registered` in `main`. [The tutorial](tutorial.md#put-it-together) shows it all in place:

1. Add `Dep { name: "djugular.morgue", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` to `deps` in your site's `package.blood`, and `Dep { name: "djugular.files", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` for [its uploads](#the-form).

2. Add `djugular.auth.app()` and `djugular.morgue.app()` (in that order) to `apps` in your settings. `morgue` has the table that keeps [history](#history), and its templates and static files.
3. Mount `djugular.morgue.Admin` at `/admin`, or wherever you like, with `djugular.morgue.AdminViews`. It keeps what's uploaded to `.Image` and `.File` fields in `djugular.files.Storage`, so provide [a store](files.md#configure-stores) in `main`, or `djugular.files.Disabled` next to `AdminViews` if your models have no such fields. It reads the models it shows from `djugular.morgue.Registry`, so list that next to `djugular.Web` in the `needs` of the layer that mounts it, and of the function with `@derive(djugular.Serve)`.
4. Provide `djugular.morgue.Registered(admins())` in `main`, with [the models to show](#add-a-model). It lists them in `blood run -- inspect` too.
5. Let `djugular.morgue.manage()` go before `djugular.manage()` in `main`, so `runserver` and `check` [check the admin](#add-a-model) first. The admin logs people in with [`djugular.auth`](auth.md#set-it-up), so provide its layers and call `djugular.auth.manage()` too.
6. Run `blood run -- migrate` and `blood run -- createsuperuser`.

```blood
@derive(djugular.Views)
pub service Backroom {
    @http.mount(path: "/admin")
    fn admin(mut r: http.At<djugular.morgue.Admin.Http.Routes>) -> http.Response
}

pub layer BackroomUrls: Backroom needs { djugular.Web, djugular.morgue.Registry, djugular.auth.AccountHook, djugular.auth.SecondStep, djugular.auth.Config } {
    fn admin(mut r: http.At<djugular.morgue.Admin.Http.Routes>) -> http.Response {
        provide { djugular.files.Disabled, djugular.morgue.AdminViews } { djugular.morgue.Admin.Http.handle(mut r) }
    }
}

pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        tls.Unaudited
        djugular.Config(settings())
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        djugular.templatelet.Dir("templates")
        djugular.auth.Defaults
        djugular.auth.Middleware
        djugular.morgue.Registered(admins())
        visitors.Server
    } {
        if djugular.morgue.manage()? { return }
        if djugular.auth.manage()? { return }
        djugular.manage()?
    }
}
```

The admin has its own login, logout and password-change pages at `/admin/login/`, `/admin/logout/` and `/admin/password_change/`. `AdminViews` needs only `djugular.Web`, `djugular.morgue.Registry`, `djugular.files.Storage`, and auth's `AccountHook`, `SecondStep` and `Config`, which [`djugular.auth.Defaults`](auth.md#set-it-up) provides. A site without mail or public login pages can still have an admin.

`admin_second_step` and `login_redirect_url` in [auth's settings](auth.md#settings) count here too, and with [`djugular.auth.mfa.Enabled`](mfa.md) provided, the login page offers passkeys.

Only active users with `is_staff` can log in. Each sees only the apps and models their [permissions](auth.md#permissions) allow: someone with only `view` can open a model and its rows read-only, with no Save, Add or Delete buttons.

## What's already in the admin

Nothing, until you list it. Each package with models has admins for them, ready to go in the list you give `Registered`:

| Function | Shows |
|---|---|
| `djugular.morgue.auth_admins()` | `User`, searchable by `username` and `email`, `Group`, searchable by `name`, and, for superusers only, `AuthLockout` and `ImpersonationLog` |
| `djugular.morgue.capillary_admins()` | Mail waiting to go out (`Waiting`), read-only, with **Try sending again** for the ones it gave up on, and **Delete selected** |
| `djugular.morgue.api_admins()` | [API tokens](api.md#scoped-personal-access-tokens), read-only, with **Revoke selected** |
| `djugular.auth.social.admins()` | [Linked accounts](social.md) (`SocialAccount`) |
| `djugular.auth.mfa.admins()` | [Second steps](mfa.md) (`TotpDevice` and `Passkey`), read-only |
| `djugular.drip.admins()` | [Background jobs](drip.md), batches and schedules |
| `djugular.tourniquet.admins()` | [Feature flags](tourniquet.md), with **Kill selected flags** and **Unkill selected flags** |

The first three are in morgue, because morgue is built on auth, capillary and api. The others are in their own packages, which are built on morgue.

Adding a user checks the password with `password_problems`, and keeps a hash. The change page never shows the hash, and links to a "Change password" page, which logs the user out everywhere else. Only superusers can change `is_superuser`, `is_staff`, `groups`, a user's or a group's `permissions`, or a superuser's account at all. That holds even if you replace the `ModelAdmin` for `User` or `Group`.

Each model's app still needs to be in `settings.apps`. To replace a built-in model's admin with your own, list your `ModelAdmin` for it later in the list. The later one wins, while the model keeps its app's URL and permissions.

## Add a model

List it in what `main` gives `djugular.morgue.Registered`, after the built-in ones you want. The model has to be in one of the apps in `settings.apps` too, which is where its URL and permissions come from:

```blood
pub fn admins() -> Vec<djugular.morgue.ModelAdmin> {
    let all = djugular.morgue.auth_admins()
    all.append_cloned([
        .{ model: Weapon.model(), search_fields: [Weapon.fields().name.name()] }
        incident_admin()
    ])
    all
}
```

A model with just `.{ model: Weapon.model() }` gets working list, add, change, delete and history pages; adding `search_fields` lets other models use `autocomplete_fields` for it. `Incident` has more to answer for:

```blood
pub fn incident_admin() -> djugular.morgue.ModelAdmin {
    let i = Incident.fields()
    djugular.morgue.ModelAdmin {
        model: Incident.model()
        list_display: [i.title.name(), i.reporter.name(), i.status.name(), "words"]
        list_filter: [i.status.name(), i.explained_at.name()]
        saved_views: [
            djugular.morgue.saved_view("Unexplained", i.status.eq(.Unexplained))
        ]
        search_fields: [i.title.name(), i.report.name(), "reporter__username"]
        date_hierarchy: .Some(i.explained_at.name())
        prepopulated_fields: [(i.slug.name(), i.title.name())]
        autocomplete_fields: [i.reporter.name(), i.weapons.name()]
        columns: [.{ name: "words", filter: "word_count" }]
        actions: [
            djugular.morgue.action("Blame raccoons", [i.status.set(.Explained)]).only(i.status.eq(.Unexplained))
            djugular.morgue.action("Forget the screams", [i.screams.set(0)])
        ]
    }
}
```

`i.title.name()` is checked when you compile, so a typo doesn't build. Both field names (`"reporter"`) and column names (`i.reporter.name()`, which is `"reporter_id"`) work.

`djugular.morgue.manage()` runs `djugular.morgue.check()?` before `runserver` and `check` (you can call it in tests too, inside a `provide` with `Registered`). It refuses to start if:

- `Admin` is mounted without `djugular.morgue.app()` in `settings.apps`
- a `ModelAdmin`, `Inline` or `TimelineSource` names a model not listed in any app's `models`, or a field that doesn't exist
- a `secret` field appears in any admin option, `display`, `Action` or `TimelineSource`
- `ManyToMany` appears in `list_display` or `list_editable`, or `fields` and `fieldsets` are both set
- `can_add` is `true` and `fields`/`fieldsets` omits a required field with no default
- `search_fields` names a non-text field (only `str` and `Choices` fields can be searched)
- `autocomplete_fields` points at an unregistered model (or one with neither `search_fields` nor a searchable text/choice field)
- `date_hierarchy` names a non-`Timestamp` field, or `added_by` doesn't point at `djugular.auth.User`
- `Column.filter` isn't provided on `djugular.templatelet.Templates`, or `Column.name` clashes with a field
- an `Action` or `SavedView` belongs to a different model, or an `Action` writes `id` or a `secret` field
- a writable `ModelAdmin` (`can_add` or `can_change`) registers a model with `hooks: true` without setting `skip_hooks: true`

## The list

| Option | What it does |
|---|---|
| `list_display` | The columns. Without it there's one, the model's `display` field (or its name and id). `ManyToMany` fields can't go here |
| `list_display_links` | Which columns link to the change page. The first column in `list_display` unless you say |
| `list_filter` | Compact multi-select filter popovers above the table (with option counts when full counts are enabled): booleans, choices, foreign keys, many-to-many fields, timestamps (by UTC date range), and short text fields |
| `saved_views` | Named filter tabs with counts beside the heading, built with `djugular.morgue.saved_view("Label", q)` using the same typed `Q<M>` queries as `hemorm` |
| `search_fields` | What the search box looks in (`str` and `Choices` fields). Splits what you type into words; every word has to match at least one field, ignoring capitals. Follow a foreign key with `__`, such as `"reporter__username"` |
| `list_editable` | Columns you can change right on the list page. Each must be in `list_display`, not in `list_display_links`, and editable |
| `ordering` | The default sort, such as `["-explained_at", "title"]`, if not the model's own. Staff can also click field column headers to sort |
| `list_per_page` | How many rows per page, `100` unless you say |
| `show_full_result_count` | `true` by default. Set to `false` on large tables to skip full `COUNT(*)` queries and page with Next/Previous only |
| `date_hierarchy` | Drill down by UTC year, month and day above the list. Needs a `Timestamp` field |

The admin loads foreign keys in `list_display` in the same query, so a list of 100 rows is still one query for the rows and one for the count.

Saved views sit beside the heading as tabs with live counts. Filter popovers above the table accept multiple values per field (OR within a field, AND across fields), show active pills with one-click removal, and never push rows down a sidebar column. Ticking rows reveals a bulk action bar across the table header (with Shift-click range selection, **Select all matching** across pages, and direct action buttons, keeping a `<noscript>` dropdown fallback), and search, filter, sort and page links update the table in place.

### A column of your own

A column that isn't a field is a [template filter](templatelet.md#add-a-filter-a-function-or-a-test) that's given the row as a `djugular.templatelet.Value`:

```blood
@derive(djugular.templatelet.Filter)
fn word_count(row: djugular.templatelet.Value, _args: djugular.templatelet.Args) -> djugular.templatelet.Value {
    let text = row.get("report").to_text().trim()
    .Int { value: if text.is_empty() { 0 } else { text.split(" ").len().to_i64() } }
}
```

Give `Column` a `label` if you want a heading other than the name: `.{ name: "words", filter: "word_count", label: "Word count" }`.

Provide `word_count.Filter` in `main`, after your templates. `row` has every non-secret field on the row, plus any foreign key loaded by `list_display` (with `secret` fields stripped there too). Return `.Safe { value }` if the cell is trusted HTML; anything else is escaped. A custom column can also be listed in `readonly_fields` to show it on the change page.

Prefer pure filters over `row`. A filter can `needs { djugular.hemorm.Db }` if it catches its own `djugular.hemorm.Error`, though that runs a query per row and uses `main`'s database rather than a [per-mount rule](#limit-who-sees-which-rows).

### Actions

An action changes the rows that are ticked. You describe the change as you would for [`update`](hemorm.md#change-many-rows), and Blood checks the field names and types at compile time. Call `.only(condition)` on an action to narrow which ticked rows it touches (for example, `i.status.eq(.Unexplained)`). Running an action requires `change` permission on the model, updates matching ticked rows through `djugular.hemorm.Db`, and records each changed row in [history](#history) in the same transaction.

**Delete selected** is always available to staff with `delete` permission (unless `can_delete` is `false`). It asks for confirmation first, lists every related row that would be removed along with them (`on_delete: .Cascade`), and refuses if:

- any related row protects them (`on_delete: .Protect` or `.Restrict`)
- the staff member lacks `delete` permission on a cascaded model
- a related row hidden by a [row rule](#limit-who-sees-which-rows) would be cascaded or protects them, so database cascades never silently remove rows the staff member can't see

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

A link without `{id}` appears on the model's list page. A link with `{id}` appears on each row's change page, with the row's id filled in. Linked views handle their own authorization.

## The form

Every field with `editable` on (except `id` and `secret` fields) is in the form, with the label, help text, widget and validation its model asks for. Required `Choices` fields with 2 to 5 options render as segmented buttons (`<ui:segmented>`). Saving checks `intake`'s rules, `unique` and `unique_together`, shows a top error summary linking to each invalid field, and uses a single split **Save** button (with a loading guard, **Save and add another**, and **Save and continue editing** in its menu) beside a live **Unsaved** indicator that warns before you leave with unsaved edits.

Concurrent edits are protected automatically: each change form carries a signed per-field fingerprint of the row as loaded. If someone else saves the row while you're editing, untouched fields auto-merge without clobbering their changes; only fields you both modified ask you to pick **Yours** or **Theirs** before saving.

| Option | What it does |
|---|---|
| `fields` | Which fields, and in what order. Don't set both `fields` and `fieldsets` |
| `fieldsets` | Fields in groups with headings: `[("Findings", [i.status.name()])]`. An empty heading `""` leaves the title off |
| `readonly_fields` | Shown on the form, not changed. Works for `editable: false` fields (such as `created_at`) and for custom `columns` |
| `autocomplete_fields` | Unified searchable `<ui:combobox>` picker instead of a long menu, for `ForeignKey` and `ManyToMany` fields. It's one box: the search on top, and for a `ManyToMany` the chosen rows listed under it, each with its own remove button. Works for any registered target model with `search_fields` (or a searchable text/choice display field) that the staff member has `view` permission on; when the target only needs a single text field and staff have `add` permission, you can create a missing row inline from the picker |
| `prepopulated_fields` | Fill one field from another as you type on the Add page, such as a slug from a title, stopping if you edit it yourself. Leaves existing values alone when editing |
| `added_by` | A `ForeignKey<djugular.auth.User>` filled in with whoever adds the row, left out of the Add form, and shown read-only on the Change form |
| `timeline` | Optional related models (`TimelineSource`) shown alongside the row's own change history in the Change page's right-hand Timeline rail, with per-source tabs |
| `can_add`, `can_change`, `can_delete` | Turn off adding, form/`list_editable` editing, or deleting for a model, even for superusers. All three are `true` by default. `can_change: false` still allows explicitly registered `actions` for staff with `change` permission |
| `skip_hooks` | Set to `true` to register a writable model that has `hooks: true`, acknowledging that `before_save` doesn't run from the admin |

Fields marked `secret: true` in `@djugular.hemorm.Model` are never shown in lists, forms, `readonly_fields`, search, filters, timelines or history.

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
        timeline: [
            .{ model: Witness.model(), key: w.incident.name(), label: "Witnesses", body: w.statement.name() }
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

The parent row, its `ManyToMany` selections and all inline rows save together in one `djugular.hemorm.atomic` transaction. Staff who can save the parent and have `add` permission on the inline model get an **+ Add another** button to append blank inline rows in the browser (up to `max_num` when set). Inlines support scalar and `ForeignKey` fields (`ManyToMany`, `prepopulated_fields` and `autocomplete_fields` are not supported inside inlines). A `ManyToMany` checklist or `ForeignKey` menu offers the first 500 rows plus every row already chosen, and saving only unticks boxes the page showed, so links past the first 500, or added by someone else meanwhile, stay. Staff only see inlines for models they have `view`, `add`, `change` or `delete` permission on: when the parent is read-only, inlines are read-only too; without `add` permission there are no blank `extra` rows, without `change` permission existing rows are read-only, and without `delete` permission there are no Delete checkboxes.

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

A `str` field with `kind: .Image` or `.File` gets a file input (with an inline thumbnail preview for `.Image` fields that already have a file). A file sent with the form is saved through `djugular.files.Storage` (store `"default"`, under `morgue/<app>/<model>/<field>/`, 25 MB at most, `.Image` only taking raster images) once everything else on the form is valid, and its key is stored on the row; without one, the stored key stays. A file that's refused or can't be stored is an error on that field, and a file saved for a form that then fails is deleted again. Long forms keep their Save and Delete controls in a sticky footer bar.

## History

The admin records who added, changed or deleted what (and which field names changed, never submitted values or `secret` fields) in `admin_logentry`. Each row's Change page shows its **Timeline** rail beside the form (its change history plus any `timeline` sources you configure, filterable by tab), its full **History** page lives at `.../<id>/history/`, and the admin index shows your recent actions. Log entries belong to their staff member, so they go when that account is deleted; staff who delete their own account are logged out and sent to the login page.

## Limit who sees which rows

Permissions say who may open a model. To limit which of its rows they see or change, put [a rule](hemorm.md#show-people-only-whats-theirs) around `djugular.hemorm.Db` where you mount the admin:

```blood
@derive(djugular.Views)
pub service Office {
    @http.mount(path: "/admin")
    fn admin(mut r: http.At<djugular.morgue.Admin.Http.Routes>) -> http.Response
}

pub layer OfficeUrls: Office needs { djugular.Web, djugular.morgue.Registry, djugular.files.Storage, djugular.auth.AccountHook, djugular.auth.SecondStep, djugular.auth.Config } {
    fn admin(mut r: http.At<djugular.morgue.Admin.Http.Routes>) -> http.Response {
        provide { OwnSightings(), djugular.morgue.AdminViews } { djugular.morgue.Admin.Http.handle(mut r) }
    }
}
```

Every query the admin makes goes through `djugular.hemorm.Db`: lists, counts, search, filters, autocomplete, change pages, inlines, actions and deletes. Submitted `ForeignKey` and `ManyToMany` targets are checked against `djugular.hemorm.Db` before saving, existing `ManyToMany` links to rows a rule hides are preserved, and inline edits are scoped to the parent row. A row a rule hides is a 404, even if somebody knows its address.

Make sure your rule lets `djugular.Session` and `djugular.auth.User` through so `/admin/login/` still works, as [`OwnSightings`](hemorm.md#show-people-only-whats-theirs) does, and add a rule for any child model (such as `Witness`) that should also be scoped.

## Change how it looks

The admin is built on [`djugular.ui`](ui.md) components: a persistent collapsible sidebar (a slide-over drawer on narrow screens), a `⌘K` / `Ctrl+K` quick-jump palette across every model you can view or add, and a light/dark theme toggle that follows your system preference and remembers overrides. Its server-rendered HTML has no inline scripts, inline event handlers or inline `style` attributes; when using a strict `Content-Security-Policy`, include `("script-src", "'self' 'nonce'")` and `("style-src", "'self' 'nonce'")` so `@ui-sdk/web`'s runtime positioning styles inherit the per-request nonce.

`djugular.morgue.app()` bundles the admin's stylesheet and scripts (`admin/admin.css`, `admin/admin.js`, `admin/theme.js`), the `djugular.ui` kit (`ui/ui.css`, `ui/ui.js`), and all of their templates, so it works with `debug` on or off, without `collectstatic` and without adding `djugular.ui.app()` separately. To override the look, put your own `admin/admin.css` or `admin/admin.js` in `static/`, or override the default crimson accent (`:root { --brand: ...; --brand-dark: ...; }`) in `static/admin/admin.css` or a nonce'd `<style nonce="{{ csp_nonce }}">` inside `{% block extrastyle %}`. Note that if you publish and edit `templates/ui/*.html`, keep the built-in props compatible because the admin templates render those components too. With `debug` off, all assets are hashed and compressed alongside your own [static files](project.md#static-files) (and exported by `collectstatic`).

Its templates are [Jinja](templatelet.md), under Django's admin names (including `title`, `site_title`, `extrastyle`, `branding`, `nav_global`, `sidebar`, `breadcrumbs`, `content` and `extrajs` blocks in `admin/base.html`):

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
| `admin/logged_out.html` | Shown after logging out |
| `admin/password_change_form.html`, `admin/password_change_done.html` | Staff changing their own password |
| `admin/auth/user/change_password.html` | Changing another user's password |

For one app or one model, put a template at `admin/<app>/<template>` or `admin/<app>/<model>/<template>`, such as `admin/camp/incident/change_form.html` extending `admin/change_form.html`.

## Differences from Django

- **Options are data.** There are no methods to override, such as `save_model`, `get_queryset` or `has_add_permission`, because Blood can't keep functions that use the database in a struct. A [rule around `djugular.hemorm.Db`](#limit-who-sees-which-rows), `added_by`, `can_add`/`can_change`/`can_delete`, `action`, template filters and `links` cover what people override them for.
- **`before_save` doesn't run from the admin.** Because morgue works from `ModelInfo` rather than the struct type, [`djugular.hemorm.Hooks.before_save`](hemorm.md#before-a-row-is-saved) runs only on `Model.create`, `Model.bulk_create` and `Model.save`, not on `update` or from the admin. `morgue.check()` refuses writable registration of a `hooks: true` model unless you set `skip_hooks: true`. Field validation, `unique`, `unique_together`, database constraints and `djugular.hemorm.Db` layers all run. If a rule has to hold in the admin too, put it in a `djugular.hemorm.Db` layer.
- **No `raw_id_fields` or `filter_horizontal`.** Use `autocomplete_fields` for large relations; `ManyToMany` fields get a searchable checklist by default.
- **No `GenericTabularInline`.** djugular has no `contenttypes`.
- **It isn't for your visitors.** That's Django's advice too, but here you'll meet the limit sooner. When an option isn't enough, write a view.
