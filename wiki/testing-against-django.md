# Testing against Django

djugular is tested against saved results from real Django, which Josh agreed to ([source](sources/2026-12-23-josh-port-shape.md)). The rest of this page is an agent's research and proposal, apart from [no Python in the project](sources/2026-12-23-josh-no-python.md).

## In the framework today

templatelet has [512 cases as JSON](../src/djugular.templatelet/cases/README.md), and `blood test` compares them all:

- **212 from MiniJinja's own tests.** 17 of them expect something else than MiniJinja gives, and each says why.
- **198 from [Django's own template tests](raw/2026-12-23-django-template-suite-cases.md),** for the 12 filters that come from Django, rewritten in Jinja. One differs on purpose.
- **102 that an agent wrote,** and ran through Jinja 3.1.6.

intake has [two more files](../src/djugular.intake/cases/README.md), made by running Django 6.1.4's forms outside the project: the HTML of one form in six states, and Django's answer to 224 values.

hemorm has [135 saved query cases](../src/djugular.hemorm/cases/README.md) from Django 6.1.4 against SQLite (`src/djugular.hemorm/django_cases_tests.blood`): lookups, SQLite wildcard escaping (`%`, `_`, `\`), `exclude` and `~Q` with `NULL`s, 1-hop and 2-hop cross-relation FK filters/excludes, M2M chaining/excludes/distinct, ordering, slicing, `first`/`last`/`count`/`exists`, full/nullable/empty/sliced aggregates, `values_list`, reverse-FK `with_count` annotations, and `F()` updates. Two cases (`contains_lower_b`, `startswith_bell`) differ on purpose because hemorm keeps `contains` and `startswith` case-sensitive on SQLite (matching PostgreSQL), whereas Django's SQLite backend uses case-insensitive `LIKE`.

bloodline has [31 saved autodetector scenarios](../src/djugular.bloodline/cases/README.md) from Django 6.1.4's `MigrationAutodetector` (`src/djugular.bloodline/django_cases_tests.blood`): FK creation/deletion ordering, self-referential and circular FKs, field/model renames (including M2M targets and `unique_together` fields), column/table/constraint/index/on_delete/target alterations, M2M add/remove/retarget, cross-app dependencies, and default-only edits. Each scenario also runs forward on SQLite, verifies the resulting schema matches fresh `create_tables` (and that populated M2M rows survive target model rename), checks that zero leftover changes remain, and rolls back cleanly to `zero`. Five scenarios differ on purpose in operation shape while reaching the same schema: cycle-breaker choice on circular FK create/delete, deleting child before parent directly instead of dropping the FK first, updating `unique_together` field names in-place inside `RenameField`, and skipping non-schema default-only changes.

## After the move to Jinja

Templates [are Jinja now](sources/2026-12-23-josh-jinja.md), so most of the 1,399 cases saved before tested a language djugular doesn't have. They're gone, along with the ones from [Django Rusty Templates (Agentic)](other-ports.md#django-rusty-templates-agentic). [MiniJinja's](raw/2026-12-23-jinja-and-minijinja.md#tests) took their place, as [Josh agreed](sources/2026-12-23-josh-template-api.md). They're Apache-2.0, and [the license](../src/djugular.templatelet/cases/LICENSE-minijinja) is beside them.

Testing against real Django now covers templates (198 Django filter cases alongside 212 MiniJinja and 102 Jinja cases), forms (224 validation values + 6 form states), the ORM (135 query cases), and migrations (31 autodetector scenarios).

## How it works

Each case holds an input and the result real Django gave. Blood's tests read the files and compare. The project holds only the results, never Python that makes them. Whoever needs more runs Django outside the project and commits the JSON, which Josh [agreed to](raw/2026-12-23-josh-django-results.md#josh). The cost is that nobody can remake the files from the project alone.

## How much can be saved

For templates, most of it. An agent ran Django 6.1.4's own template tests and recorded every template render: of 950 distinct ones, **776 (82%) use only plain data**, so they can be saved as JSON. The commonest thing in the other 174 is a date or time (up to 85 of them), which a saved case can write as tagged text. The rest use Python objects made for the test, such as a class whose `__getitem__` raises. ([Measurement, its limits and the script](raw/2026-12-23-django-template-suite-measurement.md))

The [recording](raw/2026-12-23-django-template-suite-cases.md#what-was-saved) that followed kept 1,244 cases, because it also saves direct calls to filters. templatelet's 198 come from it. It has dates and times as tagged text, and leaves out whatever depends on the clock, on chance or on the test project's URLs.

That count is only from `template_tests`. [Django Rusty Templates (Agentic)](raw/2026-12-21-django-rusty-templates-agentic.md#djangos-own-tests) also runs Django's admin, forms and contrib suites, which render templates too, so recording those would give more cases. Nobody has measured how many of them are plain data.

Nothing similar has been measured for the ORM or migrations. The natural things to save there are the SQL Django produces for a query, and the operations its autodetector finds between two sets of models.

## Who else does this

- **[Laravel for Rust](other-ports.md#laravel-for-rust-and-go)** has 4,472 validation cases captured from PHP Laravel, committed to its repository, and [a page of deliberate differences](raw/2026-12-22-laravel-rust.md#tests-against-php-laravel).
- **[Django Rusty Templates](other-ports.md#django-rusty-templates)** renders each template with both engines in the same test. That works because it runs inside Python; djugular doesn't.
- **[Its agentic fork](other-ports.md#django-rusty-templates-agentic)** also has [39 cases saved as JSON](raw/2026-12-21-django-rusty-templates-agentic.md#saved-cases), which a script checks against Django and its Python-free core has to match. They pass with Django 6.1.4, and templatelet used them until it moved to Jinja.

## The cases

- **One JSON case per render:** the templates, the context, Django's settings that matter (such as `string_if_invalid`), and either the output or the kind of error.
- **Error cases** compare the wording and the line too, which turned out to be easy.
- **Differences on purpose** are kept as cases that say why, and are listed in the part's page. Any other case that fails is a bug.

Saved cases copy templates from Django's tests, so they're under [Django's license](what-djugular-is.md#license).
