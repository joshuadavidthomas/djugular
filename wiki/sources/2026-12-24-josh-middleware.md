# Source: Josh on what middleware is for (2026-12-24)

Josh stopped a plan that kept Django's list of middleware, and asked what middleware is for in the first place.

- **Raw:** [raw/2026-12-24-josh-middleware.md](../raw/2026-12-24-josh-middleware.md)
- **Whose:** Josh's questions and answer. The advice is GPT 6.3 Astra's, and the proposal an agent's.

## What came out of it

- **`visitors`, a function around the views,** in place of a list. [Views](../parts/views.md#around-the-views)
- **The docs say so.** [Middleware](../../docs/middleware.md)

## What Josh decided

"Yes" ([raw](../raw/2026-12-24-josh-middleware.md#josh-answering)) agreed to rewriting the docs for step 4 around that function. Once they were written, Josh said to go ahead and build it.
