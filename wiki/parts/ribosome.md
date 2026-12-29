# ribosome

Internationalization and translation for Blood code and templates (ported from Django's `django.utils.translation`, `makemessages`/`compilemessages`, and Jinja's `{% trans %}` extension), named in [the naming pass](../sources/2026-12-28-josh-naming.md) and designed via [a blind 2x2 A/B test](../sources/2026-12-28-josh-ribosome.md).

## In the framework today

Built in [`src/djugular.ribosome/`](../../src/djugular.ribosome/types.blood) and [`src/djugular.templatelet/`](../../src/djugular.templatelet/parser.blood) as an opt-in sibling package (`djugular.ribosome.Configured`, `Compiled`, `manage()`), documented in [docs/ribosome.md](../../docs/ribosome.md).

- **Typed messages (`@derive(djugular.ribosome.Messages)`):** validates `{placeholders}` against variant fields (`str`, `i64`, `u64`, `f64` only), supports literal `{{`/`}}` escapes, requires `count: "field"` when a plural variant has more than one integer field, refuses duplicate `(ctx, text)` entries at compile time, exports `///` doc comments into `.po` translator comments, and emits `entries()` + pure `msg_call(value)`.
- **Explicit `Locale` handle & `Catalog` service (`default Disabled`):** `locale()` inside HTTP requests and `for_lang(code)` / `find_lang(code)` in `drip` jobs, `capillary` emails, and tests share the same API (`code`, `name`, `is_rtl`, `dir`, `say`, `gettext`, `ngettext`, `pgettext`, `npgettext`). Layers: `Compiled` (loads `.mo` from `Settings.i18n.locale_dirs`, falling back to `.po` when `debug: true`), positional `Memory([("es", po_src)])` for tests, and `Disabled`.
- **Single-pass interpolation & XSS defense:** single-pass `{name}` and Django `%(name)s` substitution (prevents `{cabin}` double-substitution injection), automatic `%(name)s` catalog key fallback, `gettext("") == ""`, and plain-text single-escape rendering in `templatelet` so neither user input nor untrusted translator markup can inject HTML.
- **Pure-Blood GNU `.po`/`.mo` & plural engine:** bounded recursive-descent `Plural-Forms` evaluator (1-, 2-, 3-, and 6-form languages such as Japanese, Spanish, Polish, Russian, and Arabic; safe on zero divisors and out-of-range indices), `.po` parser/merger/serializer preserving translations and obsolete `#~` entries, and binary GNU `.mo` compiler and bounds-checked LE/BE reader (skipping fuzzy entries).
- **Templates, negotiation, caching & switcher:** `templatelet` adds `{% trans ["ctx",] [var=expr] %}...{% pluralize [n] %}...{% endtrans %}` (stored out-of-line in `Template.trans_blocks` + `run_trans` to keep recursive `run_node` stack frames small), `_()`, `gettext`, `ngettext`, `pgettext`, `npgettext`, and lazy `{{ locale }}`, `{{ LANGUAGE_CODE }}`, `{{ LANGUAGE_BIDI }}`. Multi-language sites automatically add `Content-Language`, merge `Vary: Accept-Language, Cookie`, and isolate `{% cache %}` and `djugular.cache.page()` keys by normalized `locale.code` (single-language sites add zero `Vary` overhead). `djugular.ribosome.I18n` mounts CSRF-protected `POST /setlang/` (`303` redirect, safe `next`, `django_language` cookie).
- **CLI & startup checks:** `templatelet.extract_messages` AST extractor, `blood run -- makemessages [-l lang | --all] [--check]` (merging `Settings.i18n.messages`, parsed `.html` template ASTs, and model `label`/`help_text`), `blood run -- compilemessages [--check]` (plural-aware placeholder validation rejecting invented placeholders while allowing plural forms to omit `{n}`), and `djugular.ribosome.check()` in `runserver`.

## What Blood changes

- **Compile-time checked message enums without losing `.po` tooling:** `@derive(djugular.ribosome.Messages)` checks placeholders, field types, and ambiguous counts at compile time while keying standard GNU `.po`/`.mo` files by English source text + `msgctxt`, so translators keep Poedit/Weblate/Crowdin and `makemessages` needs no regex scanner for `.blood` files.
- **Pure trait dispatch for `Locale.say`:** because Blood traits are strictly pure (cannot declare `needs`), `Messages.msg_call(value)` returns plain data (`MsgCall`) and `Locale.say<M: Messages>` handles the `needs { Catalog }` lookup generically.
- **Out-of-line AST storage in `templatelet`:** storing `TransBlock` in `Template.trans_blocks` and delegating execution to `run_trans` keeps `NodeKind` and `run_node` stack frames lean so deeply recursive MiniJinja templates don't overflow the stack.

## Open

- **CLDR locale formatting:** locale-aware number, currency, percentage, and timezone-aware date/time formatting tables (deferred from v1 to avoid partial stubs).
- **URL-prefix routing and `hreflang`:** optional `/es/...` language-prefixed routes and `hreflang` helpers alongside cookie + `Accept-Language` negotiation.
