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

`<ui:assets>` emits `<meta property="csp-nonce" nonce="...">` (which the runtime reads for any dynamic style sheets), `<link rel="stylesheet" href="{{ static("ui/ui.css") }}">`, and `<script src="{{ static("ui/ui.js") }}" defer ...></script>`. Because `ui/ui.js` is bundled into one file with no relative chunk imports, content-hashed filenames in production (`debug: false`) work without 404s, and htmx partial swaps upgrade newly inserted custom elements automatically without needing per-partial script nonces.

4. Optionally add `if djugular.ui.manage()? { return }` before `djugular.manage()?` in `main` to enable `ui list` and `ui publish`:

```blood
fn run_ui_cli() needs { std.sys.Env, std.sys.Fs, std.sys.Stdio } fails { djugular.Error } {
    if djugular.ui.manage()? { return }
}
```

## Components

Every component uses the `ui:` prefix (`<ui:button>`, `<ui:card>`, and so on) and passes extra attributes (`class`, `id`, `hx-*`, `aria-*`, `data-*`) through `attrs`.

### Static and form components

| Tag | Props | Notes |
|---|---|---|
| `<ui:assets>` | `nonce`, `css` (`true`), `js` (`true`) | Loads `ui/ui.css`, `ui/ui.js`, and `<meta property="csp-nonce">` |
| `<ui:button>` | `variant` (`"primary"` \| `"secondary"` \| `"danger"` \| `"ghost"`), `size` (`"sm"` \| `"md"` \| `"lg"`), `type`, `disabled`, `href` | Renders `<a>` when `href` is set and not `disabled`, else `<button>` |
| `<ui:badge>` | `tone` (`"neutral"` \| `"info"` \| `"success"` \| `"warning"` \| `"danger"`), `size` (`"sm"` \| `"md"`) | Compact status pill |
| `<ui:card>` | `title` (`str \| slot \| none`), `subtitle`, `padding` (`"none"` \| `"sm"` \| `"md"`) | Supports `<x-slot:header>`, `<x-slot:title>`, `<x-slot:actions>`, `<x-slot:footer>` |
| `<ui:alert>` | `tone` (`"info"` \| `"success"` \| `"warning"` \| `"error"` \| `"danger"`), `title` (`str \| slot \| none`) | Uses `role="alert"` for errors/warnings and `role="status"` for info/success |
| `<ui:messages>` | `messages` (`list`) | Renders `djugular.messages` flash alerts inline (`<ui:messages :messages="messages" />`) |
| `<ui:error-summary>` | `form`, `title` | Renders `form.top_errors` (non-field, hidden, and unknown-field errors) |
| `<ui:field>` | `field`, `label`, `hint`, `hide_label` | Renders an [intake](intake.md) bound field (`<ui:field :field="form.title" />`) with label, help text, and errors |
| `<ui:table>` | `dense`, `striped` | Horizontal-scroll table wrapper with `<x-slot:head>` and `<x-slot:foot>` |
| `<ui:pagination>` | `page`, `param` (`"page"`), `base_query` | Renders a [paginated](views.md#pages) `djugular.Page` with prev/next links and count |
| `<ui:disclosure>` | `summary` (`str \| slot`), `open` | Native `<details>` / `<summary>` disclosure |
| `<ui:empty>` | `title`, `description` | Empty state with optional action slot |

### Interactive components (`@ui-sdk/web`)

Backed by light-DOM custom elements in `ui/ui.js` for keyboard navigation, focus trapping, Escape/outside-click dismissal, roving focus, typeahead, and ARIA state. Note that `@ui-sdk/web` custom events (`valuechange`, `openchange`, `action`) do not bubble across ancestors — attach `hx-trigger` directly on the custom element itself.

| Tag | Props | Notes |
|---|---|---|
| `<ui:dialog>` | `id`, `title` (`str \| slot \| none`), `description`, `trigger` (`str \| slot \| none`), `shortcut`, `open` | Modal dialog with backdrop, focus trap, Escape/outside dismiss, optional `shortcut="Mod+K"`, `<x-slot:trigger>`, `<x-slot:footer>` |
| `<ui:drawer>` | `id`, `title` (`str \| slot \| none`), `trigger` (`str \| slot \| none`), `side` (`"left"` \| `"right"` \| `"bottom"`), `open` | Slide-over sheet for mobile navigation or filter panels |
| `<ui:menu>` / `<ui:menu-item>` | `id`, `trigger` (`str \| slot \| none`), `label` / `href`, `value`, `disabled`, `danger` | Dropdown action menu with arrow-key roving focus and typeahead |
| `<ui:tabs>` / `<ui:tab>` / `<ui:tab-panel>` | `default_value`, `value` / `value`, `disabled` / `value` | Accessible tablist with keyboard arrow/Home/End navigation |
| `<ui:popover>` | `id`, `trigger` (`str \| slot \| none`), `title` (`str \| slot \| none`), `open` | Anchored floating panel with auto-flip and light-dismiss |
| `<ui:combobox>` | `name`, `choices`, `value`, `label`, `placeholder`, `empty_text`, `multiple`, `required` | Form-associated searchable dropdown (`choices` accepts `field.choices` `{ value, label }` items; submits natively in `<form>` and htmx) |
| `<ui:command>` | `placeholder`, `empty_text` | Fuzzy-filtered command palette (`<ui-command-item data-ui-href="/path/">` navigates on Enter/click) |
| `<ui:toast-region>` | `messages`, `placement` (`"top-start"` \| `"top-center"` \| `"top-end"` \| `"bottom-start"` \| `"bottom-center"` \| `"bottom-end"`) | Live-region toast stack; emits `side`/`align` for `@ui-sdk/web` and hydrates `djugular.messages` declaratively without inline scripts |

Note on `{% cache %}`: because `ui:` components use `attrs` and slots (which can carry per-visitor state or CSRF tokens), they are refused inside `{% cache %}` blocks. Cache data or plain HTML fragments instead.

```html
<ui:toast-region :messages="messages" />

<ui:card title="Report an incident">
  <x-slot:actions>
    <ui:menu label="More">
      <ui:menu-item href="/incidents/export/">Export JSON</ui:menu-item>
      <ui:menu-item danger>Archive</ui:menu-item>
    </ui:menu>
  </x-slot:actions>

  <ui:tabs default_value="report">
    <x-slot:list>
      <ui:tab value="report">Report</ui:tab>
      <ui:tab value="notes">Notes</ui:tab>
    </x-slot:list>
    <ui:tab-panel value="report">
      <form method="post">
        {{ csrf_input }}
        <ui:error-summary :form="form" />
        <ui:field :field="form.title" />
        <ui:combobox name="reporter" label="Reporter" :choices="form.reporter.choices" :value="form.reporter.value" />
        <ui:button type="submit" variant="primary">File report</ui:button>
      </form>
    </ui:tab-panel>
    <ui:tab-panel value="notes">
      <p>Keep notes factual.</p>
    </ui:tab-panel>
  </ui:tabs>
</ui:card>

<ui:pagination :page="incidents" />
```

## Theme it

`ui/ui.css` uses `--ui-*` custom properties and adapts automatically to `prefers-color-scheme: dark` (or an explicit `data-theme="dark"` / `data-theme="light"` attribute on `<html>`). Override the tokens in your own stylesheet after `ui/ui.css`:

```css
:root {
  --ui-accent: #7f1d1d;
  --ui-accent-hover: #5c1414;
  --ui-radius: 6px;
}
```

## Own a component (`ui publish`)

Project templates always take precedence over `djugular.ui.app().templates`. To copy any built-in component (or `css` / `js` for `ui/ui.css` / `ui/ui.js`) into your project so you can edit it freely:

```sh
blood run -- ui list
blood run -- ui publish button card dialog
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
