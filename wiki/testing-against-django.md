# Testing against Django

djugular is tested against saved results from real Django, which Josh agreed to ([source](sources/2026-12-23-josh-port-shape.md)). The rest of this page is an agent's research and proposal, apart from [no Python in the project](sources/2026-12-23-josh-no-python.md).

## In the framework today

templatelet has [1,399 cases as JSON](../src/templatelet/cases/README.md), and `blood test` compares them all:

- **1,244 from [Django's own template tests](raw/2026-12-23-django-template-suite-cases.md).** 393 match, 850 need a tag or filter that isn't built, and one differs on purpose. The test holds the number still waiting, so it fails if something that worked stops working.
- **39 from [Django Rusty Templates (Agentic)](other-ports.md#django-rusty-templates-agentic).**
- **116 that an agent wrote** and [ran through Django 6.1.4](raw/2026-12-23-templatelet-first-slice.md#results-from-django).

## After the move to Jinja

Templates [are Jinja now](sources/2026-12-23-josh-jinja.md), so most of the cases above test a language djugular won't have. Proposed:

- **Save MiniJinja's cases instead.** It has [230 files of templates with their values](raw/2026-12-23-jinja-and-minijinja.md#tests), and what each should give, already saved. They're Apache-2.0, so the license comes with them.
- **Keep Django's cases for the filters that stay,** such as `date` and `floatformat`. Many of them call the filter directly, with no template.
- **Delete the rest** when the Jinja engine replaces the one they test.

Testing against real Django still holds for the ORM, migrations and forms.

## How it works

Each case holds an input and the result real Django gave. Blood's tests read the files and compare. The project holds only the results, never Python that makes them. Whoever needs more runs Django outside the project and commits the JSON, which Josh [agreed to](raw/2026-12-23-josh-django-results.md#josh). The cost is that nobody can remake the files from the project alone.

## How much can be saved

For templates, most of it. An agent ran Django 6.1.4's own template tests and recorded every template render: of 950 distinct ones, **776 (82%) use only plain data**, so they can be saved as JSON. The commonest thing in the other 174 is a date or time (up to 85 of them), which a saved case can write as tagged text. The rest use Python objects made for the test, such as a class whose `__getitem__` raises. ([Measurement, its limits and the script](raw/2026-12-23-django-template-suite-measurement.md))

The [recording](raw/2026-12-23-django-template-suite-cases.md#what-was-saved) that followed kept 1,244 cases, because it also saves direct calls to filters. It has dates and times as tagged text, and leaves out whatever depends on the clock, on chance or on the test project's URLs.

That count is only from `template_tests`. [Django Rusty Templates (Agentic)](raw/2026-12-21-django-rusty-templates-agentic.md#djangos-own-tests) also runs Django's admin, forms and contrib suites, which render templates too, so recording those would give more cases. Nobody has measured how many of them are plain data.

Nothing similar has been measured for the ORM or migrations. The natural things to save there are the SQL Django produces for a query, and the operations its autodetector finds between two sets of models.

## Who else does this

- **[Laravel for Rust](other-ports.md#laravel-for-rust-and-go)** has 4,472 validation cases captured from PHP Laravel, committed to its repository, and [a page of deliberate differences](raw/2026-12-22-laravel-rust.md#tests-against-php-laravel).
- **[Django Rusty Templates](other-ports.md#django-rusty-templates)** renders each template with both engines in the same test. That works because it runs inside Python; djugular doesn't.
- **[Its agentic fork](other-ports.md#django-rusty-templates-agentic)** also has [39 cases saved as JSON](raw/2026-12-21-django-rusty-templates-agentic.md#saved-cases), which a script checks against Django and its Python-free core has to match. They pass with Django 6.1.4, and templatelet uses them.

## The cases

- **One JSON case per render:** the templates, the context, Django's settings that matter (such as `string_if_invalid`), and either the output or the kind of error.
- **Error cases** compare Django's wording and line too, which turned out to be easy. Where templatelet says it better, the case is a test in Blood instead.
- **Differences on purpose are listed** in the part's page with a reason. A case that fails and isn't on the list is a bug.

Saved cases copy templates from Django's tests, so they're under [Django's license](what-djugular-is.md#license).
