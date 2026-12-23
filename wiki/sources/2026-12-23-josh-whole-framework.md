# Source: Josh on the rest of the framework (2026-12-23)

Josh asked what the first docs were missing, had two models advise, and agreed to an API for the rest of djugular. Josh also asked for the admin's docs now, though it gets built later.

- **Raw:** [raw/2026-12-23-josh-whole-framework.md](../raw/2026-12-23-josh-whole-framework.md), with the agent's replies that Josh was answering.
- **Whose:** Josh's messages, and an agent's proposals between them.

## What came out of it

- **Docs for the whole framework,** in [docs/](../../docs/README.md). The API details beyond the decisions below are an agent's. [Roadmap](../roadmap.md)
- **What the port includes.** [What djugular is](../what-djugular-is.md#parts)
- **Pages on the new parts:** [views](../parts/views.md), [forms](../parts/intake.md) and [the admin](../parts/morgue.md).

## What Josh decided

"yes that all sounds good" ([raw](../raw/2026-12-23-josh-whole-framework.md#josh-agreeing)) answered a reply that proposed these five:

- **Views derive `djugular.Views`,** so hemorm doesn't depend on Blood's `http`. [Views](../parts/views.md#direction)
- **The request is a service** that views ask for, not a value passed around. [Views](../parts/views.md#direction)
- **A form page is two views,** one for `GET` and one for `POST`. [Views](../parts/views.md#direction)
- **The walkthrough is the blog,** with logging in and editing, not Django's polls. [The tutorial](../../docs/tutorial.md)
- **The admin comes after the first version.** Josh changed the other half of this, which was to only sketch its docs: "it's cheap to add the admin to the docs right now, let's not be lazy here. we don't have to build it yet, but why are you hesitant to write the docs". So its docs are written in full now. [The admin](../parts/morgue.md#direction)

The agent's reply before that also picked closures for queries, forms with their own struct, and Django's middleware as one unit. Josh didn't comment on those, so they're still proposals.
