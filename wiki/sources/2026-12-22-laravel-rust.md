# Source: Laravel's Rust port (2026-12-22)

Laravel's official Rust framework, the nearest thing to read while Laravel Blood has no public code. An agent brought it in to see how a team ports its own framework to a compiled language.

- **Raw:** [raw/2026-12-22-laravel-rust.md](../raw/2026-12-22-laravel-rust.md), a stub with links to the commit that was read.
- **Whose:** Laravel's. It shows what they did, not what djugular will do.

## What came out of it

- **Saved results from the original framework, used as tests.** [Testing against Django](../testing-against-django.md#who-else-does-this)
- **Typed columns, no lazy loading, forward-only migrations, Jinja instead of Blade.** [Laravel for Rust](../other-ports.md#laravel-for-rust-and-go)

## What Josh decided

Nothing about this port itself. Josh agreed to the same approach to testing ([source](2026-12-23-josh-port-shape.md)).
