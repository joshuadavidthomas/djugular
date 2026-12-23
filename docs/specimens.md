# Sample rows

> [!WARNING]
> `Incident.specimen(1)` works. `djugular.specimens.create` isn't built yet, and neither are users.

A specimen is a made-up row, for a test that needs one and doesn't care what's in it. Every model has them, by number:

```blood
test "a specimen has everything it needs" {
    let incident = Incident.specimen(1)
    assert incident.title == "title 1"
    assert incident.status == .Unexplained
}
```

Specimen 1 is the same every time, so a test that fails will fail again. Two specimens with different numbers differ in every field that has to be unique.

It isn't saved, and making one doesn't touch the database.

## Say what matters

Fill in the fields the test is about, and leave the rest to the specimen:

```blood
fn loud_night(n: u64) -> Incident {
    Incident { title: "Blood in the boathouse", screams: 12, ..Incident.specimen(n) }
}
```

## Save one

```blood
test "only explained incidents are on the noticeboard" {
    provide { hemorm.Memory } {
        hemorm.create_tables([djugular.auth.User.model(), Weapon.model(), Incident.model()])?
        let _ = djugular.specimens.create(Incident.specimen(1))?
        let _ = djugular.specimens.create(Incident { status: .Explained, ..Incident.specimen(2) })?

        assert Incident.objects().filter { i => i.status.eq(.Explained) }.count()? == 1
    }
}
```

An incident needs a reporter. `djugular.specimens.create` makes a specimen for each foreign key you left blank, and saves it first. To choose the reporter yourself, set the key:

```blood
fn three_reports(robin: djugular.auth.User) needs { hemorm.Db } fails { hemorm.Error } {
    for n in 1u64..4 {
        let _ = djugular.specimens.create(Incident { reporter: robin.key(), ..Incident.specimen(n) })?
    }
}
```

## What's in one

A field with a default keeps it. The others get:

| Type | In specimen 1 |
|---|---|
| `str` | The field's name and the number, such as `title 1`. The name is shortened to fit `max_length` |
| `str` with a `kind` | One that passes its check, such as `email-1@example.com` or `slug-1` |
| `i64` and other numbers | `1` |
| `bool` | `false` |
| `std.time.Timestamp` | Midnight on Friday 13 June 1980, in UTC |
| An enum that derives `hemorm.Choices` | The first one |
| `Option<T>` | `.None` |
| `hemorm.ForeignKey<T>` | Blank, until it's saved |

`djugular.auth.User` has specimens too. They have no password, so log one in with [`client.login`](testing.md#test-the-whole-site).
