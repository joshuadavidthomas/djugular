# UI components

`djugular.ui` is a first-party set of server-rendered [templatelet components](templatelet.md#components) and a matching stylesheet (`ui/ui.css`). It ships ready to use through `djugular.App.templates` and `djugular.App.static_assets` with no JavaScript build step, and lets you copy any component into your own `templates/ui/` folder whenever you want to own it.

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

3. Include the stylesheet in your base layout:

```html
<link rel="stylesheet" href="{{ static("ui/ui.css") }}">
```

4. Optionally add `if djugular.ui.manage()? { return }` before `djugular.manage()?` in `main` to enable `ui list` and `ui publish`:

```blood
fn run_ui_cli() needs { std.sys.Env, std.sys.Fs, std.sys.Stdio } fails { djugular.Error } {
    if djugular.ui.manage()? { return }
}
```

## Components

Every component uses the `ui:` prefix (`<ui:button>`, `<ui:card>`, and so on) and passes extra attributes (`class`, `id`, `hx-*`, `aria-*`, `data-*`) through `attrs`.

| Tag | Props | Notes |
|---|---|---|
| `<ui:button>` | `variant` (`"primary"` \| `"secondary"` \| `"danger"` \| `"ghost"`), `size` (`"sm"` \| `"md"` \| `"lg"`), `type`, `disabled`, `href` | Renders `<a>` when `href` is set and not `disabled`, else `<button>` |
| `<ui:badge>` | `tone` (`"neutral"` \| `"info"` \| `"success"` \| `"warning"` \| `"danger"`), `size` (`"sm"` \| `"md"`) | Compact status pill |
| `<ui:card>` | `title` (`str \| slot \| none`), `subtitle`, `padding` (`"none"` \| `"sm"` \| `"md"`) | Supports `<x-slot:header>`, `<x-slot:title>`, `<x-slot:actions>`, `<x-slot:footer>` |
| `<ui:alert>` | `tone` (`"info"` \| `"success"` \| `"warning"` \| `"error"` \| `"danger"`), `title` (`str \| slot \| none`) | Uses `role="alert"` for errors/warnings and `role="status"` for info/success |
| `<ui:messages>` | `messages` (`list`) | Renders `djugular.messages` flash alerts (`<ui:messages :messages="messages" />`) |
| `<ui:error-summary>` | `form`, `title` | Renders `form.top_errors` (non-field, hidden, and unknown-field errors) |
| `<ui:field>` | `field`, `label`, `hint`, `hide_label` | Renders an [intake](intake.md) bound field (`<ui:field :field="form.title" />`) with label, help text, and errors |
| `<ui:table>` | `dense`, `striped` | Horizontal-scroll table wrapper with `<x-slot:head>` and `<x-slot:foot>` |
| `<ui:pagination>` | `page`, `param` (`"page"`), `base_query` | Renders a [paginated](views.md#pages) `djugular.Page` with prev/next links and count |
| `<ui:dialog>` | `id`, `title` (`str \| slot \| none`), `open` | Native `<dialog>` element with close button and `<x-slot:footer>` |
| `<ui:disclosure>` | `summary` (`str \| slot`), `open` | Native `<details>` / `<summary>` disclosure |
| `<ui:empty>` | `title`, `description` | Empty state with optional action slot |

```html
<ui:messages :messages="messages" />

<ui:card title="Report an incident">
  <form method="post">
    {{ csrf_input }}
    <ui:error-summary :form="form" />
    <ui:field :field="form.title" />
    <ui:field :field="form.screams" />
    <ui:button type="submit" variant="primary">File report</ui:button>
  </form>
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

Project templates always take precedence over `djugular.ui.app().templates`. To copy any built-in component (or `css` for `ui/ui.css`) into your project so you can edit it freely:

```sh
blood run -- ui list
blood run -- ui publish button card
blood run -- ui publish --all --dry-run
blood run -- ui publish button --diff
```

Flags:

- `--all`: publish every component template
- `--dir <path>`: target template directory (default: `templates`, or `static` for `css`)
- `--force`: overwrite existing local files
- `--dry-run`: show what would be written without changing files
- `--diff`: compare your local copy against the built-in template
