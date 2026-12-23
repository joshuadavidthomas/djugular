# Source: what Blood allows for the rest of the framework (2026-12-23)

The second set of small programs an agent compiled with Blood 0.0.19, for the docs on views, forms, the admin and everything else.

- **Raw:** [raw/2026-12-23-blood-api-probes-2.md](../raw/2026-12-23-blood-api-probes-2.md), with each result, how the docs' examples were checked, and the `djugular.Views` deriver.
- **Whose:** an agent's.

## What came out of it

- **`djugular.Views` works,** by running Blood's own deriver and changing one call. [Views](../parts/views.md#direction)
- **A service for one request works** when the app is mounted with it. [Views](../parts/views.md#what-blood-changes)
- **Middleware keeps its order only with parentheses.** [Views](../parts/views.md#what-blood-changes)
- **Queries can take a closure,** if a field handle holds a position and can be copied. [hemorm](../parts/hemorm.md#what-blood-changes)

## What Josh decided

[To use `djugular.Views`](2026-12-23-josh-whole-framework.md#what-josh-decided).
