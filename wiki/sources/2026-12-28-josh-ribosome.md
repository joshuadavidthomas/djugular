# Josh: ribosome (translation / i18n)

After Auth Pack #2 shipped, Josh picked translation (`ribosome`) next and approved building the synthesized Proposal B design following a blind 2x2 A/B test.

## Blind 2x2 A/B test

Two competing specifications were evaluated blind by Claude Opus 5.6 and GPT 6.3 Astra (each writing a Camp Redwater module and scoring first-try guessability, safety & i18n correctness, expressiveness, and fit with Blood 0.0.21 and djugular, out of 40):

| Evaluator | Proposal A (String Gettext + Ambient `Language`) | Proposal B (`@derive(Messages)` + Explicit `Locale`) |
|---|---:|---:|
| Claude Opus 5.6 | 21 / 40 | 26 / 40 |
| GPT 6.3 Astra | 23 / 40 | 27 / 40 |
| **Average** | **22.0 / 40** | **26.5 / 40** |

Proposal B won on both models, and Opus compiled a working `@derive(djugular.ribosome.Messages)` probe on Blood 0.0.21. Both evaluators surfaced key fixes that were folded into the built design:

1. **Single `Messages` trait & honest `needs`:** one trait (`entries()` + pure `msg_call(value)`), `Locale.say` / `gettext` declaring `needs { djugular.ribosome.Catalog }`, positional `Memory([...])`, `Locale.dir` (`"rtl"`/`"ltr"`), and `find_lang(code) -> Option<Locale>` alongside fallback `for_lang(code)`.
2. **Strict compile-time derive rules:** only `str`, `i64`, `u64`, `f64` variant fields; literal `{{`/`}}` brace escapes; explicit `count: "field"` when a plural variant has multiple integer fields; variant `///` doc comments exported into `.po` translator comments.
3. **Single-pass interpolation & plain-text XSS defense:** never sequential `.replace()` (blocks `{cabin}` double-substitution injection), automatic `%(name)s` fallback for existing Django `.po` files, `gettext("") == ""`, and HTML-escaping both catalog text and interpolated values once in `templatelet`.
4. **Bounded plural evaluator & binary `.mo` validation:** recursive-descent `Plural-Forms` parser with bounded depth, zero-divisor safety, and clamped `< nplurals` results; strict offset/length bounds checks in `.mo` decoding; fuzzy entries skipped on compile.
5. **Plural-aware placeholder checks & Jinja `{% trans %}`:** bare-string context `{% trans "ctx" %}` (no clash with variable `ctx`), AST-based `templatelet.extract_messages`, rejecting invented translator placeholders while allowing plural forms to omit `{n}`.
6. **Cache isolation & `Vary` discipline:** `{% cache %}` and `djugular.cache.page()` automatically include normalized `locale.code`; `Content-Language` and merged `Vary: Accept-Language, Cookie` are added only when `languages.len() > 1`.
7. **Honest v1 scope:** CLDR date/number formatting tables and `/es/...` URL-prefix routing left explicitly out of scope for now rather than shipping partial stubs.

## What Josh decided

- Picked `ribosome` (translation) next and approved the synthesized Proposal B spec ("looks good").
