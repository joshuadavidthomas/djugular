# Translation (`ribosome`)

`djugular.ribosome` is internationalization for Blood and templates. It combines compile-time checked message enums (`@derive(djugular.ribosome.Messages)`) and an explicit `Locale` handle with GNU gettext `.po` and binary `.mo` catalogs, so translators can keep using standard tools like Poedit, Weblate, or Crowdin.

## Set it up

Configure your supported languages and register your message enums in `Settings.i18n`:

```blood
@derive(djugular.ribosome.Messages)
pub enum CampMsg {
    /// Heading on the counselor watch board.
    @djugular.ribosome.Messages(text: "Missing counselors")
    MissingCounselors

    @djugular.ribosome.Messages(one: "{n} counselor is missing", many: "{n} counselors are missing")
    MissingCount { n: u64 }

    @djugular.ribosome.Messages(ctx: "lake shift", text: "Watch")
    LakeWatch

    @djugular.ribosome.Messages(ctx: "button", text: "Watch")
    WatchTape

    @djugular.ribosome.Messages(text: "Welcome back, {name} ({cabin})")
    Welcome { name: str, cabin: str }
}

fn i18n_settings() -> djugular.Settings {
    djugular.Settings {
        i18n: djugular.I18nOptions {
            default_language: "en"
            languages: [
                djugular.Language { code: "en", name: "English" }
                djugular.Language { code: "es", name: "Español" }
                djugular.Language { code: "pl", name: "Polski" }
                djugular.Language { code: "ar", name: "العربية", rtl: true }
            ]
            locale_dirs: ["locale"]
            messages: CampMsg.entries()
        }
        ..settings()
    }
}
```

In `main`, provide `djugular.ribosome.Compiled` to load `locale/<lang>/LC_MESSAGES/django.mo` at startup (falling back to `.po` files while `debug` is on). Without it, `djugular.ribosome.Catalog` defaults to `Disabled` and returns source strings.

To let visitors switch languages manually, mount `djugular.ribosome.I18n` at `/i18n` (exposing `POST /i18n/setlang/`):

```blood
@derive(djugular.Views)
pub service I18nSite {
    @http.mount(path: "/i18n")
    fn i18n(mut r: http.At<djugular.ribosome.I18n.Routes>) -> http.Response
}

layer I18nUrls: I18nSite needs { djugular.Web } {
    fn i18n(mut r: http.At<djugular.ribosome.I18n.Routes>) -> http.Response {
        provide { djugular.ribosome.I18nViews } { djugular.ribosome.I18n.handle(mut r) }
    }
}
```

`POST /i18n/setlang/` is CSRF-protected, checks `language` against `Settings.i18n.languages`, validates `next` as a same-site path, sets the `django_language` cookie (`Path=/; Max-Age=31536000; SameSite=Lax`, plus `Secure` on HTTPS), and redirects with `303`.

## Typed messages in Blood

`@derive(djugular.ribosome.Messages)` validates your message enum at compile time:

- Every `{placeholder}` in `text`, `one`, or `many` must match a field on that variant (escape literal braces as `{{` and `}}`).
- Fields must be text or numbers (`str`, `i64`, `u64`, `f64`).
- Plural variants (`one` + `many`) require an integer field; if a variant has more than one integer field, specify which one selects the plural form with `count: "field"`.
- Duplicate `(ctx, text)` entries inside an enum are rejected at compile time.
- Doc comments (`/// ...`) on variants are exported into `.po` files as translator comments (`#. ...`).

Use `djugular.ribosome.locale()` inside a view, or `djugular.ribosome.for_lang(code)` / `find_lang(code)` anywhere else—including `drip` background jobs and `capillary` emails where there is no HTTP request:

```blood
fn roll_call(name: str, cabin: str, missing: u64) -> str needs { djugular.Web } {
    let t = djugular.ribosome.locale()
    let title = t.say(CampMsg.MissingCounselors)
    let hello = t.say(CampMsg.Welcome { name: name.clone(), cabin: cabin.clone() })
    let count = t.say(CampMsg.MissingCount { n: missing })
    "$title — $hello ($count)"
}

fn counselor_email_subject(preferred_lang: str, missing: u64) -> str needs { djugular.Configuration, djugular.ribosome.Catalog } {
    let t = djugular.ribosome.for_lang(preferred_lang)
    t.say(CampMsg.MissingCount { n: missing })
}
```

A `Locale` gives you `t.code`, `t.name`, `t.is_rtl`, `t.dir` (`"rtl"` or `"ltr"`), typed `t.say(msg)`, and dynamic string lookups (`t.gettext`, `t.ngettext`, `t.pgettext`, `t.npgettext`) for model labels or gradual migration. Request shorthands `djugular.ribosome.say(msg)`, `gettext(msg)`, `ngettext(one, many, n)`, `pgettext(ctx, msg)`, and `npgettext(ctx, one, many, n)` delegate to `locale()`.

Interpolation runs in a **single pass** (never sequential `.replace()`), so a user value like `"{cabin}"` cannot expand into another placeholder. `gettext("")` always returns `""` and never exposes the `.po` header.

## Templates

In `templatelet`, use `_("...")`, `gettext`, `ngettext`, `pgettext`, `npgettext`, and Jinja's `{% trans %}` block:

```html
<html lang="{{ locale.code }}" dir="{{ locale.dir }}">
  <h1>{{ _("Missing counselors") }}</h1>
  <p>{% trans name=name, cabin=cabin %}Welcome back, {{ name }} ({{ cabin }}){% endtrans %}</p>
  <p>{% trans n=missing %}{{ n }} counselor is missing{% pluralize n %}{{ n }} counselors are missing{% endtrans %}</p>
  <b>{{ pgettext("lake shift", "Watch") }}</b>
  <button>{% trans "button" %}Watch{% endtrans %}</button>
</html>
```

Inside `{% trans %}`, `{{ name }}` becomes `{name}` in the `.po` key—the exact same key as `CampMsg.Welcome`—so Blood enums and HTML templates share one catalog entry. Both the translated catalog text and every interpolated value are treated as plain text and HTML-escaped once on output, blocking XSS from either user input or untrusted translator markup.

Every rendered template also gets lazy `{{ locale }}` (`code`, `name`, `is_rtl`, `dir`), `{{ LANGUAGE_CODE }}`, and `{{ LANGUAGE_BIDI }}`.

## Negotiation and caching

For each request, `ribosome` picks the visitor's language in order:

1. The language cookie (`Settings.i18n.cookie_name`, default `django_language`), if it matches a supported language.
2. The `Accept-Language` header, honoring RFC 9110 `q`-weights, `q=0` exclusions, case normalization, and script-aware subtag fallback (`es-MX` → `es`).
3. `Settings.i18n.default_language`.

When more than one language is configured:

- Responses automatically carry `Content-Language` and merge `Accept-Language` and `Cookie` into `Vary` (single-language sites add no `Vary` headers).
- `{% cache %}` template fragments and `djugular.cache.page()` automatically include the normalized `locale.code` in their cache key so Spanish HTML is never served to an English visitor.

## Plural rules and `.po` / `.mo` files

`ribosome` includes a pure-Blood `.po` parser/merger, a bounded `Plural-Forms` C-expression evaluator (supporting 1-, 2-, 3-, and 6-form languages such as Japanese, Spanish, Polish, Russian, and Arabic without crashing on malformed formulas or division by zero), and a pure-Blood binary GNU `.mo` compiler and reader. Existing Django `.po` files that use `%(name)s` placeholders are matched automatically alongside `{name}`.

Run the CLI commands to extract, check, and compile catalogs:

```sh
blood run -- makemessages -l es
blood run -- makemessages --all
blood run -- compilemessages
```

In CI, fail the build when `.po` catalogs are stale or when a translation invents an unknown placeholder (plural forms are allowed to omit `{n}`, such as `"One counselor is missing"`):

```sh
blood run -- makemessages --all --check
blood run -- compilemessages --check
```

`makemessages` extracts strings from `Settings.i18n.messages`, parsed `.html` template ASTs, and model `label`/`help_text` metadata—no fragile regex scanning of `.blood` files. `runserver` runs `djugular.ribosome.check()` automatically to catch misconfigured languages, conflicting singular/plural keys across enums, and missing production `.mo` files for non-default languages.

## Testing

Provide `djugular.ribosome.Memory([("es", po_source)])` in tests—no files on disk required:

```blood
test "translated greeting reorders placeholders" {
    let es = "msgid \"\"\nmsgstr \"Plural-Forms: nplurals=2; plural=(n != 1);\\n\"\n\nmsgid \"Welcome back, {name} ({cabin})\"\nmsgstr \"{cabin}: ¡hola, {name}!\"\n"
    provide { djugular.Host } {
        provide { djugular.Config(i18n_settings()), djugular.ribosome.Memory([("es", es)]) } {
            let t = djugular.ribosome.for_lang("es")
            assert t.say(CampMsg.Welcome { name: "Ana", cabin: "Pino" }) == "Pino: ¡hola, Ana!"
        }
    }
}
```

> [!NOTE]
> Locale-specific CLDR date/number formatting tables and `/es/...` URL-prefix routing are not included in this version; keep URLs language-neutral (or mount prefixed routes explicitly) and format timestamps explicitly for your target timezone.
