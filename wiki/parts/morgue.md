# morgue

The admin: Django's `contrib.admin`.

## In the framework today

Built in `src/djugular.morgue/` as an opt-in sibling package (`ModelAdmin`, `Registered([...])`, `auth_admins()`, `capillary_admins()`, `api_admins()`, `manage()`, shipping templates and static assets via `App.templates`/`App.static_assets`), wired into [the example site](../../examples/camp/main.blood), with [docs/morgue.md](../../docs/morgue.md) type-checking against the real package. Tested on SQLite and PostgreSQL.

## Direction

Josh [agreed to the name](../sources/2026-12-23-josh-more-names.md#what-josh-decided) and [approved the reviewed plan](../sources/2026-12-26-josh-morgue.md#what-josh-decided):

- The site is at `/admin/` (or any mount path), and `ModelAdmin` and its options keep Django's names.
- Own clean Jinja templates, CSS and vanilla JS under Django's admin template names. `admin/base.html` links via `static("admin/admin.css")` and `static("admin/admin.js")`, and djugular indexes those built-in assets automatically alongside `static_dirs` (so the admin stays styled out of the box with `debug` on or off without running `collectstatic`, while `static_dirs` can override them and `collectstatic` exports them too). Mount-prefix discovery uses `autocomplete` instead of the removed `<admin>/static/{file}` route ([source](../sources/2026-12-27-josh-static-files.md)).
- Superuser-only privilege management (`is_superuser`, `is_staff`, `groups`, `user.permissions`, `Group.permissions`, and editing/deleting/acting on superuser accounts), enforced as an invariant even if a project replaces `User`'s or `Group`'s `ModelAdmin`.
- `morgue.check()` refuses writable registration of a `hooks: true` model unless `skip_hooks: true` is set.

## What Blood changes

- **`ModelAdmin` is data, not a class.** Blood can't keep functions that use the database in a struct, and `Config(settings)` has to stay shareable across workers (so `ModelInfo` and `ModelAdmin` can't hold function pointers either). There is no `save_model`, `get_queryset` or `has_add_permission` to override. [A rule around `hemorm.Db`](hemorm.md#what-replaces-inheritance) handles row visibility and write checks (letting `Session` and `User` through so `/admin/login/` still works); `added_by` records the creator on add and stays read-only on change; `can_add`/`can_change`/`can_delete` handle read-only or append-only models; `action` takes typed `hemorm.Set<M>` updates with optional `.only(q)`; custom columns name a `templatelet.Filter`; and `links` jump to ordinary views (with `{id}` for per-row links).
- **`before_save` doesn't run from the admin.** Because `morgue` works from `ModelInfo` rather than the struct type, `hemorm.Hooks.before_save` runs only on typed `Model.create`, `Model.bulk_create` and `Model.save`, not on `update` or from the admin. `intake` field validation, `unique`, `unique_together`, database constraints and all `hemorm.Db` layers still run.

## What the reviews changed

Astra and Gemini Neon reviewed [docs/morgue.md](../../docs/morgue.md) against the real codebase ([source](../sources/2026-12-26-josh-morgue.md)):

- **Delete cascades vs row rules:** checking the transitive `Cascade`/`Protect`/`Restrict` graph with `everything: true` and refusing deletion (without revealing details) if any hidden related row would be cascaded or protects the parent.
- **Superuser privilege invariant:** covering `is_staff`, `groups`, `user.permissions`, `Group.permissions`, delete, add, actions, `list_editable` and `ModelAdmin` overrides, plus renewing the session when changing your own password.
- **`mail.Waiting` retry:** populating `Waiting.address` in `send_later`, switching `later.blood` from a 24h `created_at` cutoff to a retry-count cutoff (preserving `Date`/`Message-ID`), and scoping `"Try sending again"` via `Action.only(w.state.eq("gave up"))`.
- **Relation integrity:** validating submitted `ForeignKey`/`ManyToMany` IDs through scoped `hemorm.Db` queries, preserving hidden `ManyToMany` links on save, and scoping inline updates/deletes to `WHERE id = ? AND <key> = <parent.id>`.
- **Startup checks (`morgue.check()`):** also checking missing `Column.filter`, unregistered models, omitted required fields on Add forms, `Admin` mounted without `djugular.morgue.app()`, non-text `search_fields` (which break `UPPER()` on PostgreSQL), `secret` in `display` or `Action`, and `hooks: true` without `skip_hooks: true`.
- **Fixes:** `djugular.auth.app()` listed before `djugular.morgue.app()` for PostgreSQL `create_tables()`, `Weapon` given `search_fields` in the opening example, `hemorm.md` contradiction removed, and `Query.written` matching `q.columns`.

## What it asks of the other parts

- **hemorm:** `secret`, `auto_now`, `auto_now_add` on `FieldOptions` and `hooks` on `ModelInfo` (rejecting `secret` in `display`), `Query.written` matching `q.columns`, a scoped dynamic query/write/M2M/date-bucket API on `ModelInfo` routing through `hemorm.Db.run`, and helpers reading `Set<M>`/`Q<M>` for `Action`.
- **intake:** a public dynamic field/form/prefix API reusing `Field.checked`, `Field.input` (defaulting unlimited `Str` to `<textarea>`), and `check_unique`.
- **mail:** `Waiting.address` populated in `send_later`, retry-count cap in `later.blood`, and `Waiting` registered in `mail.app().admin`.
- **djugular:** `App.admin`, `Configuration.admins()`, `render_first` + `admin/` fallback templates, per-request cached user permissions on `Visit`, and mount-prefix discovery.

## Open

- **Is an admin without functions enough?** Limiting rows by who is asking was the big gap, and [a rule](../../docs/morgue.md#limit-who-sees-which-rows) fills it. A rule that narrows only updates and deletes would let people see a row and not change it, but the admin wouldn't know to hide the Save button.
- **Overriding `admin/change_form.html` globally while extending the built-in one:** works today for `admin/base_site.html` extending `admin/base.html` and for per-model overrides (`admin/camp/incident/change_form.html` extending `admin/change_form.html`), while self-extending the same filename still waits on [templatelet](templatelet.md#open).
