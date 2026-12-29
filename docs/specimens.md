# Sample rows

specimens makes sample rows for tests, so you can save an incident without building its counselor and cabin by hand.

`M.specimen(n)` comes with `@derive(djugular.hemorm.Model)`. The helpers that save rows (`djugular.specimens.create` and `djugular.specimens.tray`) are in the `djugular.specimens` package, so add `Dep { name: "djugular.specimens", caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio] }` to `deps` (or `test_deps`) in your site's `package.blood`.

## Unsaved deterministic rows

Every `@derive(djugular.hemorm.Model)` generates `M.specimen(n: u64)`:

```blood
test "a specimen has everything it needs" {
    let incident = Incident.specimen(1)
    assert incident.title == "title 1"
    assert incident.status == .Unexplained
}
```

Specimen `1` is the same every time, and different numbers produce different values in every `unique` and `unique_together` field. Building one never touches the database.

Override the fields your test cares about with struct update syntax:

```blood
fn loud_night(n: u64) -> Incident {
    Incident { title: "Blood in the boathouse", screams: 12, ..Incident.specimen(n) }
}
```

## Save one or a batch with a `Tray`

Create a local `djugular.specimens.tray()` in your test. Each tray keeps its own counter (`1, 2, 3, ...`) with no global state, so parallel tests stay deterministic:

```blood
test "only explained incidents are on the noticeboard" {
    provide { djugular.Host, djugular.hemorm.Memory } {
        djugular.hemorm.create_tables([djugular.auth.User.model(), Weapon.model(), Incident.model()])?
        let tray = djugular.specimens.tray()
        let _ = tray.create_one<Incident>()?
        let _ = tray.create(Incident { status: .Explained, ..tray.build<Incident>() })?

        assert Incident.objects().filter { i => i.status.eq(.Explained) }.count()? == 1
    }
}
```

An incident needs a `reporter`. `tray.create` saves a specimen for every blank non-null `ForeignKey<T>` inside a transaction (`djugular.hemorm.atomic`), leaving `Option<ForeignKey<T>>` fields as `.None`. If an auto-generated parent collides with an existing `unique` row, `tray` advances its counter and retries. If the row you passed in fails, the transaction rolls back so no orphan parents stay behind.

For a quick one-liner without a `Tray`, `djugular.specimens.create(row)?` uses a fresh tray starting at `1001` so it won't collide with manually saved `specimen(1)` rows:

```blood
fn one_incident() -> Incident needs { djugular.hemorm.Db } fails { djugular.hemorm.Error } {
    djugular.specimens.create(Incident.specimen(1))?
}
```

## Share parents and create batches

Use `create_many` for plain batches, `create_many_with` to customize each row in place, or `tray.share(row)?` to reuse one saved parent across many rows instead of creating N parents:

```blood
fn ten_reports(mut tray: djugular.specimens.Tray, robin: djugular.auth.User) -> Vec<Incident> needs { djugular.hemorm.Db } fails { djugular.hemorm.Error } {
    tray.create_many_with<Incident>(10) { mut row, _ =>
        row.reporter = robin.key()
        row.status = .Explained
    }?
}
```

`tray.share(robin)?` pins an already-saved row so later blank non-null `ForeignKey<User>` fields reuse `robin.key()`. It refuses unsaved (`id == 0`) rows and skips `unique: true` foreign keys. Use `tray.share_column(table, col, id)` to pin one column (such as `reporter_id` without pinning `reviewer_id`), and `tray.unshare<User>()` to clear it.

`tray.attach(mut incident.weapons, 2)?` creates two `Weapon` specimens and attaches them to a saved row's `ManyToMany` field. Presets are plain Blood functions taking `mut tray`, so they can declare any `needs` and batch with comprehensions:

```blood
fn armed_incident(mut tray: djugular.specimens.Tray, weapons: u64) -> Incident needs { djugular.hemorm.Db } fails { djugular.hemorm.Error } {
    let row = tray.create(Incident { status: .Explained, ..tray.build<Incident>() })?
    let _ = tray.attach(mut row.weapons, weapons)?
    row
}
```

Active-path cycle detection stops required foreign-key cycles (such as `A -> B -> A`) with a clear error while still allowing sibling keys to the same table (`reporter` and `reviewer`). Call `tray.limit(n)` to change the per-call row cap (default `100`), and `tray.created()` to check how many rows the tray has saved.

## Auth helpers

`Tray` creates active users without running Argon2 (log them in with [`djugular.auth.login_client`](testing.md#test-the-whole-site)), plus `user_with_password` when you need a real password login:

| Helper | User created |
|---|---|
| `tray.user()?` | Active regular `djugular.auth.User` |
| `tray.staff()?` | Active staff user (`is_staff: true, is_superuser: false`) |
| `tray.superuser()?` | Active superuser (`is_staff: true, is_superuser: true`) |
| `tray.user_with_password("secret")?` | Active user with a hashed password (`needs { djugular.hemorm.Db, std.sys.Random, djugular.Configuration }`) |

## What's in a specimen

A field with a default keeps it, unless it is `unique: true` or part of `unique_together`, in which case it varies with `n`. Otherwise:

| Type | In specimen `1` |
|---|---|
| `str` | `"title 1"`, shortened to fit `max_length` when set |
| `str` with `kind: .Email` / `.Url` / `.Slug` | `"email-1@example.com"`, `"https://example.com/1"`, `"slug-1"` (shortened to fit `max_length`) |
| `i64`, `i32`, `i16` | `1` |
| `f64` | `1.0` |
| `bool` | `false` |
| `std.time.Timestamp` | Midnight on Friday 13 June 1980, UTC |
| An enum deriving `djugular.hemorm.Choices` | The first variant |
| `Option<T>` | `.None` |
| `djugular.hemorm.ForeignKey<T>` | Blank (`id == 0`), until saved by `specimens` |
| `djugular.hemorm.ManyToMany<T>` | Empty |
