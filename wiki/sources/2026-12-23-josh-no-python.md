# Source: Josh on keeping Python out (2026-12-23)

Josh agreed to how templatelet starts, and said what kind of port djugular is: all Blood, with no Python.

- **Raw:** [raw/2026-12-23-josh-no-python.md](../raw/2026-12-23-josh-no-python.md) and, later that day, [raw/2026-12-23-josh-django-results.md](../raw/2026-12-23-josh-django-results.md), each with what Josh was answering.
- **Whose:** Josh's.

## What Josh decided

- **No Python, and no interop.** "this is a pure port, spiritually inspired by Django and fitting their API shapes and philosophy but written in Blood completely with no interop". [What djugular is](../what-djugular-is.md#direction)
- **`dtl-core` guides what templatelet does first,** and its project's 39 cases are templatelet's first tests, with their license. [templatelet](../parts/templatelet.md#direction)
- **Django can be run outside the project** to get results, with only the JSON committed. Its own template tests are next. [Testing against Django](../testing-against-django.md#how-it-works)

## What came out of it

- **The docs checker is a Blood script now,** `blood run tools/doctest/check.blood`. [Doctest](../../tools/doctest/README.md)
- **No script to save results from Django.** The wiki had proposed one in Python.
