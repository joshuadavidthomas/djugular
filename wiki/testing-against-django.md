# Testing against Django

djugular is tested against saved results from real Django, which Josh agreed to ([source](sources/2026-12-23-josh-port-shape.md)). The rest of this page is an agent's research and proposal.

## In the framework today

Nothing is built yet.

## How it works

A script runs real Django once and saves each input with the result Django gave. Blood's tests read those files and compare. Python is needed to make the files, not to run the tests.

## How much can be saved

For templates, most of it. An agent ran Django 6.1.4's own template tests and recorded every template render: of 950 distinct ones, **776 (82%) use only plain data**, so they can be saved as JSON. The commonest thing in the other 174 is a date or time (up to 85 of them), which a saved case can write as tagged text. The rest use Python objects made for the test, such as a class whose `__getitem__` raises. ([Measurement, its limits and the script](raw/2026-12-23-django-template-suite-measurement.md))

That count is only from `template_tests`. [Django Rusty Templates (Agentic)](raw/2026-12-21-django-rusty-templates-agentic.md#djangos-own-tests) also runs Django's admin, forms and contrib suites, which render templates too, so recording those would give more cases. Nobody has measured how many of them are plain data.

Nothing similar has been measured for the ORM or migrations. The natural things to save there are the SQL Django produces for a query, and the operations its autodetector finds between two sets of models.

## Who else does this

- **[Laravel for Rust](other-ports.md#laravel-for-rust)** has 4,472 validation cases captured from PHP Laravel, committed to its repository, and [a page of deliberate differences](raw/2026-12-22-laravel-rust.md#tests-against-php-laravel).
- **[Django Rusty Templates](other-ports.md#django-rusty-templates)** renders each template with both engines in the same test. That works because it runs inside Python; djugular doesn't.
- **[Its agentic fork](other-ports.md#django-rusty-templates-agentic)** also has [39 cases saved as JSON](raw/2026-12-21-django-rusty-templates-agentic.md#saved-cases), which a script checks against Django and its Python-free core has to match. That's the setup proposed below, on a small scale. They pass with Django 6.1.4.

## Proposed setup

- **A Python script with Django's version pinned** writes the cases, so anyone can remake them and the diff shows what a new Django changed.
- **One JSON case per render:** the templates, the context, Django's settings that matter (such as `string_if_invalid`), and either the output or the kind of error.
- **Error cases** compare that an error happens and where, not Django's wording or exception class.
- **Differences on purpose are listed** in the part's page with a reason. A case that fails and isn't on the list is a bug.

Saved cases copy templates from Django's tests, so they're under [Django's license](what-djugular-is.md#license).
