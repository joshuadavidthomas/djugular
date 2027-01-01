# UI components

`djugular.ui` is a first-party set of server-rendered [templatelet components](templatelet.md#components), a token-driven stylesheet (`ui/ui.css`), and a self-contained progressive-enhancement Web Components runtime (`ui/ui.js`, built from pinned `@ui-sdk/web`). It ships through `djugular.App.templates` and `djugular.App.static_assets` with no JavaScript build step, works under strict Content Security Policy (no `eval`, no `unsafe-inline`, no `hx-on::*`), and lets you copy any component into your own `templates/ui/` folder whenever you want to own it.

## Set it up

1. Add `djugular.ui` to `deps` in `package.blood`.
2. Add `djugular.ui.app()` to `Settings.apps` (no database migrations are needed):

```blood
let settings = djugular.Settings {
    apps: [djugular.ui.app(), app()]
    urls: Site.Http.urls()
    secret_key: "secret"
}
```

3. Include the assets once in your base layout `<head>`. Pass `:nonce="csp_nonce"` when your site sends a strict `Content-Security-Policy` header:

```html
<ui:assets :nonce="csp_nonce" />
```

`<ui:assets>` emits `<meta property="csp-nonce" nonce="...">` (which the runtime reads for any dynamic style sheets), `<link rel="stylesheet" href="{{ static("ui/ui.css") }}">`, and `<script src="{{ static("ui/ui.js") }}" defer ...></script>`. Under strict CSP, include both `("script-src", "'self' 'nonce'")` and `("style-src", "'self' 'nonce'")` so `@ui-sdk/web`'s runtime positioning styles inherit the per-request nonce. Because `ui/ui.js` is bundled into one file with no relative chunk imports, content-hashed filenames in production (`debug: false`) work without 404s, and htmx partial swaps upgrade newly inserted custom elements automatically without needing per-partial script nonces.

4. Optionally add `if djugular.ui.manage()? { return }` inside your `provide { ... }` block (before `djugular.manage()?`) in `main` to enable `ui list`, `ui publish`, and `ui docs`:

```blood
fn run_ui_cli() needs { djugular.Configuration, djugular.templatelet.Templates, std.sys.Env, std.sys.Fs, std.sys.Net, std.sys.Poll, std.sys.Clock, std.sys.Random, std.sys.TlsRoots, std.sys.Stdio, std.sys.Signals, std.tasks.Tasks } fails { djugular.Error } {
    if djugular.ui.manage()? { return }
}
```

Every component uses the `ui:` prefix (`<ui:button>`, `<ui:card>`, and so on) and passes extra attributes (`class`, `id`, `hx-*`, `aria-*`, `data-*`) through `attrs`.

Note on `{% cache %}`: because `ui:` components use `attrs` and slots (which can carry per-visitor state or CSRF tokens), they are refused inside `{% cache %}` blocks. Cache data or plain HTML fragments instead.

## Buttons

| Tag | Props | Notes |
|---|---|---|
| `<ui:button>` | `variant` (`"primary"` \| `"secondary"` \| `"danger"` \| `"danger-quiet"` \| `"ghost"`), `size` (`"sm"` \| `"md"` \| `"lg"`), `type`, `icon`, `disabled`, `loading`, `href`, `tooltip` | 28, 36, or 40px tall. Renders `<a>` when `href` is set and it's not off, else `<button>`. `loading` shows a spinner and turns the button off. `icon` makes it square for a single `<svg>`, and `tooltip` then names it for screen readers too; without a `tooltip`, pass `aria-label` |
| `<ui:button-group>` | `label` | Joins the `<ui:button>`s inside into one strip. `label` says what the group is for |
| `<ui:split-button>` | `label`, `variant` (`"primary"` \| `"secondary"` \| `"danger"`), `size` (`"sm"` \| `"md"` \| `"lg"`), `type` (`"submit"`), `name`, `value`, `disabled`, `loading`, `align` (`"start"` \| `"center"` \| `"end"`), `side` (`"bottom"` \| `"top"`, for a bar at the bottom of the page), `menu_label` | A button joined to a menu of related actions, such as "Save and add another". Inside a `<form>` it shows a spinner and won't submit twice |
| `<ui:spinner>` | `size` (`"sm"` \| `"md"` \| `"lg"`), `label` (`"Loading"`) | `role="status"` |

```html
<ui:button type="submit">Save changes</ui:button>
<ui:button variant="danger-quiet" href="/incidents/1/delete/" tooltip="Delete this record">Delete</ui:button>
<ui:button icon variant="ghost" tooltip="Add"><svg viewBox="0 0 16 16" fill="currentColor"><path d="M7 3h2v4h4v2H9v4H7V9H3V7h4z"/></svg></ui:button>

<ui:button-group label="Range">
  <ui:button variant="secondary">Day</ui:button>
  <ui:button variant="secondary">Week</ui:button>
</ui:button-group>

<ui:split-button label="Save" name="_save" value="1" align="end">
  <ui:menu-item value="add_another" data-ui-submit-name="_addanother" data-ui-submit-value="1">Save and add another</ui:menu-item>
  <ui:menu-item value="continue" data-ui-submit-name="_continue" data-ui-submit-value="1">Save and continue editing</ui:menu-item>
</ui:split-button>
```

## Form fields

`<ui:field>` renders a bound [intake](intake.md) field with its label, required mark, help text, and errors. The other controls also work without a form struct: give one a `name` and a `label`, and it renders the same layout around itself, with the label, `hint`, and `error` tied to the input.

| Tag | Props | Notes |
|---|---|---|
| `<ui:field>` | `field`, `name`, `label`, `hint`, `error` (`str \| list`), `required`, `control_id`, `hide_label`, `orientation` (`"vertical"` \| `"horizontal"`) | With `:field`, renders that bound field. Without it, wraps the control you put inside; the label points at `id_<name>`, or at `control_id` |
| `<ui:input>` | `name`, `type` (`"text"`), `value`, `placeholder`, `label`, `hint`, `error`, `required`, `disabled`, `id`, `prefix`, `suffix`, `clearable`, `copyable`, `reveal_password` | Any text-like input. The last five put it in a `<ui:input-group>` |
| `<ui:textarea>` | `name`, `value`, `rows` (`4`), `placeholder`, `label`, `hint`, `error`, `required`, `disabled`, `id` | |
| `<ui:native-select>` | `name`, `choices`, `value`, `placeholder`, `label`, `hint`, `error`, `required`, `disabled`, `id` | The browser's own `<select>`. Takes `choices`, `<option>`s inside, or both |
| `<ui:input-group>` | `prefix`, `suffix`, `clearable`, `copyable`, `reveal_password` | One bordered box around an `<input>` of yours, with text or an icon at either end (`<x-slot:prefix>`, `<x-slot:suffix>`) and buttons to clear, copy, or show a password. The clear button hides while the input's `placeholder` is showing |
| `<ui:checkbox>` | `name`, `value` (`"on"`), `checked`, `disabled`, `label` (`str \| slot`), `description` | |
| `<ui:switch>` | `name`, `value` (`"on"`), `checked`, `disabled`, `label` (`str \| slot`), `description`, `align` (`"start"` \| `"end"`) | Submits like a checkbox. `align="end"` puts the switch at the right of its row, for a settings page |
| `<ui:segmented>` | `name`, `choices`, `value`, `label`, `disabled` | Two to five choices in one strip, on real radio inputs |
| `<ui:choice-card>` | `name`, `value`, `title` (`str \| slot`), `description`, `type` (`"radio"` \| `"checkbox"`), `checked`, `disabled` | A card around a real radio or checkbox |
| `<ui:otp-input>` | `name`, `length` (`6`), `value`, `label`, `hint`, `error`, `required`, `disabled`, `id` | One box per digit of a sign-in code, submitted as one value. Paste and one-time-code autofill work |
| `<ui:error-summary>` | `form`, `title` | Renders `form.top_errors` (non-field, hidden, and unknown-field errors) |

```html
<form method="post">
  {{ csrf_input }}
  <ui:error-summary :form="form" />
  <ui:field :field="form.title" />
  <ui:segmented name="status" label="Status" :choices="form.status.choices" :value="form.status.value" />
  <ui:button type="submit">File report</ui:button>
</form>
```

```html
<ui:input name="slug" label="Public link" value="lakefront-canoe" prefix="camp.example/" copyable />
<ui:input name="token" label="API token" value="djg_7f3a" reveal_password copyable />
<ui:input name="place" label="Location" value="Lakefron" error="No place called Lakefron." />
<ui:textarea name="notes" label="Notes" rows="3" hint="What happened, in order." />

<ui:checkbox name="notify" label="Email the director" checked />
<ui:switch name="public" label="Show on the public page" align="end" />
<ui:otp-input name="code" label="Sign-in code" hint="Six digits, sent to your phone." />

<ui:field name="photo" label="Photo" hint="Up to 5 MB">
  <input type="file" id="id_photo" name="photo">
</ui:field>
```

## Select and combobox

| Tag | Props | Notes |
|---|---|---|
| `<ui:select>` | `name`, `choices`, `value`, `placeholder`, `label`, `hint`, `error`, `required`, `disabled`, `id` | A styled list with typeahead. Takes `choices` (`{ value, label }` items), `<ui:select-item>`s, or both |
| `<ui:select-item>` | `value`, `label`, `description`, `disabled` | One option, for when you want a second line under it |
| `<ui:combobox>` | `name`, `choices`, `value`, `values`, `label`, `hint`, `error`, `placeholder`, `empty_text`, `multiple`, `required`, `disabled`, `clearable`, `creatable`, `create_label`, `src` | A list you search by typing. `multiple` takes `values`, and shows each choice as a removable chip in the box you type in. `clearable` adds an × while something is chosen |

```html
{% set tags = [{"value": "canoe", "label": "Canoe"}, {"value": "dock", "label": "Dock"}] %}
<ui:combobox name="lead" label="Lead" :choices="tags" value="dock" clearable />
<ui:combobox name="tags" label="Tags" :choices="tags" :values="['canoe']" multiple creatable clearable placeholder="Add tags" />

<ui:select name="visibility" label="Visibility" value="staff">
  <ui:select-item value="me" description="A private draft">Only me</ui:select-item>
  <ui:select-item value="staff" description="Counselors and directors">Staff</ui:select-item>
</ui:select>
```

**Search on the server:** `src="/autocomplete/"` asks `/autocomplete/?q=...` as people type, and expects `{ results: [{ id, text }] }`.

**Let people add options:** `creatable` offers `Create "..."` for text that isn't in the list. Choosing it adds that text as an option and submits it as the value, so check it on the server like any other input. To save it first and use the id you get back, listen for `create` in your own script, and pass your promise to `event.detail.waitUntil()`. Adding the option is then up to you:

```js
document.querySelector("ui-combobox[name=tags]").addEventListener("create", (event) => {
  event.detail.waitUntil(saveTag(event.detail.value));
});
```

## Overlays

These run on light-DOM custom elements in `ui/ui.js` (`@ui-sdk/web`), which handle the keyboard, focus trapping, Escape and outside clicks, typeahead, and ARIA. Their events (`valuechange`, `openchange`, `action`, `select`) don't bubble, so put `hx-trigger` on the custom element itself.

| Tag | Props | Notes |
|---|---|---|
| `<ui:dialog>` | `id`, `title` (`str \| slot \| none`), `description`, `trigger` (`str \| slot \| none`), `shortcut`, `open` | Opens with focus on its first field. `shortcut="Mod+K"` opens it from the keyboard. `<x-slot:trigger>`, `<x-slot:footer>` |
| `<ui:alert-dialog>` | `id`, `title` (`str \| slot`), `description`, `trigger` (`str \| slot \| none`), `confirm_label` (`"Confirm"`), `cancel_label` (`"Cancel"`), `danger` (`true`), `open` | Asks before something that can't be undone. An outside click doesn't close it. `<x-slot:trigger>`, `<x-slot:footer>` |
| `<ui:drawer>` | `id`, `title` (`str \| slot \| none`), `trigger` (`str \| slot \| none`), `side` (`"left"` \| `"right"` \| `"bottom"`), `open` | A sheet that slides in, for mobile navigation or filters. `<x-slot:trigger>`, `<x-slot:footer>` |
| `<ui:popover>` | `id`, `trigger` (`str \| slot \| none`), `title` (`str \| slot \| none`), `side` (`"bottom"` \| `"top"` \| `"left"` \| `"right"`), `align` (`"start"` \| `"center"` \| `"end"`), `open` | A panel beside its trigger. Flips when there's no room |
| `<ui:tooltip>` | `text`, `side` (`"top"` \| `"bottom"` \| `"left"` \| `"right"`), `shortcut` | Wraps one button or link |
| `<ui:menu>` | `id`, `trigger` (`str \| slot \| none`), `label` (`"Actions"`), `align` (`"start"` \| `"center"` \| `"end"`) | Holds the four tags below |
| `<ui:menu-item>` | `href`, `value`, `disabled`, `danger` | An action or a link. Takes an `<svg>` before its text and a `<ui:kbd>` after it |
| `<ui:menu-checkbox-item>` | `name`, `value`, `checked`, `disabled` | Turns on and off |
| `<ui:menu-label>` / `<ui:menu-separator>` | none | A heading, and a line between groups |
| `<ui:command>` | `placeholder`, `empty_text` | A command palette. `<ui-command-item data-ui-href="/path/">` goes there on Enter or a click. Inside a `<ui:dialog>`, the search field takes the place of the header, and `title` is read out but not shown |

```html
<ui:menu label="View">
  <ui:menu-label>Columns</ui:menu-label>
  <ui:menu-checkbox-item name="cols" value="status" checked>Status</ui:menu-checkbox-item>
  <ui:menu-checkbox-item name="cols" value="cabin">Cabin</ui:menu-checkbox-item>
  <ui:menu-separator />
  <ui:menu-item href="/incidents/export/">Export</ui:menu-item>
  <ui:menu-item danger>Delete view</ui:menu-item>
</ui:menu>

<ui:dialog title="Invite a counselor" description="They can report incidents right away." trigger="Invite">
  <ui:input name="email" type="email" label="Email" />
  <x-slot:footer>
    <ui-dialog-close><ui:button variant="secondary">Cancel</ui:button></ui-dialog-close>
    <ui:button>Send invite</ui:button>
  </x-slot:footer>
</ui:dialog>

<ui:alert-dialog id="discard-edits" title="Discard unsaved changes?" description="Your edits to this record will be lost." trigger="Discard">
  <x-slot:footer>
    <ui-alert-dialog-close><ui:button variant="secondary">Keep editing</ui:button></ui-alert-dialog-close>
    <ui-alert-dialog-close><ui:button variant="danger" href="/incidents/">Discard</ui:button></ui-alert-dialog-close>
  </x-slot:footer>
</ui:alert-dialog>

<ui:tooltip text="Edit incident" shortcut="E">
  <ui:button variant="ghost" size="sm" href="/incidents/1/change/">Edit</ui:button>
</ui:tooltip>
```

## Messages and progress

| Tag | Props | Notes |
|---|---|---|
| `<ui:alert>` | `tone` (`"info"` \| `"success"` \| `"warning"` \| `"error"` \| `"danger"`), `title` (`str \| slot \| none`), `icon` (`true`) | `role="alert"` for errors and warnings, else `role="status"`. `<x-slot:actions>` puts buttons at the end |
| `<ui:messages>` | `messages` (`list`) | [Flash messages](views.md) as a stack of alerts |
| `<ui:toast-region>` | `messages`, `placement` (`"top-start"` \| `"top-center"` \| `"top-end"` \| `"bottom-start"` \| `"bottom-center"` \| `"bottom-end"`) | The same messages as toasts, with no inline script |
| `<ui:progress>` | `value`, `max` (`100`), `label`, `show_value`, `tone` (`"accent"` \| `"success"` \| `"warning"` \| `"danger"`) | A native `<progress>`. Without a `value` it moves on its own, for work of unknown length |
| `<ui:skeleton>` | `variant` (`"text"` \| `"circle"` \| `"rect"`), `size` (`"sm"` \| `"md"` \| `"lg"`), `lines` (`1`) | Stands in for content that's loading. Holds still for people who ask for reduced motion |

```html
<ui:toast-region :messages="messages" />

<ui:alert tone="warning" title="The lake is closed">
  Swimming stops at the second buoy.
  <x-slot:actions><ui:button size="sm" variant="ghost" href="/notices/">See the notice</ui:button></x-slot:actions>
</ui:alert>

<ui:progress label="Reports closed" value="68" show_value />
<ui:skeleton lines="3" />
```

## Layout, navigation, and data

| Tag | Props | Notes |
|---|---|---|
| `<ui:assets>` | `nonce`, `css` (`true`), `js` (`true`) | Loads `ui/ui.css`, `ui/ui.js`, and `<meta property="csp-nonce">` |
| `<ui:card>` | `title` (`str \| slot \| none`), `subtitle`, `padding` (`"none"` \| `"sm"` \| `"md"`) | `<x-slot:header>`, `<x-slot:title>`, `<x-slot:actions>`, `<x-slot:footer>`. Use `padding="none"` around a table or a list of items |
| `<ui:table>` | `dense`, `striped` | Scrolls sideways when it's too wide. `<x-slot:head>`, `<x-slot:foot>`. Put `class="ui-num"` on number columns to line up their digits |
| `<ui:pagination>` | `page`, `param` (`"page"`), `base_query`, `compact` | Links for a [paginated](views.md#pages) `djugular.Page`. `compact` leaves out the page numbers, as phones always do |
| `<ui:tabs>` | `default_value`, `value`, `variant` (`"line"` \| `"pill"`) | `<ui:tab>`s go in `<x-slot:list>`, panels in the body |
| `<ui:tab>` / `<ui:tab-panel>` | `value`, `disabled` / `value` | A tab shows the panel with the same `value` |
| `<ui:breadcrumb>` / `<ui:breadcrumb-item>` | `label` (`"Breadcrumb"`) / `href`, `current` | |
| `<ui:item>` | `title` (`str \| slot`), `description`, `meta`, `href`, `dense` | A row that adapts to the width of its container. `<x-slot:leading>`, `<x-slot:trailing>` |
| `<ui:badge>` | `tone` (`"neutral"` \| `"info"` \| `"success"` \| `"warning"` \| `"danger"`), `variant` (`"soft"` \| `"solid"` \| `"outline"`), `size` (`"sm"` \| `"md"`) | `outline` shows its tone as a dot |
| `<ui:avatar>` | `src`, `alt`, `initials`, `size` (`"sm"` \| `"md"` \| `"lg"`) | Falls back to `initials`, then to the initials of `alt`, then to a person icon. Leave `alt` out when the name is right beside it |
| `<ui:kbd>` | none | A keyboard key |
| `<ui:separator>` | `label`, `orientation` (`"horizontal"` \| `"vertical"`) | |
| `<ui:disclosure>` | `summary` (`str \| slot`), `open` | Native `<details>` |
| `<ui:empty>` | `title`, `description` | Put buttons in the body, and an icon in `<x-slot:icon>` |

```html
<ui:breadcrumb>
  <ui:breadcrumb-item href="/camp/">Camp</ui:breadcrumb-item>
  <ui:breadcrumb-item current>Incidents</ui:breadcrumb-item>
</ui:breadcrumb>

<ui:card title="Recent activity" padding="none">
  <ui:item title="Blood in the boathouse" description="Robin changed Report" meta="21:12" href="/incidents/1/">
    <x-slot:leading><ui:avatar alt="Robin Hale" /></x-slot:leading>
  </ui:item>
  <ui:item title="Lights under the lake" description="Alex added canoe paddle" meta="18:20" href="/incidents/2/" />
</ui:card>

<ui:tabs variant="pill" default_value="week">
  <x-slot:list><ui:tab value="day">Day</ui:tab><ui:tab value="week">Week</ui:tab></x-slot:list>
  <ui:tab-panel value="day">Two reports.</ui:tab-panel>
  <ui:tab-panel value="week">Eleven reports.</ui:tab-panel>
</ui:tabs>

<ui:pagination :page="incidents" />
```

## Theme it

`ui/ui.css` uses `--ui-*` custom properties wrapped in zero-specificity `:where(...)` rules, sets `color-scheme` and `accent-color` automatically, and adapts to `prefers-color-scheme: dark` or an explicit `data-theme="dark"` / `data-theme="light"` attribute on `<html>`. Because defaults have zero specificity, a plain `:root` override in your own stylesheet works cleanly in both light and dark modes:

```css
:root {
  --ui-accent: #7f1d1d;
  --ui-accent-hover: #5c1414;
  --ui-accent-fg: #ffffff;
  --ui-ring: #991b1b;
  --ui-radius: 6px;
}
```

The tokens you're most likely to change:

| Token | Used for |
|---|---|
| `--ui-accent`, `--ui-accent-hover`, `--ui-accent-fg` | Primary buttons, checked controls, and the text on them |
| `--ui-ring` | Focus rings |
| `--ui-bg`, `--ui-surface`, `--ui-popup`, `--ui-control` | The page, cards, anything that floats, and the inside of inputs |
| `--ui-surface-subtle` | Hovered and highlighted rows, neutral badges |
| `--ui-text`, `--ui-muted` | Text |
| `--ui-border`, `--ui-border-strong` | Lines between things, and the edges of controls |
| `--ui-danger`, `--ui-danger-hover` | Destructive buttons |
| `--ui-ok-*`, `--ui-info-*`, `--ui-warn-*`, `--ui-err-*` | `bg`, `fg`, and `border` of each tone in badges and alerts |
| `--ui-radius`, `--ui-radius-sm`, `--ui-radius-lg` | Controls, small parts, and cards |
| `--ui-shadow`, `--ui-shadow-lg`, `--ui-shadow-xl`, `--ui-btn-shadow` | Cards and inputs, floating lists, dialogs, and buttons |
| `--ui-field-max` | How wide an input grows (`36rem`) |

## Interactive docs & Storybook (`ui docs`)

Run the built-in component docs and Storybook server against your app's own templates and styles:

```sh
blood run -- ui docs
blood run -- ui docs 127.0.0.1:8001
blood run -- ui docs --css /static/app/theme.css
```

`ui docs` serves a live preview of all 50 built-in `<ui:*>` components (with `⌘K` search, light/dark toggle, live accent switcher, copyable snippets, and Props & Slots tables extracted straight from each template's `{% props %}` header). Any `templates/ui/<name>.html` override you published with `ui publish` is rendered live and marked as overridden, and any `templates/components/<name>.html` (`<x:*>`) component in your project is discovered automatically under **App components**.

To add multi-state Storybook previews for your own `<x:*>` components, pass them directly to `djugular.ui.manage(app_stories())` (or `djugular.ui.DocsViewsWith(app_stories())`):

```blood
fn app_stories() -> Vec<djugular.ui.Story> {
    [
        djugular.ui.Story {
            slug: "incident-pill"
            title: "Incident pill"
            tag: "x:incident-pill"
            template_path: "components/incident-pill.html"
            description: "Compact status badge used across incident tables."
            examples: [
                djugular.ui.Example {
                    title: "States"
                    template: "<x:incident-pill status=\"open\" /> <x:incident-pill status=\"closed\" />"
                }
            ]
        }
    ]
}
```

You can also mount the docs directly inside your site's `Site` service during development (`djugular.ui.Docs` + `djugular.ui.DocsViews`). Mounted routes return `404` automatically whenever `Settings.debug` is `false`. For a dedicated public component docs site (where `Settings.debug` is `false`), use `djugular.ui.PublicDocsViews` (or `djugular.ui.PublicDocsViewsWith(stories)`):

```blood
@derive(djugular.Views)
pub service UiSite {
    @http.mount(path: "/__ui")
    fn ui_docs(mut r: http.At<djugular.ui.Docs.Http.Routes>) -> http.Response
}

layer UiSiteUrls: UiSite needs { djugular.Configuration, djugular.Request, djugular.templatelet.Templates } {
    fn ui_docs(mut r: http.At<djugular.ui.Docs.Http.Routes>) -> http.Response {
        provide { djugular.ui.DocsViews } { djugular.ui.Docs.Http.handle(mut r) }
    }
}
```

## Own a component (`ui publish`)

Project templates always take precedence over `djugular.ui.app().templates`. To copy any built-in component (or `css` / `js` for `ui/ui.css` / `ui/ui.js`) into your project so you can edit it freely:

```sh
blood run -- ui list
blood run -- ui publish button card alert-dialog combobox
blood run -- ui publish --all --dry-run
blood run -- ui publish button --diff
```

Flags:

- `--all`: publish every component template
- `--dir <path>`: target template directory (default: `templates`, or `static` for `css` and `js`)
- `--force`: overwrite existing local files
- `--dry-run`: show what would be written without changing files
- `--diff`: compare your local copy against the built-in template

## Third-party license

`ui/ui.js` bundles `@ui-sdk/web` and `@ui-sdk/core` (`0.1.0-beta.26`), licensed under the Apache License 2.0. Rebuilt via `scripts/vendor-ui-sdk.sh`.
