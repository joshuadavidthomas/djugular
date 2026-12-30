# React, Vue and Svelte pages

[Inertia](https://laravel.com/inertia/docs) lets a view answer with a React, Vue or Svelte component instead of a template. You keep djugular's URLs, views, schemas, forms and logins. You don't write an API, or a second set of routes in JavaScript.

At Camp Redwater the office wanted something that moves. Counselors keep turning up without that quality.

You can use it for some pages and [templates](templatelet.md) for the rest. The admin uses templates either way. For a page that only needs a small part to change, [htmx](views.md#answer-htmx) is less to set up.

## Write a page

The props are a struct, and `component` is the file that shows them. Prop structs derive [`djugular.intake.Schema`](api.md#formats) (or `std.Json`):

```blood
/// What a page may know about an incident.
@derive(djugular.intake.Schema)
pub struct IncidentOut { pub id: i64, pub title: str, pub report: str }

fn shown(incident: Incident) -> IncidentOut {
    IncidentOut { id: incident.id, title: incident.title.clone(), report: incident.report.clone() }
}

@derive(djugular.inertia.Page)
@djugular.inertia.Page(component: "Incidents/Show")
pub struct ShowIncident { pub incident: IncidentOut }

@derive(djugular.Views)
pub service IncidentPages {
    @http.get(path: "/incidents/{id}/")
    fn detail(id: i64) -> http.Response fails { djugular.Error, djugular.hemorm.Error }
}

pub layer IncidentPageViews: IncidentPages needs { djugular.Web, djugular.inertia.Web } {
    fn detail(id: i64) -> http.Response fails { djugular.Error, djugular.hemorm.Error } {
        let incident = djugular.get_object_or_404(Incident.objects().filter { i => i.id.eq(id) })?
        djugular.inertia.render(ShowIncident { incident: shown(incident) })?
    }
}
```

The component is in `frontend/pages/Incidents/Show.tsx`, importing generated page types and typed route helpers from `frontend/djugular.ts`:

```tsx
import { Link } from '@inertiajs/react'
import { routes, type ShowIncident } from '../../djugular'

export default function Show({ incident }: ShowIncident) {
  return (
    <article>
      <h1>{incident.title}</h1>
      <p>{incident.report}</p>
      <Link href={routes.campIndex()}>Back to the noticeboard</Link>
    </article>
  )
}
```

The first visit gets HTML. After that, a `<Link>` fetches only the next page's props, and Inertia swaps the component.

> [!CAUTION]
> Everything in the struct reaches the browser, whether or not the component shows it. That's why a page can't send a `djugular.hemorm.Model`: write an `djugular.intake.Schema` struct with the fields people may see. When you add `killer` to `Incident`, nobody finds out from here.

## Set it up

You need [Node](https://nodejs.org) (or [Bun](https://bun.sh)) to build the components. These steps use React. For Vue or Svelte, change the packages.

```sh
npm install react react-dom @inertiajs/react
npm install --save-dev vite @vitejs/plugin-react @inertiajs/vite typescript @types/react @types/react-dom
```

`vite.config.ts` stays minimal with djugular's Vite helper (scaffolded automatically to `frontend/djugular-vite.mjs` when `runserver` or `build` starts):

```ts
import inertia from '@inertiajs/vite'
import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'
import { djugular } from './frontend/djugular-vite.mjs'

export default defineConfig({
  plugins: [djugular(), react(), inertia()],
})
```

The `djugular()` plugin reads `.djugular/vite.json` (written by `runserver` and `build`) so paths, `base`, `manifest.json`, port, and SSR output live once in Blood instead of being repeated in `vite.config.ts`. In managed dev mode it sets `base: '/__vite/'` so Vite modules, virtual modules (`/@id/`, `/@fs/`), `public/` files, and HMR WebSockets all share djugular's origin.

`frontend/app.tsx` starts Inertia. It finds the components in `frontend/pages/` by itself:

```tsx
import { createInertiaApp } from '@inertiajs/react'

createInertiaApp()
```

`templates/app.html` is the layout around every page. `vite_head` emits React Fast Refresh (when React is installed) and the HMR client in dev, or the hashed script and stylesheets from `manifest.json` in production (with your CSP nonce if set):

```html
<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8">
    {{ vite_head("frontend/app.tsx") }}
    {{ inertia_head() }}
  </head>
  <body>
    {{ inertia_body() }}
  </body>
</html>
```

`djugular.inertia` and `djugular.vite` are packages of their own, next to `djugular`. Add `Dep { name: "djugular.inertia", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` and `Dep { name: "djugular.vite", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` to `deps` in your site's `package.blood`.

Then provide, in `main`:

- `djugular.vite.Assets` with Vite's settings (below), and `djugular.vite.Dev` after it, which starts Vite beside `runserver` and passes `/__vite/*` on to it.
- `djugular.inertia.Config` with Inertia's settings, and `djugular.inertia.NoShared` (or [a prop for every page](#give-every-page-a-prop)).
- `djugular.inertia.Registered` with your pages, so [`typescript`](#typescript) writes their props and `inspect` lists them.

Let `djugular.vite.manage()` go before `djugular.manage()`, so it can run `build`, and get `frontend/djugular.ts` ready before `runserver`:

```blood
pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        tls.Unaudited
        djugular.Config(settings())
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        djugular.templatelet.Dir("templates")
        djugular.vite.Assets(djugular.vite.Options { entry: "frontend/app.tsx" })
        djugular.vite.Dev
        djugular.inertia.Config(layout: "app.html", error_component: .Some("Error"))
        djugular.inertia.NoShared
        djugular.inertia.Registered([ShowIncident.page(), IncidentFile.page(), NewIncident.page(), Everywhere.page()])
        visitors.Server
    } {
        if djugular.vite.manage()? { return }
        djugular.manage()?
    }
}
```

`Urls` needs `djugular.inertia.Web` as well. `@derive(djugular.Serve)` can't see inside a bundle from another package, so `visitors` names the services in it one by one:

```blood
layer InertiaUrls: Site needs { djugular.Web, djugular.inertia.Web } {
    fn camp(mut r: http.At<Incidents.Http.Routes>) -> http.Response { provide { IncidentViews } { Incidents.Http.handle(mut r) } }
}

@derive(djugular.Serve)
fn inertia_visitors(mut req: http.Request) -> http.Response needs { djugular.Web, djugular.inertia.Setup, djugular.inertia.Shared, djugular.vite.Runtime } {
    provide { InertiaUrls, Site.Http.App } { http.App.handle(mut req) }
}
```

If you forget either, the program doesn't compile.

`djugular.inertia.Config` holds Inertia's settings:

| Setting | Default | |
|---|---|---|
| `layout` | | The template around every page |
| `version` | From Vite's manifest | When it changes, browsers with old scripts hard-reload (`409 X-Inertia-Location`) on their next visit |
| `encrypt_history` | `false` | See [the back button](#clear-the-back-button) |
| `error_component` | `.None` | Optional Inertia page component (e.g. `.Some("Error")`) rendered for 4xx/5xx responses when `debug` is off |

`djugular.vite.Options` holds Vite and SSR integration settings (see [Vite](project.md#build-scripts-and-styles-with-vite)):

| Option | Default | |
|---|---|---|
| `mode` | `.Managed` | `.Managed` spawns Vite from `runserver` in debug and reverse-proxies `/__vite/*` (HTTP + HMR WebSocket) on the same origin; `.External { url }` points at a separately-run Vite server; `.BuildOnly` reads `manifest.json` only |
| `root` | `"."` | Frontend project root (where `package.json` and `vite.config.ts` live) |
| `entry` | `"frontend/app.tsx"` | Client entrypoint |
| `out_dir` | `"static/build"` | Production build output directory |
| `ssr` | `.Off` | `.Off`, `.Managed { entry: "frontend/ssr.tsx" }` (dev uses Vite's `/__inertia_ssr`; prod supervises the built SSR bundle), or `.External { url: "http://127.0.0.1:13714" }` |

### Use another layout

```blood
fn kiosk(incident: Incident) -> http.Response needs { djugular.Web, djugular.inertia.Web } fails { djugular.Error, djugular.hemorm.Error } {
    djugular.inertia.render(ShowIncident { incident: shown(incident) }, layout: "kiosk.html")?
}
```

A layout is an ordinary template. It has `page`, so `<title>{{ page.props.incident.title }}</title>` works, and whatever you [give every template](middleware.md#give-every-template-a-value). To give it something the browser shouldn't get, add `layout_data: [djugular.templatelet.entry("name", value)]`. `render` also takes a `status`.

`inertia_body()` writes what Inertia v3 starts from: the page as JSON in `<script data-page="app" type="application/json">`, with `<`, `>` and `&` escaped so nothing in a prop can end the script, then the empty `<div id="app"></div>` it draws in. With SSR on, it writes what the SSR server drew instead. If your scripts look for an element that isn't called `app`, name it with `{{ inertia_body(id="camp") }}`, and pass the same `id` to `createInertiaApp`.

## Run it

In development, one command runs everything:

```sh
blood run -- runserver
```

With `debug` on and `mode: .Managed`, `runserver` updates `frontend/djugular.ts` and `.djugular/vite.json` (that's `djugular.vite.manage()`), spawns Vite (auto-detecting `bunx`, `pnpm`, or `npx`), proxies `/__vite/*` (including HMR WebSockets) on `http://localhost:8000`, and shuts Vite down cleanly on Control-C. If you prefer running Vite in its own terminal or container, switch to `mode: .External { url: "http://localhost:5173" }`.

For production, one command, which `djugular.vite.manage()` runs, builds TypeScript types, Vite assets (and the SSR bundle when enabled), and static files without double-hashing Vite's hashed outputs:

```sh
blood run -- build
```

## TypeScript

```sh
blood run -- typescript
blood run -- typescript --check
```

`typescript` writes one `frontend/djugular.ts` containing Inertia page prop types (`export type` aliases with `?` on `defer` and `optional` props, plus `SharedProps` and `FlashMessage`), typed route helpers (`routes`) built from `Site.Http.urls()`, and the [API client](api.md#typescript-client) (`createApiClient`, SSE subscriptions, and WebSocket message unions):

```ts
export type ShowIncident = {
  incident: IncidentOut;
};

export const routes = {
  campDetail: Object.assign(
    (id: number) => `/incidents/${encodeURIComponent(String(id))}/`,
    { url: (id: number) => `/incidents/${encodeURIComponent(String(id))}/`, method: "get" as const }
  ),
};
```

`djugular.vite.manage()` writes the same file before `runserver` with `debug` on, and in `build`. The `typescript` command itself comes with [`djugular.api`](api.md#set-it-up): add it to `deps` and let `djugular.api.manage()` run it.

Rename a field or URL parameter in Blood and TypeScript flags every component that used the old name. Use `blood run -- typescript --check` in CI to fail if the generated file is stale.

JavaScript can't hold a whole number above 9,007,199,254,740,991 (`2^53 - 1`) without precision loss. Annotate large 64-bit IDs with `@djugular.intake.Schema(ts_type: .String)` to emit and serialize them as strings.

## Send some of it later

Give a slow prop the type `Prop`, and work it out in a block. The block runs only if the prop is being sent. Field options use `@djugular.inertia.Page(...)`:

```blood
@derive(djugular.intake.Schema)
pub struct WitnessOut { pub id: i64, pub name: str, pub statement: str }

@derive(djugular.inertia.Page)
@djugular.inertia.Page(component: "Incidents/File")
pub struct IncidentFile {
    pub incident: IncidentOut
    @djugular.inertia.Page(defer: true, rescue: true)
    pub witnesses: djugular.inertia.Prop<Vec<WitnessOut>>
}

fn file(incident: Incident) -> http.Response needs { djugular.Web, djugular.inertia.Web } fails { djugular.Error, djugular.hemorm.Error } {
    let props = IncidentFile.props()
    djugular.inertia.render(IncidentFile {
        incident: shown(incident)
        witnesses: props.witnesses.load(|| { try witnesses_of(incident) })
    })?
}

fn witnesses_of(incident: Incident) -> Vec<WitnessOut> needs { djugular.hemorm.Db } fails { djugular.hemorm.Error } {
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

Some of them take a while to find, and the search can fail. With `rescue: true`, the block gives an `Option`, so `try` goes before what can fail. When it gives `.None`, `witnesses` is sent as `null`, the failure is reported to [coroner](coroner.md) with the prop's name, and the rest of the page still works. Without `rescue`, the block fails the way the view does, and `?` goes after `load(..)`.

These say when a prop is sent. Use one at most:

| Option | When |
|---|---|
| None | With the page. When the browser asks for other props, it's left out |
| `defer: true` | Right after the page shows. Props with the same `group: "slow"` are asked for together. With `rescue: true`, a block that gives `.None` sends `null`, is reported, and the rest of the page still works |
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
pub struct IncidentList { pub incidents: djugular.inertia.Scroll<IncidentOut> }

fn list() -> http.Response needs { djugular.Web, djugular.inertia.Web } fails { djugular.Error, djugular.hemorm.Error } {
    let page = djugular.paginate(Incident.objects().order_by { i => [i.id.desc()] }, 20)?
    djugular.inertia.render(IncidentList { incidents: djugular.inertia.scroll(page, { i => shown(i) }) })?
}
```

The rows are in `incidents.data`. To have the first ones come after the page shows, use `Prop<djugular.inertia.Scroll<IncidentOut>>` with `defer: true`.

## Forms

Define the input with [`@derive(djugular.intake.Schema)`](api.md#check-what-comes-in) and call `djugular.inertia.validate<T>()?` (or `djugular.inertia.validate_to<T>(fallback)?`):

```blood
@derive(djugular.intake.Schema)
@djugular.intake.Schema(check: true)
pub struct IncidentIn {
    @djugular.intake.Schema(min_length: 1, max_length: 200) title: str
    report: str = ""
    @djugular.intake.Schema(min: 0) screams: i64 = 0
    witnesses: Vec<str> = []
}

impl djugular.intake.Check for IncidentIn {
    fn check(data: Self, mut errors: djugular.intake.Errors) {
        if data.screams >= 5 && data.witnesses.is_empty() {
            errors.add("witnesses", "Five or more screams need at least one witness.")
        }
    }
}

@derive(djugular.inertia.Page)
@djugular.inertia.Page(component: "Incidents/New")
pub struct NewIncident {}

fn new() -> http.Response needs { djugular.Web, djugular.inertia.Web } fails { djugular.Error, djugular.hemorm.Error } {
    djugular.inertia.render(NewIncident {})?
}

fn create() -> http.Response needs { djugular.Web, djugular.auth.Config } fails { djugular.Error, djugular.hemorm.Error } {
    let user = djugular.auth.login_required()?
    let data = djugular.inertia.validate_to<IncidentIn>("/incidents/new/")?
    djugular.inertia.check_to("/incidents/new/", |mut errors| {
        let taken = Incident.objects().filter { i => i.title.iexact(data.title) }.exists()?
        if taken {
            errors.add("title", "That incident has already been filed.")
        }
    })?
    let incident = Incident.create(.{ title: data.title, report: data.report, screams: data.screams, reporter: user.key() })?
    djugular.messages.success("Filed. Go back to your cabin.")?
    djugular.redirect("/incidents/${incident.id}/")
}
```

When validation fails, `validate` and `check` flash the errors into the session and stop the view with a `303 See Other` redirect back to a validated same-origin `Referer` (or your fallback URL, never an external origin).

Classic [`djugular.intake.Form`](intake.md) + `djugular.inertia.set_errors(form)?` + `djugular.redirect(...)` continues to work too, and `djugular.Request.post()` reads JSON bodies sent by Inertia as well as form-encoded bodies.

Inertia's `<Form>` keeps what was typed, and shows each field's error:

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

Errors go out once, with the next page, as [messages](auth.md#messages) do. A whole-form error goes under `errors.__all__`.

There's no CSRF token to add. Inertia sends it for you, and djugular [checks it](middleware.md#csrf) as usual.

Messages are in `usePage().flash.messages`, each with a `level` and a `message`. Pressing the back button doesn't show them again.

## Redirect

`djugular.redirect` works as usual (automatically converting `302` to `303 See Other` on `PUT`, `PATCH`, and `DELETE` Inertia visits). If the address somebody came to ends in something like `#witnesses`, `djugular.redirect(url, preserve_fragment: true)` keeps that part on the new one.

To send an Inertia visit to another site or to a non-Inertia template page (such as a server-rendered login screen), use `djugular.inertia.location(url)` (which answers `409` with `X-Inertia-Location` on Inertia requests, or a normal redirect otherwise).

## Give every page a prop

Write a layer for `djugular.inertia.Shared`:

```blood
@derive(djugular.intake.Schema)
pub struct CounselorOut { pub name: str }

@derive(djugular.inertia.Page)
@djugular.inertia.Page(shared: true)
pub struct Everywhere { pub camp: str, pub counselor: Option<CounselorOut> }

pub layer OnEveryPage: djugular.inertia.Shared needs { djugular.Web, djugular.auth.Config } {
    fn props() -> Vec<djugular.inertia.Sent> fails { djugular.hemorm.Error } {
        let counselor: Option<CounselorOut> = if djugular.auth.user()? is .Some(user) { .Some(CounselorOut { name: user.username }) } else { .None }
        djugular.inertia.props(Everywhere { camp: "Redwater", counselor })
    }
}
```

Provide it in `visitors`, before `Urls`, because it asks who's logged in.

Components read it with `usePage().props`, and `SharedProps` is generated in `frontend/djugular.ts`. If a page has a prop with the same name, the page's wins.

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

When a view fails, Inertia shows the answer in a box over the page. With `debug` on, that's [the autopsy](views.md#stop-early). For your real site, set `error_component: .Some("Error")` on `djugular.inertia.Config` so 4xx/5xx responses render `frontend/pages/Error.tsx` with `status` and `message`, along with your shared props.

## Draw the first page on the server

Without this, a first visit is an empty page until the scripts have loaded. Turn on SSR in `djugular.vite.Options` with `ssr: .Managed { entry: "frontend/ssr.tsx" }` (in dev, managed Vite serves `/__inertia_ssr` with HMR; in production, `blood run -- build` runs `vite build --ssr` and `runserver` supervises the SSR worker on `127.0.0.1`). If you run Node or Bun SSR in a separate process or container, pass `ssr: .External { url: "http://127.0.0.1:13714" }`. djugular posts each page to `/render` there, where Inertia's SSR server listens, unless the URL names another path.

If the SSR server is unreachable, answers with an error, or sends something that isn't a rendered page, djugular prints why on stderr and falls back to client-side rendering.

> [!IMPORTANT]
> Keep external SSR bound to `127.0.0.1`. Without it, a Node SSR server answers to the whole network.

## Clear the back button

The browser keeps each page's props, so the back button works without a request. That also works for the next person at the computer in the office. Add `encrypt_history: true` to `djugular.inertia.Config`, and once somebody logs out, the pages they saw can't be read again. It needs HTTPS.

For one page, put `encrypt_history: true` or `false` next to its `component`, or give it to `render`.

Logging out on an Inertia visit clears it for you. To clear it at another time, such as when somebody switches to another camp, use `djugular.inertia.clear_history()?`.

## Test it

Provide `djugular.vite.Fake` so tests never depend on Node or a built `manifest.json`:

```blood
test "witnesses are looked for later" {
    provide { djugular.Host } {
        provide {
            djugular.Config(settings())
            djugular.hemorm.Memory
            djugular.templatelet.Dir("templates")
            djugular.vite.Fake
            djugular.inertia.Config(layout: "app.html")
            djugular.inertia.NoShared
        } {
            djugular.testing.create_tables()?
            let incident = djugular.specimens.create(Incident.specimen(1))?

            provide { djugular.Request.Of(djugular.testing.get("/incidents/1/")) } {
                let page = djugular.inertia.read_page(file(incident)?)?
                assert page.component == "Incidents/File"
                assert page.text("incident.title") == "title 1"
                assert page.prop("witnesses") is .None
            }

            // What the browser asks for next.
            provide { djugular.Request.Of(djugular.inertia.only(djugular.testing.get("/incidents/1/"), IncidentFile.page(), ["witnesses"])) } {
                let page = djugular.inertia.read_page(file(incident)?)?
                assert page.prop("witnesses") is .Some(_)
            }
        }
    }
}
```

`djugular.inertia.read_page` reads the page object a view sent. `page` also has `props`, `url`, `version`, `deferred_props`, `errors`, `flash`, and `data` (everything that was sent). It reads a first load and a later visit alike. To make a request the way a page that's already up does, add `.inertia()` to it, or use `djugular.testing.inertia_client()` to [test the whole site](testing.md#test-the-whole-site).
