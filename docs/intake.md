# Forms

> [!WARNING]
> This describes intake as it should be. None of it is built yet.

intake is forms. A form is a struct with the fields a person fills in. intake shows it, checks what comes back, and gives you the struct when it's right.

## Define a form

```blood
@derive(intake.Form)
pub struct ContactForm {
    @intake.Form(max_length: 100) name: str
    @intake.Form(kind: .Email, help_text: "We'll only use this to reply.") email: str
    @intake.Form(widget: .Textarea) message: str
    copy_me: bool = false
}
```

Every field is required unless its type is `Option<T>` or `bool`.

| Type | Input |
|---|---|
| `str` | Text |
| `i64`, `f64` | Number |
| `bool` | Checkbox |
| `std.time.Timestamp` | Date and time |
| An enum that derives `hemorm.Choices` | Menu |
| `hemorm.ForeignKey<T>` | Menu, with [the choices you give it](#choose-from-rows) |

Options go in `@intake.Form(..)`: `label`, `help_text`, `min_length`, `max_length`, `min`, `max`, `kind` (`.Email`, `.Url` or `.Slug`) and `widget` (`.Textarea`, `.Password`, `.Hidden`, `.Radio` and so on).

## Show it and check it

One view shows the form, and another takes what was posted:

```blood
@derive(djugular.Views)
pub service Contact {
    @http.get(path: "/contact/")
    fn show() -> http.Response fails { djugular.Error, hemorm.Error }
    @http.post(path: "/contact/")
    fn send() -> http.Response fails { djugular.Error, hemorm.Error }
}

@derive(templatelet.Context)
struct ContactPage { form: intake.Bound<ContactForm> }

pub layer ContactViews: Contact needs { djugular.Web, djugular.mail.Mailer } {
    fn show() -> http.Response fails { djugular.Error, hemorm.Error } {
        djugular.render("contact.html", ContactPage { form: ContactForm.blank() })?
    }

    fn send() -> http.Response fails { djugular.Error, hemorm.Error } {
        let form = ContactForm.bind(djugular.Request.post())
        match form.clean() {
            .Some(data) => {
                djugular.mail.send(djugular.mail.Message {
                    to: ["hello@example.com"]
                    subject: "From ${data.name}"
                    body: data.message
                })?
                djugular.redirect("/thanks/")
            }
            .None => djugular.render("contact.html", ContactPage { form })?
        }
    }
}
```

| Make a form | For |
|---|---|
| `ContactForm.blank()` | An empty form |
| `ContactForm.initial(ContactForm { .. })` | A form filled in already, such as for editing |
| `ContactForm.bind(djugular.Request.post())` | Checking what was posted |

`clean` gives you a `ContactForm` or nothing. When it's nothing, `form` holds what was typed and what was wrong, so rendering it again shows both.

## Put it in a template

```html
<form method="post">
  {% csrf_token %}
  {{ form }}
  <button>Send</button>
</form>
```

`{{ form }}` is the whole form, in the same HTML Django writes. For more control, use the same names as in Django:

```html
{{ form.non_field_errors }}
{{ form.email.label_tag }}
{{ form.email }}
{{ form.email.help_text }}
{{ form.email.errors }}
```

## Add your own checks

Use `clean_with` for a check that needs more than one field, or the database:

```blood
fn sign_up() -> http.Response needs { djugular.Web } fails { djugular.Error, hemorm.Error } {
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
@derive(intake.Form)
pub struct PostForm {
    title: str
    body: str
}

fn update(id: i64) -> http.Response needs { djugular.Web } fails { djugular.Error, hemorm.Error } {
    let post = djugular.get_object_or_404(Post.objects().filter { p => p.id.eq(id) })?
    let form = PostForm.bind(djugular.Request.post()).model(Post.model())
    match form.clean() {
        .Some(data) => {
            post.title = data.title
            post.body = data.body
            post.save()?
            djugular.redirect("/posts/${post.id}/")
        }
        .None => djugular.render("blog/form.html", PostPage { form })?
    }
}
```

`model` takes the label, help text, length and kind from the model's field with the same name, so you don't write them twice. It also checks `unique` fields.

There's no way to ask for every field. When you add `is_featured` to `Post`, nobody can set it until you put it in a form.

## Choose from rows

A menu of rows needs the rows:

```blood
fn move_form() -> intake.Bound<MoveForm> needs { hemorm.Db } fails { hemorm.Error } {
    let form = MoveForm.blank()
    form.choices("author", User.objects().filter { u => u.is_active.eq(true) }.all()?)
    form
}
```

Each one is shown by its model's `display` field. Anything not in the list is refused.
