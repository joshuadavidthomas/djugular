# Sample rows

specimens is made-up rows for tests that need saved records without hand-building every parent foreign key.

## Unsaved deterministic rows

Every `@derive(hemorm.Model)` generates `M.specimen(n: u64)` automatically:

```blood
test "a specimen has everything it needs" {
    let incident = Incident.specimen(1)
    assert incident.title == "title 1"
    assert incident.status == .Unexplained
}
```

Specimen `1` is the same every time, and specimens with different numbers differ in every `unique` and `unique_together` field. Making one never touches the database.

Override only the fields your test cares about using Blood's struct update syntax:

```blood
fn loud_night(n: u64) -> Incident {
    Incident { title: "Blood in the boathouse", screams: 12, ..Incident.specimen(n) }
}
```

## Save one or a batch with a `Tray`

Create a local `djugular.specimens.tray()` in your test. Each tray has its own monotonic counter (`1, 2, 3, ...`) with zero global state, so parallel tests stay deterministic:

```blood
test "only explained incidents are on the noticeboard" {
    provide { djugular.Host, hemorm.Memory } {
        hemorm.create_tables([djugular.auth.User.model(), Weapon.model(), Incident.model()])?
        let tray = djugular.specimens.tray()
        let _ = tray.create_one<Incident>()?
        let _ = tray.create(Incident { status: .Explained, ..tray.build<Incident>() })?

        assert Incident.objects().filter { i => i.status.eq(.Explained) }.count()? == 1
    }
}
```

An incident needs a `reporter`. `tray.create` recursively creates and saves a specimen for every blank non-null `ForeignKey<T>` inside a transaction (`hemorm.atomic`), leaving `Option<ForeignKey<T>>` fields as `.None`. If an auto-generated parent hits a `unique` collision with an existing row, `tray` advances and retries cleanly; if the row you passed in fails, the whole transaction rolls back with no orphan parents left behind.

For a quick one-liner without a `Tray`, `djugular.specimens.create(row)?` uses a fresh tray starting at `1001` so it won't collide with manually saved `specimen(1)` rows:

```blood
fn one_incident() -> Incident needs { hemorm.Db } fails { hemorm.Error } {
    djugular.specimens.create(Incident.specimen(1))?
}
```

## Share parents and create batches

Use `create_many` for plain batches, `create_many_with` to customize each row in place, or `tray.share(row)?` to reuse one saved parent across many rows instead of creating N parents:

```blood
fn ten_reports(mut tray: djugular.specimens.Tray, robin: djugular.auth.User) -> Vec<Incident> needs { hemorm.Db } fails { hemorm.Error } {
    tray.create_many_with<Incident>(10) { mut row, _ =>
        row.reporter = robin.key()
        row.status = .Explained
    }?
}
```

- **`tray.share(robin)?`** pins an already-saved row so subsequent blank non-null `ForeignKey<User>` fields reuse `robin.key()` (refuses unsaved `id == 0` rows, and skips `unique: true` foreign keys). Use `tray.share_column(table, col, id)` to pin one specific FK column (e.g. `reporter_id` without pinning `reviewer_id`), and `tray.unshare<User>()` to clear it.
- **`tray.attach(mut incident.weapons, 2)?`** creates 2 `Weapon` specimens and attaches them to a saved row's `ManyToMany` field.
- **Presets** are plain Blood functions taking `mut tray` (so they can declare any `needs` and batch with comprehensions):

```blood
fn armed_incident(mut tray: djugular.specimens.Tray, weapons: u64) -> Incident needs { hemorm.Db } fails { hemorm.Error } {
    let row = tray.create(Incident { status: .Explained, ..tray.build<Incident>() })?
    let _ = tray.attach(mut row.weapons, weapons)?
    row
}
```

- **Graph safety:** active-path cycle detection catches required FK cycles (e.g. `A -> B -> A`) with a clear error while allowing sibling FKs to the same table (`reporter` and `reviewer`). `tray.limit(n)` bounds auto-generated rows per call (default `100`), and `tray.created()` reports how many rows the tray has saved.

## Auth helpers

`Tray` includes active user helpers that don't require password hashing (log them in with [`client.login`](testing.md#test-the-whole-site)), plus `user_with_password` when you need a real Argon2 login:

- `tray.user()?` — active regular `djugular.auth.User`
- `tray.staff()?` — active staff user (`is_staff: true, is_superuser: false`)
- `tray.superuser()?` — active superuser (`is_staff: true, is_superuser: true`)
- `tray.user_with_password("secret")?` — active user with a hashed password (`needs { hemorm.Db, std.sys.Random, djugular.Configuration }`)

## What's in a specimen

A field with a default keeps it, unless it is `unique: true` or part of `unique_together` (in which case it varies with `n`). Otherwise:

| Type | In specimen `1` |
|---|---|
| `str` | `"title 1"` — shortened to fit `max_length` when set |
| `str` with `kind: .Email` / `.Url` / `.Slug` | `"email-1@example.com"`, `"https://example.com/1"`, `"slug-1"` (shortened to fit `max_length`) |
| `i64`, `i32`, `i16` | `1` |
| `f64` | `1.0` |
| `bool` | `false` |
| `std.time.Timestamp` | Midnight on Friday 13 June 1980, UTC |
| An enum deriving `hemorm.Choices` | The first variant |
| `Option<T>` | `.None` |
| `hemorm.ForeignKey<T>` | Blank (`id == 0`), until saved by `specimens` |
| `hemorm.ManyToMany<T>` | Empty |
