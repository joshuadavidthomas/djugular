# What pydantic does, and what Blood's JSON does

An agent's notes from 2026-12-23, for [Josh's wish](2026-12-23-josh-packages-picked.md) for "pydantic style things".

## Pydantic

Version 2.14.4 on PyPI, MIT, with 1.3 billion downloads in a month ([pypistats.org](https://pypistats.org/packages/pydantic)). That counts everything written in Python, not only Django projects.

From [its page on models](https://docs.pydantic.dev/latest/concepts/models/):

> A single exception will be raised regardless of the number of errors found, and that validation error will contain information about all of the errors and how they happened.

> By default, Pydantic models won't error when you provide extra data, and these values will simply be ignored

`model_json_schema()` gives a model's JSON Schema, and `from_attributes` fills a model from another object, "integration with object-relational mappings (ORMs)" being the common use. [Validators](https://docs.pydantic.dev/latest/concepts/validators/) check one field or the whole model, before or after pydantic's own checks.

## Django

[Its serializers](https://docs.djangoproject.com/en/6.1/topics/serialization/) are for moving rows between databases, as `dumpdata` does:

> The framework is not intended for general purpose serialization, such as formatting objects as JSON for an API response.

## Blood 0.0.19

`@derive(std.Json)` turns a struct into JSON and back. Attributes rename fields, give defaults, flatten a struct into its parent, tag an enum's variants and refuse unknown keys. It has none for a length, a range or a format.

A probe read JSON into `Camper { name: str, age: i64, nick: Option<str>, swims: bool = false, bed: Bed, kind: Kind }`:

| JSON | Result |
|---|---|
| All right, without `nick` and `swims` | Reads, with `None` and `false` |
| An extra key | Reads, and drops the key |
| `"age": "12"` | Fails: `age`, expected `i64`, found a string |
| No `age` | Fails: `age`, found nothing |
| `name`, `age` and `bed` all wrong | Fails with **only the first**, `name` |
| `bed.number` and `kind` wrong | Fails with only the first, and calls it `number`, not `bed.number` |

`http.openapi` writes an OpenAPI 3.1 document from a service's routes. By its own description that's each route's path, method, summary, name and success status. It has nothing about what a body looks like.
