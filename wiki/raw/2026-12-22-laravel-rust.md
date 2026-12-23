# Laravel's Rust port, at commit ac035c5

A stub for [laravel/rust-framework](https://github.com/laravel/rust-framework), the official Rust implementation of Laravel, read at commit `ac035c530bb977de38472b7b6e6c49aa22f03337` (2026-12-22). MIT, copyright Laravel Holdings Inc. The repository is too large to save here. Links go to that commit.

## Models

[docs/models.md](https://github.com/laravel/rust-framework/blob/ac035c530bb977de38472b7b6e6c49aa22f03337/docs/models.md), [docs/model-relationships.md](https://github.com/laravel/rust-framework/blob/ac035c530bb977de38472b7b6e6c49aa22f03337/docs/model-relationships.md)

> Because each column carries its Rust type, comparing `Post::votes` against a string fails at compile time rather than failing at runtime.

> Relationships are never lazy-loaded behind the scenes.

## Migrations

[docs/migrations.md](https://github.com/laravel/rust-framework/blob/ac035c530bb977de38472b7b6e6c49aa22f03337/docs/migrations.md), [docs/schema.md](https://github.com/laravel/rust-framework/blob/ac035c530bb977de38472b7b6e6c49aa22f03337/docs/schema.md)

> Each migration defines a single public `migrate` function that Laravel executes once per database.

> Migrations are forward-only: there is no `down` function or rollback command.

## Templates

[docs/templates.md](https://github.com/laravel/rust-framework/blob/ac035c530bb977de38472b7b6e6c49aa22f03337/docs/templates.md), [docs/views.md](https://github.com/laravel/rust-framework/blob/ac035c530bb977de38472b7b6e6c49aa22f03337/docs/views.md)

> Laravel's views use Jinja template syntax, rendered by MiniJinja.

> In debug mode, Laravel reloads templates from disk on every render so your edits appear immediately when you refresh the browser. Outside debug mode, Laravel compiles each view the first time it is rendered and caches it until the application restarts.

## Tests against PHP Laravel

[tests/fixtures/validation-coverage.md](https://github.com/laravel/rust-framework/blob/ac035c530bb977de38472b7b6e6c49aa22f03337/tests/fixtures/validation-coverage.md)

> The committed compatibility fixtures were originally captured against Laravel Classic v13.34.0, with framework source at `2c3294632cd68cbe35eaaa6f34fdd97087934098`. The Rust suites compare complete error maps, or pass/fail for `distinct`, whose error placement deliberately differs.

> There are 4,472 generated cases across sixteen behavior fixture files, plus a snapshot of all 96 default templates with a Laravel Classic equivalent.

> All fixtures are committed and consumed directly by Rust tests, without PHP, Composer or external source checkouts.

The same file has a "Deliberate differences" section, one bullet per rule that doesn't match PHP Laravel.
