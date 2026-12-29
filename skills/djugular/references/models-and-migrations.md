# Models, Queries, Migrations, and SQLite

Open when defining `djugular.hemorm.Model` structs, writing queries, adding `before_save` hooks, running `bloodline` migrations, or configuring SQLite / `bloodbank`.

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

Field options in `@djugular.hemorm.Model(...)`: `max_length`, `unique: true`, `index: true`, `secret: true` (redacted from admin, vitals, and logs), `kind: .Email | .Url | .Slug | .Image | .File`, `on_delete: .Cascade | .Protect | .SetNull`, `label`, `help_text`.

## Querying and Mutations

- **Create:** `Incident.create(.{ title: "Dock", reporter: user.key() })?` (never on a filtered `QuerySet`).
- **Update:** `Incident.objects().filter { i => i.id.eq(id) }.update { i => [i.status.set(.Explained), i.screams.add(1)] }?` or mutate a loaded struct and call `row.save()?`.
- **Delete:** `Incident.objects().filter { i => i.id.eq(id) }.delete()?` (unfiltered `delete()` is refused).
- **Single row or 404:** `djugular.get_object_or_404(Incident.objects().filter { i => i.id.eq(id) })?`.
- **Relations:** always preload with `.select_related { i => i.reporter }` (SQL JOIN) or `.prefetch_related` before reading in loops or templates. Access via `incident.reporter.get()?`.
- **Transactions:** wrap multi-step writes in `djugular.hemorm.atomic(|| { ... })?`. Never call blocking `capillary.send` inside an atomic block on SQLite; use `capillary.send_later` instead.
- **Validation hooks:** add `hooks: true` on `@djugular.hemorm.Model(...)` and implement `before_save` for pure row normalization/refusal. Note that `morgue` rejects writable `ModelAdmin` on `hooks: true` models unless `skip_hooks: true` is set explicitly.

## Migrations (`bloodline`)

Each app's `App` struct lists `models: [...]` and `migrations: camp.migrations.all()`.

```sh
blood run -- makemigrations [app]   # diff models against migrations and write files
blood run -- migrate [app] [name]   # apply pending migrations + sync auth permissions
blood run -- showmigrations [app]   # list applied/unapplied migrations
blood run -- sqlmigrate app name    # preview SQL without running it
```

- Set `installed: true` on reusable third-party apps so downstream `makemigrations` ignores them.
- In tests, prefer `djugular.testing.create_tables()?` (or `djugular.hemorm.create_tables([...])?`) against `djugular.hemorm.Memory` for instant setup, or `djugular.bloodline.migrate_all(apps)?` when testing migrations specifically.

## SQLite in Production and `bloodbank`

- Provide `sql.sqlite.Open("camp.db", readers: 4)` + `djugular.hemorm.Sql`. SQLite uses WAL mode with multiple readers and one writer; keep transactions short.
- Continuous Litestream-compatible backups live in the opt-in `djugular.bloodbank` package (add its `Dep`). Provide `djugular.bloodbank.Backups("camp.db", .{ to: .S3(bucket) })` **before** `sql.sqlite.Open(...)` and `djugular.bloodbank.Copying` after `djugular.hemorm.Sql` (it's `runserver`'s `djugular.Background`; `manage()` refuses `runserver` with `Backups` but no `Copying`), or call `djugular.bloodbank.restore_if_missing(path, opts)?` before `provide`.
- CLI commands: `blood run -- backups` and `blood run -- transfusion /data/camp.db [--at <utc> | --if-missing]`, run by `if djugular.bloodbank.manage()? { return }` before `djugular.manage()?`.
