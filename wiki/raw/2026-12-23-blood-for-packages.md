# What Blood already has for the packages

An agent's notes from 2026-12-23, from Blood 0.0.19's `blood guide packages` and the source of `pkg/` at [anomalyco/blood](https://github.com/anomalyco/blood).

- **`config`** reads `.env` and TOML and merges them with defaults and the environment. `@derive(config.Config)` fills a struct in, and "returns a single `config.Error` accumulating all missing and invalid field issues". Errors name the key and where it came from, never the value. It has values for `str`, `bool`, `u16`, `u64`, `i64` and `std.Redacted<str>`. A field's name is the key, so `SECRET_KEY` for `secret_key` has to be written out as `env:`.
- **`http`** already does typed JSON endpoints: `@http.body(note)` and `fn add(note: NewNote) -> Note` read and write the JSON, "a body that isn't the expected JSON answers 422", and each service gets a typed client. `CorsConfig` has origins, methods, headers, credentials and an age, lets nobody in by default, and ignores `"*"` when credentials are on. There are WebSockets and server-sent events too.
- **`schedule`** reads cron expressions and finds the next time one matches, with an offset from UTC.
- **`image`** decodes, resizes and encodes images, and **`md`** turns Markdown into HTML.
- **`ratelimit`, `metrics`, `otel`, `log.otlp`** and **`watch`** cover rate limits, Prometheus, OpenTelemetry and watching files for changes.
- **Nothing** for feature flags, S3, OAuth, SMTP or full-text search.

Wagtail 8.1.1 is under BSD-3-Clause ([PyPI](https://pypi.org/project/wagtail/)).
