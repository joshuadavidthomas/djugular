# morgue

The admin: Django's `contrib.admin`.

## In the framework today

Nothing is built yet. [docs/morgue.md](../../docs/morgue.md) has the reworked plan, ready for Josh to read before any code is written.

## Direction

Josh [agreed to the name](../sources/2026-12-23-josh-more-names.md#what-josh-decided). The site is still at `/admin/`, and `ModelAdmin` and its options keep Django's names.

It was originally planned for after the first version, and is now the last of [the seven steps](../roadmap.md#now-the-reviews-seven-steps). Its docs are reworked before writing any code.

## What Blood changes

Proposed in [docs/morgue.md](../../docs/morgue.md):

- **`ModelAdmin` is data, not a class.** Blood can't keep functions that use the database in a struct, and `Config(settings)` has to stay shareable across workers (so `ModelInfo` and `ModelAdmin` can't hold function pointers either). There is no `save_model`, `get_queryset` or `has_add_permission` to override. [A rule around `hemorm.Db`](hemorm.md#what-replaces-inheritance) handles row visibility and write checks (letting `Session` and `User` through so `/admin/login/` still works); `added_by` records the creator on add and stays read-only on change; `can_add`/`can_change`/`can_delete` handle read-only or append-only models; `action` takes typed `hemorm.Set<M>` updates; custom columns name a `templatelet.Filter`; and `links` jump to ordinary views (with `{id}` for per-row links).
- **`before_save` doesn't run from the admin.** Because `morgue` works from `ModelInfo` rather than the struct type, `hemorm.Hooks.before_save` runs only on typed `Model.create` and `Model.save`, not on `update` or from the admin. `intake` field validation, `unique`, `unique_together`, database constraints and all `hemorm.Db` layers still run.
- **Startup checks.** `runserver` checks every `ModelAdmin` before starting — bad field names, `secret` or `ManyToMany` fields where they can't go, both `fields` and `fieldsets`, `autocomplete_fields` targeting a model without `search_fields`, wrong-model actions, non-`Timestamp` `date_hierarchy`, and non-`User` `added_by`.
- **Built-in registrations.** `djugular.auth.app()` registers `User` (with password creation/change pages and a guard stopping non-superusers from editing superusers or granting `is_superuser`) and `Group`. `djugular.mail.app()` registers `Waiting` read-only with "Try sending again" and "Delete selected", answering [mail's open question](mail.md#open). A later `ModelAdmin` for the same model replaces an earlier one.
- **Own login and assets.** `Admin` has `/admin/login/`, `/admin/logout/` and `/admin/password_change/` and needs only `djugular.Web` (no mailer). It serves its own Jinja templates (under Django's admin template names via `templatelet.Fallback`) and its own stylesheet and script, so it works with `debug` on or off before `collectstatic` exists, with no jQuery or Django template tags.

## What it asks of the other parts

- **hemorm** needs `FieldOptions` to record `secret`, `auto_now` and `auto_now_add`; a dynamic query API on `ModelInfo` that sends real `hemorm.Query` values through `hemorm.Db.run` (so `OwnSightings`, `Buried` and `Alarm` apply to every admin read, search, filter, autocomplete, inline, action and delete); and a helper to read `hemorm.Set<M>` for `morgue.action`. `morgue` matches fields by either field name or column name, because `Field.name()` returns `reporter_id` for a foreign key.
- **djugular** needs `App.admin` and `Configuration.admins()` in `src/djugular/project.blood` and `config.blood`, plus `templatelet.Fallback` wired for `admin/` templates in `response.blood`.
- **intake** already has field validation and Django's error wording; `morgue` builds dynamic forms from `ModelInfo` reusing `intake`'s checks and widgets (plus a searchable checklist/autocomplete for `ManyToMany`).

## Open

- **Is an admin without functions enough?** Limiting rows by who is asking was the big gap, and [a rule](../../docs/morgue.md#limit-who-sees-which-rows) fills it. A rule that narrows only updates and deletes would let people see a row and not change it, but the admin wouldn't know to hide the Save button.
- **Django's templates and CSS:** proposed in [docs/morgue.md](../../docs/morgue.md) to write our own clean Jinja templates, CSS and vanilla JS under Django's template names, rather than porting Django's templates and jQuery.
- **Overriding `admin/change_form.html` globally while extending the built-in one:** works today for `admin/base_site.html` extending `admin/base.html` and for per-model overrides (`admin/camp/incident/change_form.html` extending `admin/change_form.html`), while self-extending the same filename still waits on [templatelet](templatelet.md#open).
