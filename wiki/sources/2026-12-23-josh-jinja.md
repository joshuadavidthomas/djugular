# Source: Josh on Jinja (2026-12-23)

Josh moved templatelet from Django's template language to Jinja.

- **Raw:** [raw/2026-12-23-josh-jinja.md](../raw/2026-12-23-josh-jinja.md), and what an agent found for it: [template engines in Blood](../raw/2026-12-23-blood-template-engines.md) and [Jinja and MiniJinja](../raw/2026-12-23-jinja-and-minijinja.md).
- **Whose:** the decision is Josh's. The findings are an agent's.

## What Josh decided

- **Templates are Jinja.** "i think i want to base the templates on jinja not dtl then". It replaces [following `dtl-core`](2026-12-23-josh-no-python.md#what-josh-decided). [templatelet](../parts/templatelet.md#direction)

## What came out of it

- **The docs are rewritten for Jinja,** and the choices in them are proposals. [templatelet](../parts/templatelet.md#direction)
- **Most of Django's saved cases stop applying.** [Testing against Django](../testing-against-django.md#after-the-move-to-jinja)
