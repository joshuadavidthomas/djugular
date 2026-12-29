# Models, Queries, Migrations, and SQLite

Open when defining `djugular.hemorm.Model` structs, writing queries, adding `before_save` hooks, running `bloodline` migrations, or configuring SQLite and `bloodbank` backups.

## Defining Models

Every model struct derives `djugular.hemorm.Model` and starts with `id: i64 = 0`:

```blood
@derive(Copy, Eq, Show, djugular.hemorm.Choices)
pub enum Status { Unexplained, Explained }

@derive(djugular.hemorm.Model)
@djugular.hemorm.Model(ordering: "-explained_at", display: "title", unique_together: "reporter,title")
pub struct Incident {
    id: i64 = 0
    @djugular.hemorm.Model(max_length: 200) title: str
    report: str = ""
    status: Status = .Unexplained
    screams: i64 = 0
    explained_at: Option<std.time.Timestamp> = .None
    @djugular.hemorm.Model(on_delete: .Cascade) reporter: djugular.hemorm.ForeignKey<djugular.auth.User>
    @djugular.hemorm.Model(on_delete: .SetNull) witness: Option<djugular.hemorm.ForeignKey<djugular.auth.User>> = .None
    weapons: djugular.hemorm.ManyToMany<Weapon> = djugular.hemorm.many()
}
```

Field options in `@djugular.hemorm.Model(..)`: `max_length`, `unique`, `index`, `column`, `kind` (`.Email`, `.Url`, `.Slug`, `.Image`, `.File`), `on_delete` (required on a `ForeignKey`: `.Cascade`, `.Protect`, `.Restrict`, `.SetNull`, `.DoNothing`), `auto_now`, `auto_now_add`, `include`, `label`, `help_text`, `blank`, `editable`, and `secret` (kept out of templates, the admin and vitals). For one-to-one, use a `ForeignKey` with `unique: true`.

## Querying and Mutations

- **Create:** `Incident.create(.{ title: "Dock", reporter: user.key() })?` (never on a filtered `QuerySet`).
- **Update:** `Incident.objects().filter { i => i.id.eq(id) }.update { i => [i.status.set(.Explained), i.screams.add(1)] }?` or mutate a loaded struct and call `row.save()?`.
- **Delete:** `Incident.objects().filter { i => i.id.eq(id) }.delete()?` (unfiltered `delete()` is refused).
- **Single row or 404:** `djugular.get_object_or_404(Incident.objects().filter { i => i.id.eq(id) })?`.
- **Relations:** always preload with `.select_related { i => i.reporter }` (SQL JOIN) or `.prefetch_related` before reading in loops or templates. Access via `incident.reporter.get()?`.
- **Transactions:** wrap multi-step writes in `djugular.hemorm.atomic(|| { ... })?`. Never call blocking `capillary.send` inside an atomic block on SQLite; use `capillary.send_later` instead.
- **Validation hooks:** add `hooks: true` to `@djugular.hemorm.Model(..)` and implement `before_save` to tidy or refuse a row. It runs on `create`, `bulk_create` and `save`, not on `update` or from the admin, so `morgue` refuses a writable `ModelAdmin` for such a model unless it sets `skip_hooks: true`.

## Migrations (`bloodline`)

Each app's `App` struct lists `models: [...]` and `migrations: camp.migrations.all()`.

```sh
blood run -- makemigrations [app]   # diff models against migrations and write files
blood run -- migrate [app] [name]   # apply pending migrations (djugular.auth.manage() also makes permissions)
blood run -- showmigrations [app]   # list applied/unapplied migrations
blood run -- sqlmigrate app name    # preview SQL without running it
```

- Set `installed: true` on reusable third-party apps so downstream `makemigrations` ignores them.
- In tests, prefer `djugular.testing.create_tables()?` (or `djugular.hemorm.create_tables([...])?`) against `djugular.hemorm.Memory` for instant setup, or `djugular.bloodline.migrate_all(apps)?` when testing migrations specifically.

## SQLite in Production and `bloodbank`

- Provide `sql.sqlite.Open("camp.db", readers: 4)` + `djugular.hemorm.Sql`. SQLite uses WAL mode with multiple readers and one writer; keep transactions short.
- `djugular.bloodbank` keeps Litestream-style continuous copies. Provide `djugular.bloodbank.Backups("camp.db", to: .S3(bucket))` **before** `sql.sqlite.Open(..)` (it fetches the newest copy if the file is missing), and `djugular.bloodbank.Copying` after the database (`runserver`'s `djugular.Background`; `manage()` refuses `runserver` with `Backups` and no `Copying`). `to:` is `.S3(bucket)`, `.Folder(path)` or `.Nowhere`. Or call `djugular.bloodbank.restore_if_missing(path, .{ to: .S3(bucket) })?` before `provide`.
- Commands: `blood run -- backups` and `blood run -- transfusion /data/camp.db [--at <utc>] [--if-missing]`, from `if djugular.bloodbank.manage()? { return }`, the first `manage` in the body.
