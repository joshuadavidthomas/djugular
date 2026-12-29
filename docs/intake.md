# Forms

intake is forms. A form is a struct with the fields a person fills in. intake shows it, checks what comes back, and gives you the struct when it's right.

## Define a form

```blood
@derive(djugular.intake.Form)
pub struct WaiverForm {
    @djugular.intake.Form(max_length: 100) name: str
    @djugular.intake.Form(kind: .Email, help_text: "We'll only write to them once.") next_of_kin: str
    @djugular.intake.Form(widget: .Textarea) last_words: str
    can_swim: bool = false
}
```

Every field is required unless its type is `Option<T>` or `bool`. A field's default is what a blank form starts with.

| Type | Input |
|---|---|
| `str` | Text |
| `i64`, `i32`, `i16`, `f64` | Number |
| `bool` | Checkbox |
| `std.time.Timestamp` | Date and time, in UTC |
| An enum that derives `djugular.hemorm.Choices` | Menu. `StillMissing` is shown as "Still Missing" |
| `djugular.hemorm.ForeignKey<T>` | Menu, with [the choices you give it](#choose-from-rows) |

Options go in `@djugular.intake.Form(..)`: `label`, `help_text`, `min_length`, `max_length`, `min`, `max`, `kind` (`.Email`, `.Url` or `.Slug`) and `widget`: `.Text`, `.Textarea`, `.Password`, `.Hidden`, `.Checkbox`, `.Select`, `.Radio`, `.Number`, `.Date` or `.DateTime`.

Spaces around what somebody typed are taken off, except in a `.Password`.

## Show it and check it

One view shows the form, and another takes what was posted:

```blood
@derive(djugular.Views)
pub service Waiver {
    @http.get(path: "/waiver/")
    fn show() -> http.Response fails { djugular.Error, djugular.hemorm.Error }
    @http.post(path: "/waiver/")
    fn send() -> http.Response fails { djugular.Error, djugular.hemorm.Error }
}

@derive(djugular.templatelet.Context)
struct WaiverPage { form: djugular.intake.Bound<WaiverForm> }

pub layer WaiverViews: Waiver needs { djugular.Web, djugular.capillary.Mailer } {
    fn show() -> http.Response fails { djugular.Error, djugular.hemorm.Error } {
        djugular.render("waiver.html", WaiverPage { form: WaiverForm.blank() })?
    }

    fn send() -> http.Response fails { djugular.Error, djugular.hemorm.Error } {
        let form = WaiverForm.bind(djugular.Request.post())
        match form.clean() {
            .Some(data) => {
                djugular.capillary.send_later(.{
                    to: ["office@example.com"]
                    subject: "Waiver: ${data.name}"
                    body: data.last_words
                })?
                djugular.redirect("/cabins/")
            }
            .None => djugular.render("waiver.html", WaiverPage { form })?
        }
    }
}
```

| Make a form | For |
|---|---|
| `WaiverForm.blank()` | An empty form |
| `WaiverForm.initial(WaiverForm { .. })` | A form filled in already, such as for editing |
| `WaiverForm.bind(djugular.Request.post())` | Checking what was posted |

`clean` gives you a `WaiverForm` or nothing. When it's nothing, `form` holds what was typed and what was wrong, so rendering it again shows both.

## Put it in a template

```html
<form method="post">
  {{ csrf_input }}
  {{ form }}
  <button>Sign</button>
</form>
```

`{{ form }}` is the whole form, in the same HTML Django writes. The one exception is a date and time, which gets the browser's own picker. For more control, use the same names as in Django:

```html
{{ form.non_field_errors }}
{{ form.next_of_kin.label_tag }}
{{ form.next_of_kin }}
{{ form.next_of_kin.help_text }}
{{ form.next_of_kin.errors }}
```

Loop over `form` to do the same to every field. `form.hidden_fields` and `form.visible_fields` have the two kinds apart. Each field also has `label`, `name`, `value`, `id_for_label` and `is_hidden`.

`help_text` is HTML, as in Django, so don't put anything in it that a visitor wrote.

## Add your own checks

Use `clean_with` for a check that needs more than one field, or the database:

```blood
fn sign_up() -> http.Response needs { djugular.Web } fails { djugular.Error, djugular.hemorm.Error } {
    let form = SignUpForm.bind(djugular.Request.post())
    let checked = form.clean_with(|data, mut errors| {
        if data.password != data.again { errors.add("again", "The passwords don't match.") }

        let taken = User.objects().filter { u => u.email.eq(data.email) }.exists()?
        if taken { errors.add("email", "Somebody already uses this address.") }
    })?
    match checked {
        .Some(data) => djugular.redirect("/welcome/?name=${data.email}")
        .None => djugular.render("sign_up.html", SignUpPage { form })?
    }
}
```

It runs once every field is right on its own. Use `""` as the name for an error about the whole form. If you find something wrong later, such as when saving, use `form.add_error`.

## Forms for a model

Write a struct with the fields people may change, and tell it which model they belong to:

```blood
@derive(djugular.intake.Form)
pub struct IncidentForm {
    title: str
    report: str
}

fn update(id: i64) -> http.Response needs { djugular.Web } fails { djugular.Error, djugular.hemorm.Error } {
    let incident = djugular.get_object_or_404(Incident.objects().filter { i => i.id.eq(id) })?
    let form = IncidentForm.bind(djugular.Request.post()).row(incident)
    match form.clean_unique()? {
        .Some(data) => {
            incident.title = data.title
            incident.report = data.report
            incident.save()?
            djugular.redirect("/incidents/${incident.id}/")
        }
        .None => djugular.render("camp/form.html", FormPage { form })?
    }
}
```

| Use | For |
|---|---|
| `form.row(incident)` | Changing a row you have |
| `form.model(Incident.model())` | A new one |

Both take the label, help text, length and kind from the model's field with the same name, so you don't write them twice. A field with `blank: true` isn't required.

`clean_unique` also looks in the database for another row with the same value in a `unique` field, or the same set in `unique_together`. `clean_with` does it too. `clean` can't, because it doesn't use the database.

There's no way to ask for every field. When you add `killer` to `Incident`, nobody can fill it in until you put it in a form.

## Choose from rows

A menu of rows needs the rows:

```blood
fn night_watch() -> djugular.intake.Bound<NightWatchForm> needs { djugular.hemorm.Db } fails { djugular.hemorm.Error } {
    let form = NightWatchForm.blank()
    form.choices("counselor", User.objects().filter { u => u.is_active.eq(true) }.all()?)
    form
}
```

Only counselors who are still active are in this one. Each is shown by its model's `display` field. Anything not in the list is refused, so give the form its choices before you `clean` it.
