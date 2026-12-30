# Tutorial: a summer camp

Welcome to Camp Redwater. The lake is lovely and the campers are all accounted for. The counselors are another matter. You're the third this summer.

Management would like things written down. You'll build the incident log: counselors log in, file reports and edit their own. An incident goes on the public noticeboard once somebody has explained it, and until then it didn't happen.

This uses most of djugular, and each step links to the page with the details. [examples/camp](../examples/camp) is a finished Camp Redwater you can run, if you'd like to see where it ends up.

It assumes you've written a little Blood. If you haven't, `blood guide language` is a good start.

## Start a project

```sh
blood new camp
cd camp
```

Then add what it uses with `blood pkg add` (or list it in `deps` in `package.blood`): `djugular`, `djugular.env` for reading `.env`, `djugular.auth` for logins, `djugular.morgue` and `djugular.files` for [the admin](morgue.md#set-it-up), `djugular.capillary` to [send mail](capillary.md#set-it-up), and Blood's own `http`, `tls`, `sql` and `sql.sqlite`. Each djugular package is a Git dependency under `src/<name>` in this repository:

```sh
blood pkg add github:joshuadavidthomas/djugular --branch=main --path=src/djugular --name=djugular --caps=Clock,Env,Fs,Net,Process,Random,Scheduler,Stdio,Tty
blood pkg add github:joshuadavidthomas/djugular --branch=main --path=src/djugular.auth --name=djugular.auth --caps=Clock,Env,Fs,Net,Process,Random,Scheduler,Stdio,Tty
blood pkg add http tls sql sql.sqlite
```

Repeat for any other `src/djugular.*` package you want, paste the `Grant` lines `blood pkg add` prints into `package.blood` (along with `toolchain: "0.0.28"`—Blood moves fast, djugular tracks the latest release in lockstep, and we recommend staying current with `blood update`), and run `blood pkg lock`. [examples/camp/package.blood](../examples/camp/package.blood) has the whole list for the finished Camp Redwater inside this repository's workspace.

A djugular project is an ordinary Blood program. Here is where things will go:

```text
camp/
  package.blood
  main.blood            settings, URLs and main
  models.blood
  views.blood
  forms.blood
  admin.blood
  migrations/
  templates/
```

## Write a model

In `models.blood`:

```blood
namespace camp

@derive(Eq, Show, djugular.hemorm.Choices)
pub enum Status { Unexplained, Explained }

@derive(djugular.hemorm.Model)
@djugular.hemorm.Model(ordering: "-created_at", display: "title")
pub struct Incident {
    id: i64 = 0
    @djugular.hemorm.Model(max_length: 200) title: str
    report: str
    status: Status = .Unexplained
    @djugular.hemorm.Model(auto_now_add: true) created_at: Option<std.time.Timestamp> = .None
    @djugular.hemorm.Model(on_delete: .Cascade) reporter: djugular.hemorm.ForeignKey<djugular.auth.User>
}

pub fn Incident.explained() -> djugular.hemorm.QuerySet<Incident, Incident.Fields> {
    Incident.objects().filter { i => i.status.eq(.Explained) }
}
```

`Incident.explained()` is what the public gets to see. It's an ordinary function, and does the job of a custom manager in Django. More in [models and queries](hemorm.md).

## Add it to the admin

In `admin.blood`:

```blood
namespace camp

pub fn incident_admin() -> djugular.morgue.ModelAdmin {
    let i = Incident.fields()
    djugular.morgue.ModelAdmin {
        model: Incident.model()
        list_display: [i.title.name(), i.reporter.name(), i.status.name()]
        list_filter: [i.status.name()]
        search_fields: [i.title.name(), i.report.name()]
        actions: [djugular.morgue.action("Blame raccoons", [i.status.set(.Explained)])]
    }
}

/// What the admin shows: users and groups, the mail waiting to go out, and incidents.
pub fn admins() -> Vec<djugular.morgue.ModelAdmin> {
    let all = djugular.morgue.auth_admins()
    all.append_cloned(djugular.morgue.capillary_admins())
    all.push(incident_admin())
    all
}
```

Management can now pick any number of incidents and explain them all at once. `djugular.morgue.auth_admins()` and `capillary_admins()` are the admins for the accounts and the mail, which come with morgue.

`i.title.name()` is just `"title"`, except that a typo doesn't compile. More in [the admin](morgue.md).

## Describe the form

In `forms.blood`:

```blood
namespace camp

@derive(djugular.intake.Form)
pub struct IncidentForm {
    title: str
    @djugular.intake.Form(widget: .Textarea) report: str
    status: Status
}
```

These are the fields a counselor may change. `reporter` isn't one, so nobody can file a report as somebody else, living or not. More in [forms](intake.md).

## Write the views

In `views.blood`, start with the URLs:

```blood
namespace camp

@derive(djugular.Views)
pub service Incidents {
    @http.get(path: "/")
    fn index() -> http.Response fails { djugular.Error, djugular.hemorm.Error }

    @http.get(path: "/incidents/{id}/")
    fn detail(id: i64) -> http.Response fails { djugular.Error, djugular.hemorm.Error }

    @http.get(path: "/incidents/new/")
    fn new() -> http.Response fails { djugular.Error, djugular.hemorm.Error }
    @http.post(path: "/incidents/new/")
    fn create() -> http.Response fails { djugular.Error, djugular.hemorm.Error }

    @http.get(path: "/incidents/{id}/edit/")
    fn edit(id: i64) -> http.Response fails { djugular.Error, djugular.hemorm.Error }
    @http.post(path: "/incidents/{id}/edit/")
    fn update(id: i64) -> http.Response fails { djugular.Error, djugular.hemorm.Error }
}
```

Then what each template gets:

```blood
@derive(djugular.templatelet.Context)
struct IndexPage { incidents: djugular.Page<Incident> }

@derive(djugular.templatelet.Context)
struct DetailPage { incident: Incident }

@derive(djugular.templatelet.Context)
struct FormPage { form: djugular.intake.Bound<IncidentForm> }
```

And the views:

```blood
pub layer IncidentViews: Incidents needs { djugular.Web, djugular.auth.Config } {
    fn index() -> http.Response fails { djugular.Error, djugular.hemorm.Error } {
        let incidents = djugular.paginate(Incident.explained().select_related { i => i.reporter }, 10)?
        djugular.render("camp/index.html", IndexPage { incidents })?
    }

    fn detail(id: i64) -> http.Response fails { djugular.Error, djugular.hemorm.Error } {
        let incident = djugular.get_object_or_404(
            Incident.explained().filter { i => i.id.eq(id) }.select_related { i => i.reporter },
        )?
        djugular.render("camp/detail.html", DetailPage { incident })?
    }

    fn new() -> http.Response fails { djugular.Error, djugular.hemorm.Error } {
        let _ = djugular.auth.login_required()?
        djugular.render("camp/form.html", FormPage { form: IncidentForm.blank().model(Incident.model()) })?
    }

    fn create() -> http.Response fails { djugular.Error, djugular.hemorm.Error } {
        let user = djugular.auth.login_required()?
        let form = IncidentForm.bind(djugular.Request.post()).model(Incident.model())
        match form.clean() {
            .Some(data) => {
                let incident = Incident.create(.{
                    title: data.title
                    report: data.report
                    status: data.status
                    reporter: user.key()
                })?
                djugular.messages.success("Your report is filed. Lock your cabin door.")?
                djugular.redirect(Incidents.Http.Url {}.edit(incident.id))
            }
            .None => djugular.render("camp/form.html", FormPage { form })?
        }
    }

    fn edit(id: i64) -> http.Response fails { djugular.Error, djugular.hemorm.Error } {
        let incident = own_incident(id)?
        let form = IncidentForm.initial(IncidentForm { title: incident.title, report: incident.report, status: incident.status })
        djugular.render("camp/form.html", FormPage { form: form.model(Incident.model()) })?
    }

    fn update(id: i64) -> http.Response fails { djugular.Error, djugular.hemorm.Error } {
        let incident = own_incident(id)?
        let form = IncidentForm.bind(djugular.Request.post()).model(Incident.model())
        match form.clean() {
            .Some(data) => {
                incident.title = data.title
                incident.report = data.report
                incident.status = data.status
                incident.save()?
                djugular.messages.success("Your report is updated.")?
                djugular.redirect(Incidents.Http.Url {}.edit(incident.id))
            }
            .None => djugular.render("camp/form.html", FormPage { form })?
        }
    }
}

/// The incident, if the logged-in counselor reported it. Anyone else gets a 404.
fn own_incident(id: i64) -> Incident needs { djugular.Web, djugular.auth.Config } fails { djugular.Error, djugular.hemorm.Error } {
    let user = djugular.auth.login_required()?
    djugular.get_object_or_404(Incident.objects().filter { i => i.id.eq(id).and(i.reporter.eq(user.key())) })?
}
```

Three things to notice:

- **A bad form isn't an error.** `clean` gives you the data or nothing. When it's nothing, the form remembers what was typed and what was wrong, so you render it again.
- **An unexplained incident is a 404.** `detail` only looks through `Incident.explained()`, so nobody can find the others by guessing a number.
- **`own_incident` is an ordinary function.** It can log somebody in or answer 404, because `?` passes that on to the view, and the view passes it on to djugular.

More in [views](views.md).

## Write the templates

`templates/camp/form.html` serves both forms:

```html
{% extends "base.html" %}

{% block content %}
  <form method="post">
    {{ csrf_input }}
    {{ form }}
    <button>File report</button>
  </form>
{% endblock %}
```

`templates/camp/index.html` is the noticeboard:

```html
{% extends "base.html" %}

{% block content %}
  {% for incident in incidents %}
    <h2><a href="{{ url("camp:detail", incident.id) }}">{{ incident.title }}</a></h2>
    <p>Reported by {{ incident.reporter.username }}</p>
  {% else %}
    <p>Nothing has happened here.</p>
  {% endfor %}

  {% if incidents.has_next %}<a href="?page={{ incidents.next_page_number }}">Earlier incidents</a>{% endif %}
{% endblock %}
```

A `for` loop's `else` is for when there's nothing to loop over. `base.html` can use `user` and `messages`, which every template gets. More in [templates](templatelet.md).

## Put it together

In `main.blood`, list the apps and give each one a place:

```blood
namespace camp

pub fn app() -> djugular.App {
    djugular.App {
        name: "camp"
        models: [Incident.model()]
        migrations: camp.migrations.all()
    }
}

@derive(djugular.Views)
pub service Site {
    @http.mount(path: "/")
    fn camp(mut r: http.At<Incidents.Http.Routes>) -> http.Response
    @http.mount(path: "/accounts")
    fn accounts(mut r: http.At<djugular.auth.Accounts.Http.Routes>) -> http.Response
    @http.mount(path: "/admin")
    fn admin(mut r: http.At<djugular.morgue.Admin.Http.Routes>) -> http.Response
}

layer Urls: Site needs { djugular.Web, djugular.morgue.Registry, djugular.auth.SignInProviders, djugular.auth.SecondStep, djugular.auth.AccountHook, djugular.auth.BearerTokens, djugular.auth.Config, djugular.capillary.Mailer } {
    fn camp(mut r: http.At<Incidents.Http.Routes>) -> http.Response {
        provide { IncidentViews } { Incidents.Http.handle(mut r) }
    }

    fn accounts(mut r: http.At<djugular.auth.Accounts.Http.Routes>) -> http.Response {
        provide { djugular.auth.AccountsViews } { djugular.auth.Accounts.Http.handle(mut r) }
    }

    // Incidents have no uploaded files, so the admin has nowhere to keep them.
    fn admin(mut r: http.At<djugular.morgue.Admin.Http.Routes>) -> http.Response {
        provide { djugular.files.Disabled, djugular.morgue.AdminViews } { djugular.morgue.Admin.Http.handle(mut r) }
    }
}
```

Give the app somewhere to keep its [migrations](bloodline.md), in `migrations/all.blood`. `makemigrations` fills it in:

```blood
namespace camp.migrations

pub fn all() -> Vec<djugular.bloodline.Migration> { [] }
```

`Urls` is your root `urls.py`. Each function puts one app's views at its address. The account pages ask for the parts of `djugular.auth` you can swap: other sites to log in with, a second step, the account hook, Bearer tokens and auth's settings. They send mail too, so they ask for `djugular.capillary.Mailer`. `main` gives them all the defaults. The admin asks for `djugular.morgue.Registry`, the models it shows, which `main` gives it too.

Every request goes through one function, which passes it on to those URLs:

```blood
@derive(djugular.Serve)
fn visitors(mut req: http.Request) -> http.Response needs { djugular.Web, djugular.morgue.Registry, djugular.auth.SignInProviders, djugular.auth.SecondStep, djugular.auth.AccountHook, djugular.auth.BearerTokens, djugular.auth.Config, djugular.capillary.Mailer } {
    provide { Urls, Site.Http.App } { http.App.handle(mut req) }
}
```

It does the job of Django's `MIDDLEWARE`, so what should happen on every page [goes here](middleware.md).

Then the settings, and `main`:

```blood
pub fn settings(secret_key: str) -> djugular.Settings {
    djugular.Settings {
        apps: [djugular.auth.app(), djugular.capillary.app(), djugular.morgue.app(), app()]
        urls: Site.Http.urls()
        secret_key: secret_key.clone()
        debug: true
    }
}

pub fn main() needs { djugular.Host } fails { djugular.Error, djugular.env.Error, sql.Error } {
    let secret_key = djugular.env.get("SECRET_KEY")?
    provide {
        tls.Unaudited
        djugular.Config(settings(secret_key))
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        djugular.templatelet.Dir("templates")
        djugular.capillary.Sender(.Console, from: "Camp Redwater <office@example.com>")
        djugular.capillary.Draining
        djugular.capillary.NoErrorReports
        djugular.auth.Defaults
        djugular.auth.Middleware
        djugular.auth.Letters
        djugular.morgue.Registered(admins())
        visitors.Server
    } {
        if djugular.capillary.manage()? { return }
        if djugular.morgue.manage()? { return }
        if djugular.auth.manage()? { return }
        djugular.manage()?
    }
}
```

What `main` provides:

- `sql.sqlite.Open` and `djugular.hemorm.Sql` open the database, a file called `camp.db`, and put [hemorm](hemorm.md#connect-to-a-database) on top of it.
- `djugular.capillary.Sender` is how mail goes out, since the account pages can [reset a forgotten password](auth.md#forgotten-passwords). `.Console` prints it, which will do until you have real counselors. `Draining` sends what the pages leave for it while the site runs.
- `djugular.auth.Defaults` is no other sites to log in with, no second step and no Bearer tokens. `djugular.auth.Middleware` tells every page who is logged in, and `djugular.auth.Letters` writes the password reset mail.
- `djugular.morgue.Registered(admins())` is what the admin shows.
- `djugular.Workers` lets the site answer several visitors at once, and `visitors.Server` is the site itself, made from `visitors`.

Before `djugular.manage()` runs the command you gave, each package gets a turn. `djugular.morgue.manage()` checks [the admin](morgue.md#add-a-model) before `runserver`, and `djugular.auth.manage()` adds `createsuperuser` and the other [account commands](auth.md#set-it-up). More in [project](project.md).

## Run it

```sh
echo SECRET_KEY=only-for-development > .env
blood run -- makemigrations
blood run -- migrate
blood run -- createsuperuser
blood run -- runserver
```

`.env` is for [settings that stay on your computer](project.md#settings-from-the-environment). Don't commit it.

Log in at <http://localhost:8000/admin/>, then report something at <http://localhost:8000/incidents/new/>.

It won't be on the noticeboard until you explain it. Pick it in the admin and blame raccoons.

## Test it

```blood
test "an incident needs a title" {
    provide {
        djugular.Host
        djugular.Config(settings("test"))
        djugular.hemorm.Memory
        djugular.templatelet.Dir("templates")
        djugular.capillary.Memory
        djugular.auth.Defaults
        djugular.auth.Middleware
        djugular.morgue.Registered(admins())
        visitors.Server
    } {
        djugular.testing.create_tables()?
        let robin = djugular.auth.create_user("robin", "robin@example.com", "correct horse")?
        let client = djugular.testing.client()
        djugular.auth.login_client(mut client, robin)?

        let bad = client.post("/incidents/new/", [("title", ""), ("report", "There is more under the canoes"), ("status", "Unexplained")])
        assert bad.status == 200
        assert Incident.objects().count()? == 0

        let good = client.post("/incidents/new/", [("title", "Blood in the boathouse"), ("report", "There is more under the canoes"), ("status", "Unexplained")])
        assert good.status == 302
        assert Incident.objects().count()? == 1
    }
}
```

More in [testing](testing.md).

That's the whole log. The next counselor starts on Monday.
