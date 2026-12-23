# Source: building templatelet's first slice (2026-12-23)

What an agent learned about Django and Blood by writing the first part of templatelet.

- **Raw:** [raw/2026-12-23-templatelet-first-slice.md](../raw/2026-12-23-templatelet-first-slice.md)
- **Whose:** an agent's.

## What came out of it

- **107 cases checked against Django 6.1.4,** besides the 39 that Josh agreed to. [Testing against Django](../testing-against-django.md#in-the-framework-today)
- **A list of function pointers can't be copied,** so a parsed template holds the names of custom filters and tags, not the functions. [Blood](../blood.md#what-works-differently-from-python)
- **Two errors the docs didn't have:** a missing filter argument, and a template that can't be read. [The docs](../../docs/templatelet.md#handle-errors)

## What Josh decided

Nothing yet.
