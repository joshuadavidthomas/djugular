# Source: advice from Fable 5.2 and GPT 6.3 Astra (2026-12-23)

Two models' separate answers to the same brief, on what djugular's drafts were missing. [Josh asked for them](2026-12-23-josh-whole-framework.md).

- **Raw:** [Fable 5.2](../raw/2026-12-23-advice-fable.md) and [GPT 6.3 Astra](../raw/2026-12-23-advice-astra.md)
- **Whose:** each model's own. An agent reran their Blood tests, and they passed.

## Where they agreed

- Leave the admin out of the first version, but have models describe themselves at runtime from the start, or forms and the admin will force a rewrite. [The admin](../parts/morgue.md)
- Forms get their own derive, which keeps what was typed and what was wrong. [Forms](../parts/intake.md)
- Django's standard middleware ships as one unit in a fixed order, because Blood ignores the order of bare layer names. [Views](../parts/views.md#what-blood-changes)

## Where they differed

| | Fable | Astra | In the docs |
|---|---|---|---|
| The request | A service | A value passed around | A service. Josh agreed |
| Queries | `.filter { p => p.title.icontains("x") }` | `let p = Post.fields()` | Fable's |
| hemorm depending on `http` | Accept it for now | Remove it, and catch errors in views | Neither: `djugular.Views`. Josh agreed |
| Forms for a model | Built at runtime from field names | A separate struct | Astra's |
| Walkthrough | Django's polls | Editing a blog post | Astra's. Josh agreed |

## What it corrected

- Middleware can't give views a service for one request, but a mount can. [Blood](../blood.md#what-works-differently-from-python)
- Blood does have password hashing, `std.crypto.argon2id`, though its source says not to use it in production. [Blood](../blood.md#before-relying-on-it)

## What Josh decided

See [Josh on the rest of the framework](2026-12-23-josh-whole-framework.md#what-josh-decided).
