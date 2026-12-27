# React, Vue and Svelte pages

> [!WARNING]
> Inertia support isn't built yet. This page describes the plan.

[Inertia](https://laravel.com/inertia/docs) lets a view answer with a React, Vue or Svelte component instead of a template. You keep djugular's URLs, views, forms and logins. You don't write an API, or a second set of routes in JavaScript.

At Camp Redwater the office wanted something that moves. Counselors keep turning up without that quality.

You can use it for some pages and [templates](templatelet.md) for the rest. The admin uses templates either way. For a page that only needs a small part to change, [htmx](views.md#answer-htmx) is less to set up.

## Write a page

The props are a struct, and `component` is the file that shows them:

```blood
/// What a page may know about an incident.
@derive(std.Json)
pub struct IncidentOut { id: i64, title: str, report: str }

fn shown(incident: Incident) -> IncidentOut {
    IncidentOut { id: incident.id, title: incident.title.clone(), report: incident.report.clone() }
}

@derive(djugular.inertia.Page)
@djugular.inertia.Page(component: "Incidents/Show")
pub struct ShowIncident { incident: IncidentOut }

@derive(djugular.Views)
pub service IncidentPages {
    @http.get(path: "/incidents/{id}/")
    fn detail(id: i64) -> http.Response fails { djugular.Error, hemorm.Error }
}

pub layer IncidentPageViews: IncidentPages needs { djugular.Web, djugular.Inertia } {
    fn detail(id: i64) -> http.Response fails { djugular.Error, hemorm.Error } {
        let incident = djugular.get_object_or_404(Incident.objects().filter { i => i.id.eq(id) })?
        djugular.inertia.render(ShowIncident { incident: shown(incident) })?
    }
}
```

The component is in `frontend/pages/Incidents/Show.tsx`:

```tsx
import { Link } from '@inertiajs/react'
import type { ShowIncident } from '../../djugular'

export default function Show({ incident }: ShowIncident) {
  return (
    <article>
      <h1>{incident.title}</h1>
      <p>{incident.report}</p>
      <Link href="/">Back to the noticeboard</Link>
    </article>
  )
}
```

The first visit gets HTML. After that, a `<Link>` fetches only the next page's props, and Inertia swaps the component.

> [!CAUTION]
> Everything in the struct reaches the browser, whether or not the component shows it. That's why a page can't send a model: write a struct with the fields people may see. When you add `killer` to `Incident`, nobody finds out from here.

## Set it up

You need [Node](https://nodejs.org) to build the components. These steps use React. For Vue or Svelte, change the packages.

```sh
npm install react react-dom @inertiajs/react
npm install --save-dev vite @vitejs/plugin-react @inertiajs/vite typescript @types/react @types/react-dom
```

`vite.config.ts` says where things go:

```ts
import inertia from '@inertiajs/vite'
import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

export default defineConfig(({ command, isSsrBuild }) => ({
  plugins: [react(), inertia({ ssr: { entry: 'frontend/app.tsx', host: '127.0.0.1' } })],
  base: command === 'build' ? '/static/build/' : '/',
  build: {
    manifest: 'manifest.json',
    outDir: isSsrBuild ? 'ssr' : 'static/build',
    rollupOptions: { input: 'frontend/app.tsx' },
  },
  ssr: isSsrBuild ? { noExternal: true } : undefined,
}))
```

`frontend/app.tsx` starts it. It finds the components in `frontend/pages/` by itself:

```tsx
import { createInertiaApp } from '@inertiajs/react'

createInertiaApp()
```

`templates/app.html` is the layout, the page around every page:

```html
<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8">
    {{ vite_react_refresh() }}
    {{ vite_asset("frontend/app.tsx") }}
    {{ inertia_head() }}
  </head>
  <body>
    {{ inertia_body() }}
  </body>
</html>
```

Then name the layout in `main`, and tell your app which pages it has:

```blood
pub fn app() -> djugular.App {
    djugular.App {
        name: "camp"
        models: [Incident.model()]
        pages: [ShowIncident.page(), IncidentFile.page(), NewIncident.page(), Everywhere.page()]
    }
}

pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        djugular.Config(settings())
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        hemorm.Sql
        templatelet.Dir("templates")
        djugular.inertia.Config(layout: "app.html")
        visitors.Server
    } {
        djugular.manage()?
    }
}
```

`Urls` and `visitors` need it as well:

```blood
layer InertiaUrls: Site needs { djugular.Web, djugular.Inertia } {
    fn camp(mut r: http.At<Incidents.Routes>) -> http.Response { provide { IncidentViews } { Incidents.handle(mut r) } }
}

@derive(djugular.Serve)
fn inertia_visitors(mut req: http.Request) -> http.Response needs { djugular.Web, djugular.Inertia } {
    provide { InertiaUrls, Site.App } { http.App.handle(mut req) }
}
```

If you forget either, the program doesn't compile.

`blood run -- check` looks for each page's component, and tells you if the file isn't there.

`djugular.inertia.Config` holds all of Inertia's settings:

| Setting | Default | |
|---|---|---|
| `layout` | | The template around every page |
| `version` | From Vite's build | When it changes, browsers with the old scripts reload the page on their next visit |
| `encrypt_history` | `false` | See [the back button](#clear-the-back-button) |
| `ssr` | Off | See [drawing the first page on the server](#draw-the-first-page-on-the-server) |

### Use another layout

```blood
fn kiosk(incident: Incident) -> http.Response needs { djugular.Web, djugular.Inertia } fails { djugular.Error, hemorm.Error } {
    djugular.inertia.render(ShowIncident { incident: shown(incident) }, layout: "kiosk.html")?
}
```

A layout is an ordinary template. It has `page`, so `<title>{{ page.props.incident.title }}</title>` works, and whatever you [give every template](middleware.md#give-every-template-a-value). To give it something the browser shouldn't get, add `layout_data: [templatelet.entry("name", value)]`. `render` also takes a `status`.

If your scripts look for an element that isn't called `app`, name it with `{{ inertia_body(id="camp") }}`.

## Run it

While you work, run Vite next to djugular:

```sh
blood run -- runserver
npx vite
```

With `debug` on, `vite_asset` loads your scripts from Vite, so a change shows up as soon as you save. For your real site, run `npx vite build` before starting the site (or before [`collectstatic`](project.md#static-files) if you export static files). See [Vite](project.md#build-scripts-and-styles-with-vite) for the rest.

## TypeScript

```sh
blood run -- typescript
```

This writes `frontend/djugular.d.ts`, with a type for each page:

```ts
export type ShowIncident = {
  incident: { id: number; title: string; report: string }
}
```

Rename a field in Blood, and TypeScript points at every component that used the old name. With `debug` on, `runserver` writes the file each time it starts.

JavaScript can't hold a whole number above 9,007,199,254,740,991 exactly. If you have some, send them as text.

## Send some of it later

Give a slow prop the type `Prop`, and work it out in a block. The block runs only if the prop is being sent:

```blood
@derive(std.Json)
pub struct WitnessOut { id: i64, name: str, statement: str }

@derive(djugular.inertia.Page)
@djugular.inertia.Page(component: "Incidents/File")
pub struct IncidentFile {
    incident: IncidentOut
    @djugular.inertia.Page(defer: true)
    witnesses: djugular.inertia.Prop<Vec<WitnessOut>>
}

fn file(incident: Incident) -> http.Response needs { djugular.Web, djugular.Inertia } fails { djugular.Error, hemorm.Error } {
    let props = IncidentFile.props()
    djugular.inertia.render(IncidentFile {
        incident: shown(incident)
        witnesses: props.witnesses.load(|| { witnesses_of(incident)? })?
    })?
}

fn witnesses_of(incident: Incident) -> Vec<WitnessOut> needs { hemorm.Db } fails { hemorm.Error } {
    let found = Witness.objects().filter { w => w.incident.eq(incident.key()) }.all()?
    [WitnessOut { id: w.id, name: w.name.clone(), statement: w.statement.clone() } for w in found]
}
```

With `defer`, the page shows without its witnesses, and the browser asks for them right after. Until they come, the component shows a fallback:

```tsx
<Deferred data="witnesses" fallback={<p>Looking for witnesses...</p>}>
  <ul>{witnesses?.map((w) => <li key={w.id}>{w.name}: {w.statement}</li>)}</ul>
</Deferred>
```

Some of them take a while to find.

These say when a prop is sent. Use one at most:

| Option | When |
|---|---|
| None | With the page. When the browser asks for other props, it's left out |
| `defer: true` | Right after the page shows. Props with the same `group: "slow"` are asked for together. With `rescue: true`, an error in the block is logged, and the rest of the page still works |
| `optional: true` | Only when the component asks, such as with `<WhenVisible>` |
| `always: true` | Every time, even when the browser asked for other props |

These say what the browser does with it:

| Option | What it does |
|---|---|
| `merge: true`, `prepend: true` | Adds it to the end, or the start, of what's there |
| `deep_merge: true` | Merges what's inside it as well |
| `at: "items"` | With `merge` or `prepend`, adds to the list at that name instead of the whole prop |
| `match_on: "id"` | When merging, replaces a row that has the same `id` |
| `once: true` | Keeps it from page to page, so the block doesn't run again. `expires_in: 3600` is how long for, in seconds, and `key: "plans"` shares it between pages that call it something else |

To send a `once` prop again because it changed, use `props.plans.load(|| { .. }, fresh: true)`.

`defer`, `optional` and `once` need a `Prop`. The others work on any field. Options that would do nothing, such as `group` without `defer`, don't compile.

## Lists that keep going

`djugular.inertia.scroll` turns [a page of rows](views.md#split-into-pages) into something `<InfiniteScroll>` can add to:

```blood
@derive(djugular.inertia.Page)
@djugular.inertia.Page(component: "Incidents/Index")
pub struct IncidentList { incidents: djugular.inertia.Scroll<IncidentOut> }

fn list() -> http.Response needs { djugular.Web, djugular.Inertia } fails { djugular.Error, hemorm.Error } {
    let page = djugular.paginate(Incident.objects().order_by { i => [i.id.desc()] }, 20)?
    djugular.inertia.render(IncidentList { incidents: djugular.inertia.scroll(page, { i => shown(i) }) })?
}
```

The rows are in `incidents.data`. To have the first ones come after the page shows, use `Prop<djugular.inertia.Scroll<IncidentOut>>` with `defer: true`.

## Forms

[Forms](intake.md) work as they do with templates, except when something's wrong. Then keep the errors with `djugular.inertia.set_errors(form)?`, and redirect to the page the form is on:

```blood
@derive(djugular.inertia.Page)
@djugular.inertia.Page(component: "Incidents/New")
pub struct NewIncident {}

fn new() -> http.Response needs { djugular.Web, djugular.Inertia } fails { djugular.Error, hemorm.Error } {
    djugular.inertia.render(NewIncident {})?
}

fn create() -> http.Response needs { djugular.Web } fails { djugular.Error, hemorm.Error } {
    let user = djugular.auth.login_required()?
    let form = IncidentForm.bind(djugular.Request.post()).model(Incident.model())
    match form.clean() {
        .Some(data) => {
            let incident = Incident.create(.{ title: data.title, report: data.report, reporter: user.key() })?
            djugular.messages.success("Filed. Go back to your cabin.")?
            djugular.redirect("/incidents/${incident.id}/")
        }
        .None => {
            djugular.inertia.set_errors(form)?
            djugular.redirect("/incidents/new/")
        }
    }
}
```

Inertia's `<Form>` keeps what was typed, and has the first error for each field:

```tsx
<Form action="/incidents/new/" method="post">
  {({ errors, processing }) => (
    <>
      <input name="title" />
      {errors.title && <p>{errors.title}</p>}
      <textarea name="report" />
      {errors.report && <p>{errors.report}</p>}
      <button disabled={processing}>File it</button>
    </>
  )}
</Form>
```

The errors go out once, with the next page, as [messages](auth.md#messages) do. An error about the whole form is in `errors.__all__`, Django's name for it.

Inertia sends a form as JSON. `djugular.Request.post()` reads that too, so `bind` doesn't change.

There's no CSRF token to add. Inertia sends it for you, and djugular [checks it](middleware.md#csrf) as usual.

Messages are in `usePage().flash.messages`, each with a `level` and a `message`. Pressing the back button doesn't show them again.

## Redirect

`djugular.redirect` works as usual. If the address somebody came to ends in something like `#witnesses`, `djugular.redirect(url, preserve_fragment: true)` keeps that part on the new one.

To send somebody to another site, or to a page that isn't Inertia's, use `djugular.inertia.location(url)`.

## Give every page a prop

Write a layer for `djugular.inertia.Shared`:

```blood
@derive(std.Json)
pub struct CounselorOut { name: str }

@derive(djugular.inertia.Page)
@djugular.inertia.Page(shared: true)
pub struct Everywhere { camp: str, counselor: Option<CounselorOut> }

pub layer OnEveryPage: djugular.inertia.Shared needs { djugular.Web } {
    fn props() -> Vec<djugular.inertia.Sent> fails { hemorm.Error } {
        let counselor: Option<CounselorOut> = if djugular.auth.user()? is .Some(user) { .Some(CounselorOut { name: user.username }) } else { .None }
        djugular.inertia.props(Everywhere { camp: "Redwater", counselor })
    }
}
```

Provide it in `visitors`, before `Urls`, because it asks who's logged in.

Components read it with `usePage().props`, and it has a type there too. If a page has a prop with the same name, the page's wins.

Unlike a template, a component doesn't get `user` unless you send it.

An app can add its own. Write another layer that needs `djugular.inertia.Shared`, and add to what `djugular.inertia.Shared.props()?` gives you. If two send the same name, the one listed last wins.

## Ask what the browser wants

`djugular.Request.inertia()` is `.None` when a browser loads the page itself, and says what Inertia sent when it asks:

```blood
fn is_only_witnesses() -> bool needs { djugular.Request } {
    match djugular.Request.inertia() {
        .Some(asked) => asked.is_partial(IncidentFile.page()) && asked.partial_data == .Some(["witnesses"])
        .None => false
    }
}
```

It also has `version`, `partial_component` and `partial_except`. You rarely need it, because `Prop` already looks.

## Errors

When a view fails, Inertia shows the answer in a box over the page. With `debug` on, that's [the autopsy](views.md#stop-early). For your real site, use a page of your own by adding `djugular.inertia.ErrorPage("Error")` to `visitors`, after `Site.App`.

`frontend/pages/Error.tsx` then gets the `status` and a `message`, along with the props every page has.

## Draw the first page on the server

Without this, a first visit is an empty page until the scripts have loaded. To send finished HTML instead, build the components a second time and run them in Node, next to your site:

```sh
npx vite build --ssr
node ssr/app.js
```

Then add `ssr: .Some("http://127.0.0.1:13714")` to `djugular.inertia.Config`. If Node isn't answering, djugular logs it and sends the page the usual way.

With `debug` on, Vite does this itself, so there's nothing else to run.

> [!IMPORTANT]
> Keep `host: '127.0.0.1'` in `vite.config.ts`. Without it, the Node server answers to the whole network, and anybody who can reach it can shut it down.

## Clear the back button

The browser keeps each page's props, so the back button works without a request. That also works for the next person at the computer in the office. Add `encrypt_history: true` to `djugular.inertia.Config`, and once somebody logs out, the pages they saw can't be read again. It needs HTTPS.

For one page, put `encrypt_history: true` or `false` next to its `component`, or give it to `render`.

Logging out clears it for you. To clear it at another time, such as when somebody switches to another camp, use `djugular.inertia.clear_history()?`.

## Test it

A test sees the props, and doesn't need Node:

```blood
test "witnesses are looked for later" {
    provide {
        djugular.Host
        djugular.Config(settings())
        hemorm.Memory
        templatelet.Dir("templates")
        djugular.inertia.Config(layout: "app.html")
    } {
        djugular.testing.create_tables()?
        let incident = djugular.specimens.create(Incident.specimen(1))?

        provide { djugular.Request.Of(djugular.testing.get("/incidents/1/")) } {
            let page = djugular.testing.inertia(file(incident)?)?
            assert page.component == "Incidents/File"
            assert page.text("incident.title") == "title 1"
            assert page.prop("witnesses") is .None
        }

        // What the browser asks for next.
        provide { djugular.Request.Of(djugular.testing.get("/incidents/1/").only(IncidentFile.page(), ["witnesses"])) } {
            let page = djugular.testing.inertia(file(incident)?)?
            assert page.prop("witnesses") is .Some(_)
        }
    }
}
```

`page` also has `props`, `url` and `version`, and `data` is everything that was sent. It reads a first load and a later visit alike. To make a request the way a page that's already up does, add `.inertia()` to it, or use `djugular.testing.inertia_client()` to [test the whole site](testing.md#test-the-whole-site).
