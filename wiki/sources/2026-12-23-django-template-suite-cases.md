# Source: Django's template tests as saved cases (2026-12-23)

1,244 cases recorded from Django 6.1.4's own template tests, and how templatelet does on them.

- **Raw:** [raw/2026-12-23-django-template-suite-cases.md](../raw/2026-12-23-django-template-suite-cases.md), with the scripts.
- **Whose:** an agent's.

## What came out of it

- **393 cases match, 850 need something that isn't built, and one differs on purpose.** [Testing against Django](../testing-against-django.md#in-the-framework-today)
- **Three mistakes in templatelet,** fixed since. [The list](../raw/2026-12-23-django-template-suite-cases.md#how-templatelet-did)
- **What to build next, by number of cases.** [templatelet](../parts/templatelet.md#in-the-framework-today)
- **A gap:** a template can't extend the one it replaces. [templatelet](../parts/templatelet.md#open)

## What Josh decided

Nothing new. Josh had already [agreed](../raw/2026-12-23-josh-django-results.md#josh) to run Django outside the project and commit the results.
