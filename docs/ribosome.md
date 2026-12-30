# Translation

ribosome is translation for Blood and templates. Declare your strings as a checked enum (`@derive(djugular.ribosome.Messages)`), translate through a `Locale` handle, and hand standard GNU gettext `.po` files to translators using Poedit, Weblate, or Crowdin.

## Set it up

`djugular.ribosome` is a package of its own, next to `djugular`. Add `Dep { name: "djugular.ribosome", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` to `deps` in your site's `package.blood`.

Declare your message enums, and list your languages and messages in a `djugular.ribosome.Setup`:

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

pub fn camp_languages() -> djugular.ribosome.Setup {
    djugular.ribosome.Setup {
        default_language: "en"
        languages: [
            djugular.ribosome.Language { code: "en", name: "English" }
            djugular.ribosome.Language { code: "es", name: "Español" }
            djugular.ribosome.Language { code: "pl", name: "Polski" }
            djugular.ribosome.Language { code: "ar", name: "العربية", rtl: true }
        ]
        locale_dirs: ["locale"]
        messages: CampMsg.entries()
    }
}
```

In `main`, provide `djugular.ribosome.Configured` with your `Setup`, then `djugular.ribosome.Compiled`, which loads `locale/<lang>/LC_MESSAGES/django.mo` at startup (falling back to `.po` files while `debug` is on). Let `djugular.ribosome.manage()` go before `djugular.manage()`, so it can run `makemessages` and `compilemessages`:

```blood
pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        tls.Unaudited
        djugular.Config(settings())
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        djugular.templatelet.Dir("templates")
        djugular.ribosome.Configured(camp_languages())
        djugular.ribosome.Compiled
        visitors.Server
    } {
        if djugular.ribosome.manage()? { return }
        djugular.manage()?
    }
}
```

`Compiled` is the site's `djugular.Translator`, which djugular asks for each request's language and for every translation in a template. Without it, `djugular.Host` provides `djugular.NoTranslator`: every request is in English and every message stays as it's written.

To let visitors switch languages, mount `djugular.ribosome.I18n` at `/i18n` (which serves `POST /i18n/setlang/`):

```blood
@derive(djugular.Views)
pub service I18nSite {
    @http.mount(path: "/i18n")
    fn i18n(mut r: http.At<djugular.ribosome.I18n.Http.Routes>) -> http.Response
}

layer I18nUrls: I18nSite needs { djugular.Web } {
    fn i18n(mut r: http.At<djugular.ribosome.I18n.Http.Routes>) -> http.Response {
        provide { djugular.ribosome.I18nViews } { djugular.ribosome.I18n.Http.handle(mut r) }
    }
}
```

`POST /i18n/setlang/` checks CSRF, validates `language` against `Setup.languages`, requires `next` to be a same-site path, sets the `django_language` cookie (`Path=/; Max-Age=31536000; SameSite=Lax`, plus `Secure` on HTTPS), and redirects with `303`.

## Typed messages in Blood

`@derive(djugular.ribosome.Messages)` checks your message enum at compile time:

- Every `{placeholder}` in `text`, `one`, or `many` must match a field on that variant (escape literal braces as `{{` and `}}`).
- Fields must be text or numbers (`str`, `i64`, `u64`, `f64`).
- Plural variants (`one` and `many`) need an integer field; if a variant has more than one, pick the count field with `count: "field"`.
- Duplicate `(ctx, text)` entries inside an enum fail to compile.
- Doc comments (`/// ...`) on variants go into `.po` files as translator notes (`#. ...`).

Call `djugular.ribosome.locale()` inside a view, or `djugular.ribosome.for_lang(code)` / `find_lang(code)` anywhere else, including `drip` jobs and `capillary` emails where there is no HTTP request:

```blood
fn roll_call(name: str, cabin: str, missing: u64) -> str needs { djugular.Web } {
    let t = djugular.ribosome.locale()
    let title = t.say(CampMsg.MissingCounselors)
    let hello = t.say(CampMsg.Welcome { name: name.clone(), cabin: cabin.clone() })
    let count = t.say(CampMsg.MissingCount { n: missing })
    "$title — $hello ($count)"
}

fn counselor_email_subject(preferred_lang: str, missing: u64) -> str needs { djugular.Translator } {
    let t = djugular.ribosome.for_lang(preferred_lang)
    t.say(CampMsg.MissingCount { n: missing })
}
```

A `Locale` exposes `t.code`, `t.name`, `t.is_rtl`, `t.dir` (`"rtl"` or `"ltr"`), typed `t.say(msg)`, and dynamic string lookups (`t.gettext`, `t.ngettext`, `t.pgettext`, `t.npgettext`) for model labels or gradual migration. Request shorthands `djugular.ribosome.say(msg)`, `gettext(msg)`, `ngettext(one, many, n)`, `pgettext(ctx, msg)`, and `npgettext(ctx, one, many, n)` delegate to `locale()`. All of them need only `djugular.Translator`, which every view has in `djugular.Web`; outside a request, such as in a `drip` job, list `djugular.Translator` in `needs`.

Interpolation runs in a single pass, so a user value like `"{cabin}"` cannot expand into another placeholder. `gettext("")` always returns `""` instead of exposing the `.po` header.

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

Inside `{% trans %}`, `{{ name }}` becomes `{name}` in the `.po` key, matching `CampMsg.Welcome` so Blood enums and HTML templates share one catalog entry. Both the translated text and every interpolated value are treated as plain text and HTML-escaped once on output, blocking XSS from user input or untrusted translator markup.

Every rendered template also gets lazy `{{ locale }}` (`code`, `name`, `is_rtl`, `dir`), `{{ LANGUAGE_CODE }}`, and `{{ LANGUAGE_BIDI }}`.

## Negotiation and caching

For each request, `ribosome` picks the visitor's language in order:

1. The language cookie (`Setup.cookie_name`, default `django_language`), if it matches a supported language.
2. The `Accept-Language` header, honoring RFC 9110 `q`-weights, `q=0` exclusions, case normalization, and script-aware subtag fallback (`es-MX` to `es`).
3. `Setup.default_language`.

When more than one language is configured, responses set `Content-Language` and merge `Accept-Language` and `Cookie` into `Vary` (single-language sites add no `Vary` headers). [`{% cache %}` fragments and `djugular.cache.page()`](cache.md) include `locale.code` in their cache keys so Spanish HTML is never served to an English visitor. djugular puts it there from `djugular.Translator`, so the cache works the same with or without ribosome.

## Plural rules and `.po` / `.mo` files

`ribosome` parses and merges `.po` files, evaluates bounded `Plural-Forms` C expressions (covering 1-, 2-, 3-, and 6-form languages such as Japanese, Spanish, Polish, Russian, and Arabic without crashing on bad formulas or division by zero), and compiles and reads binary GNU `.mo` files in pure Blood. Existing Django `.po` files that use `%(name)s` placeholders match alongside `{name}`.

Run the CLI commands to extract, check, and compile catalogs:

```sh
blood run -- makemessages -l es
blood run -- makemessages --all
blood run -- compilemessages
```

In CI, fail the build when `.po` catalogs are stale or when a translation invents an unknown placeholder (plural forms may omit `{n}`, such as `"One counselor is missing"`):

```sh
blood run -- makemessages --all --check
blood run -- compilemessages --check
```

`makemessages` extracts strings from `Setup.messages`, parsed `.html` template ASTs, and model `label`/`help_text` metadata instead of regex-scanning `.blood` files. Model labels and help text land in the `.po` files for translators, but `intake` forms and `morgue` don't look them up at runtime yet, so they still show the source text. Before `runserver` and `check`, `djugular.ribosome.manage()` runs `djugular.ribosome.check()` to catch misconfigured languages, conflicting singular/plural keys across enums, and missing production `.mo` files for non-default languages.

## Test it

Provide `djugular.ribosome.Configured(..)` and `djugular.ribosome.Memory([("es", po_source)])` in tests, with no files on disk:

```blood
test "translated greeting reorders placeholders" {
    let es = "msgid \"\"\nmsgstr \"Plural-Forms: nplurals=2; plural=(n != 1);\\n\"\n\nmsgid \"Welcome back, {name} ({cabin})\"\nmsgstr \"{cabin}: ¡hola, {name}!\"\n"
    provide { djugular.Host } {
        provide { djugular.ribosome.Configured(camp_languages()), djugular.ribosome.Memory([("es", es)]) } {
            let t = djugular.ribosome.for_lang("es")
            assert t.say(CampMsg.Welcome { name: "Ana", cabin: "Pino" }) == "Pino: ¡hola, Ana!"
        }
    }
}
```

> [!NOTE]
> Locale-specific CLDR date/number formatting tables and `/es/...` URL-prefix routing are not included in this version; keep URLs language-neutral (or mount prefixed routes explicitly) and format timestamps explicitly for your target timezone.
