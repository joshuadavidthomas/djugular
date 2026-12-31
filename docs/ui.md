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

4. Optionally add `if djugular.ui.manage()? { return }` before `djugular.manage()?` in `main` to enable `ui list` and `ui publish`:

```blood
fn run_ui_cli() needs { std.sys.Env, std.sys.Fs, std.sys.Stdio } fails { djugular.Error } {
    if djugular.ui.manage()? { return }
}
```

Every component uses the `ui:` prefix (`<ui:button>`, `<ui:card>`, and so on) and passes extra attributes (`class`, `id`, `hx-*`, `aria-*`, `data-*`) through `attrs`.

Note on `{% cache %}`: because `ui:` components use `attrs` and slots (which can carry per-visitor state or CSRF tokens), they are refused inside `{% cache %}` blocks. Cache data or plain HTML fragments instead.

## Actions and buttons

| Tag | Props | Notes |
|---|---|---|
| `<ui:button>` | `variant` (`"primary"` \| `"secondary"` \| `"danger"` \| `"danger-quiet"` \| `"ghost"`), `size` (`"sm"` \| `"md"` \| `"lg"`), `type`, `disabled`, `loading`, `href`, `tooltip` | Renders `<a>` when `href` is set and not `disabled`, else `<button>`. `loading: true` shows `<ui:spinner>` and disables the button; `tooltip="..."` wraps it in `<ui:tooltip>` |
| `<ui:split-button>` | `label`, `variant` (`"primary"` \| `"secondary"` \| `"danger"`), `size` (`"sm"` \| `"md"` \| `"lg"`), `type` (`"submit"`), `name`, `value`, `disabled`, `loading`, `align` (`"start"` \| `"center"` \| `"end"`), `side` (`"bottom"` \| `"top"`, for a bar at the bottom of the page), `menu_label` | Primary button joined to a `<ui:menu>` trigger for secondary actions (such as "Save and add another"). Automatically shows a spinner and prevents double-submission when inside a `<form>` |
| `<ui:spinner>` | `size` (`"sm"` \| `"md"` \| `"lg"`), `label` (`"Loading"`) | Accessible inline CSS spinner (`role="status"`) |

```html
<ui:split-button label="Save" name="_save" value="1" align="end">
  <ui:menu-item value="add_another" data-ui-submit-name="_addanother" data-ui-submit-value="1">Save and add another</ui:menu-item>
  <ui:menu-item value="continue" data-ui-submit-name="_continue" data-ui-submit-value="1">Save and continue editing</ui:menu-item>
</ui:split-button>

<ui:button variant="danger-quiet" href="/incidents/1/delete/" tooltip="Delete this record">Delete</ui:button>
```

## Forms and pickers

| Tag | Props | Notes |
|---|---|---|
| `<ui:field>` | `field`, `label`, `hint`, `hide_label`, `orientation` (`"vertical"` \| `"horizontal"`) | Renders an [intake](intake.md) bound field (`<ui:field :field="form.title" />`) with label, required mark, help text, and errors |
| `<ui:error-summary>` | `form`, `title` | Renders `form.top_errors` (non-field, hidden, and unknown-field errors) |
| `<ui:input-group>` | `prefix`, `suffix`, `clearable`, `copyable`, `reveal_password` | Wraps an `<input>` with leading/trailing text or `<x-slot:prefix>`/`<x-slot:suffix>`, plus optional progressive-enhancement clear, copy-to-clipboard, and password-reveal buttons |
| `<ui:segmented>` | `name`, `choices`, `value`, `label`, `disabled` | Compact button group for 2–5 mutually exclusive choices (native radio inputs styled as a segmented control) |
| `<ui:choice-card>` | `name`, `value`, `title` (`str \| slot`), `description`, `type` (`"radio"` \| `"checkbox"`), `checked`, `disabled` | Selectable card backed by a real radio or checkbox input (ideal for plans, settings, or conflict resolution) |
| `<ui:combobox>` | `name`, `choices`, `value`, `values`, `label`, `placeholder`, `empty_text`, `multiple`, `required`, `clearable`, `creatable`, `create_label`, `src` | Form-associated searchable dropdown (`choices` accepts `{ value, label }` items). With `multiple`, what is chosen is listed under the search in the same box, each with a remove button. Supports optional remote JSON search (`src="/autocomplete/?q=..."` returning `{ results: [{ id, text }] }`), and inline creation (`creatable: true`) |

```html
<form method="post">
  {{ csrf_input }}
  <ui:error-summary :form="form" />
  <ui:field :field="form.title" orientation="horizontal" />
  <ui:segmented name="status" label="Status" :choices="form.status.choices" :value="form.status.value" />
  <ui:input-group clearable>
    <x-slot:prefix>Search</x-slot:prefix>
    <input type="search" name="q" placeholder="Filter reports..." />
  </ui:input-group>
  <ui:combobox name="weapons" label="Weapons" :choices="weapons" :values="chosen_weapons" multiple creatable clearable />
  <ui:button type="submit" variant="primary">File report</ui:button>
</form>
```

## Overlays and feedback

Backed by light-DOM custom elements in `ui/ui.js` (`@ui-sdk/web`) for keyboard navigation, focus trapping, Escape/outside-click dismissal, roving focus, typeahead, and ARIA state. Note that `@ui-sdk/web` custom events (`valuechange`, `openchange`, `action`, `select`) do not bubble across ancestors — attach `hx-trigger` directly on the custom element itself.

| Tag | Props | Notes |
|---|---|---|
| `<ui:dialog>` | `id`, `title` (`str \| slot \| none`), `description`, `trigger` (`str \| slot \| none`), `shortcut`, `open` | Modal dialog with backdrop, focus trap, Escape/outside dismiss, optional `shortcut="Mod+K"`, `<x-slot:trigger>`, `<x-slot:footer>` |
| `<ui:alert-dialog>` | `id`, `title` (`str \| slot`), `description`, `trigger` (`str \| slot \| none`), `confirm_label` (`"Confirm"`), `cancel_label` (`"Cancel"`), `danger` (`true`), `open` | Non-light-dismiss confirmation dialog (`role="alertdialog"`) for destructive or discard actions; supports `<x-slot:trigger>` and `<x-slot:footer>` |
| `<ui:drawer>` | `id`, `title` (`str \| slot \| none`), `trigger` (`str \| slot \| none`), `side` (`"left"` \| `"right"` \| `"bottom"`), `open` | Slide-over sheet for mobile navigation, filter panels, or detail editors |
| `<ui:popover>` | `id`, `trigger` (`str \| slot \| none`), `title` (`str \| slot \| none`), `side` (`"bottom"` \| `"top"` \| `"left"` \| `"right"`), `align` (`"start"` \| `"center"` \| `"end"`), `open` | Anchored floating panel with auto-flip and light-dismiss |
| `<ui:tooltip>` | `text`, `side` (`"top"` \| `"bottom"` \| `"left"` \| `"right"`), `shortcut` | Accessible hover/focus tooltip wrapping a trigger button or link |
| `<ui:menu>` / `<ui:menu-item>` / `<ui:menu-checkbox-item>` | `id`, `trigger`, `label`, `align` (`"start"` \| `"center"` \| `"end"`) / `href`, `value`, `disabled`, `danger` / `name`, `value`, `checked`, `disabled` | Dropdown action menu with arrow-key roving focus, typeahead, and checkable items |
| `<ui:command>` | `placeholder`, `empty_text` | Fuzzy-filtered command palette (`<ui-command-item data-ui-href="/path/">` navigates on Enter/click) |
| `<ui:alert>` | `tone` (`"info"` \| `"success"` \| `"warning"` \| `"error"` \| `"danger"`), `title` (`str \| slot \| none`) | Uses `role="alert"` for errors/warnings and `role="status"` for info/success |
| `<ui:messages>` | `messages` (`list`) | Renders `djugular.messages` flash alerts inline (`<ui:messages :messages="messages" />`) |
| `<ui:toast-region>` | `messages`, `placement` (`"top-start"` \| `"top-center"` \| `"top-end"` \| `"bottom-start"` \| `"bottom-center"` \| `"bottom-end"`) | Live-region toast stack; emits `side`/`align` for `@ui-sdk/web` and hydrates `djugular.messages` declaratively without inline scripts |

```html
<ui:toast-region :messages="messages" />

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

## Navigation, layout and data

| Tag | Props | Notes |
|---|---|---|
| `<ui:assets>` | `nonce`, `css` (`true`), `js` (`true`) | Loads `ui/ui.css`, `ui/ui.js`, and `<meta property="csp-nonce">` |
| `<ui:card>` | `title` (`str \| slot \| none`), `subtitle`, `padding` (`"none"` \| `"sm"` \| `"md"`) | Supports `<x-slot:header>`, `<x-slot:title>`, `<x-slot:actions>`, `<x-slot:footer>` |
| `<ui:table>` | `dense`, `striped` | Horizontal-scroll table wrapper with `<x-slot:head>` and `<x-slot:foot>` |
| `<ui:pagination>` | `page`, `param` (`"page"`), `base_query` | Renders a [paginated](views.md#pages) `djugular.Page` with prev/next links and count |
| `<ui:tabs>` / `<ui:tab>` / `<ui:tab-panel>` | `default_value`, `value` / `value`, `disabled` / `value` | Accessible tablist with keyboard arrow/Home/End navigation |
| `<ui:disclosure>` | `summary` (`str \| slot`), `open` | Native `<details>` / `<summary>` disclosure |
| `<ui:breadcrumb>` / `<ui:breadcrumb-item>` | `label` (`"Breadcrumb"`) / `href`, `current` | Semantic breadcrumb nav (`<ol>`, `aria-current="page"` on the current item) |
| `<ui:item>` | `title` (`str \| slot`), `description`, `meta`, `href`, `dense` | Container-query adaptive row for timelines, recent activity, and mobile lists; supports `<x-slot:leading>` and `<x-slot:trailing>` |
| `<ui:badge>` | `tone` (`"neutral"` \| `"info"` \| `"success"` \| `"warning"` \| `"danger"`), `size` (`"sm"` \| `"md"`) | Compact status pill |
| `<ui:kbd>` | — | Styled keyboard shortcut keycap (`<ui:kbd>&#8984;K</ui:kbd>`) |
| `<ui:empty>` | `title`, `description` | Empty state with optional action slot |

```html
<ui:breadcrumb>
  <ui:breadcrumb-item href="/camp/">Camp</ui:breadcrumb-item>
  <ui:breadcrumb-item current>Incidents</ui:breadcrumb-item>
</ui:breadcrumb>

<ui:card title="Recent activity" padding="none">
  <ui:item title="Blood in the boathouse" description="Robin changed Report" meta="21:12" href="/incidents/1/" />
  <ui:item title="Lights under the lake" description="Alex added canoe paddle" meta="18:20" href="/incidents/2/" />
</ui:card>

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

Key tokens: `--ui-bg`, `--ui-surface`, `--ui-surface-subtle`, `--ui-border`, `--ui-border-strong`, `--ui-text`, `--ui-muted`, `--ui-accent`, `--ui-accent-hover`, `--ui-accent-fg`, `--ui-danger`, `--ui-danger-hover`, `--ui-ring`, `--ui-radius`, `--ui-radius-lg`, `--ui-shadow`, `--ui-shadow-lg`.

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
