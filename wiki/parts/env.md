# Environment and secrets

Typed `.env` loading, secret handling, [Varlock](https://varlock.dev) `@env-spec` schema interoperability, and runtime leak prevention. Adopted after [a blind 2x2 A/B test](../sources/2026-12-27-josh-env.md) comparing Blood-struct-first (`@derive(djugular.Env)`) against `.env.schema`-first codegen ([raw results](../raw/2026-12-27-env-ab-results.md)).

## Design choices

- **Blood struct as source of truth, Varlock `@env-spec` as committed contract.** Generating Blood from `.env.schema` creates a compile-time Catch-22 whenever a variable is renamed or the generated file is missing. `@derive(djugular.Env)` keeps Blood as the single source of truth while `blood run -- env schema [--check]` emits and verifies a real upstream Varlock `@env-spec` `.env.schema` (`# @currentEnv=$APP_ENV`, `# @redactLogs=true`, `# @preventLeaks=true`, `# ---`, `# @required=forEnv(...)`, `if(forEnv(...), ..., ...)`) so humans, CI, AI agents, and `varlock run -- ...` share the same contract without live secrets.
- **Three distinct variable tiers:**
  - `djugular.Secret` / `Option<djugular.Secret>` — confidential credentials (`Show`, `std.Json`, and `templatelet.Context` always emit `"[REDACTED]"`; constant-time `Eq`; explicit `.expose()`).
  - Plain server fields (`str`, `bool`, `i64`, `u64`, `f64`, `Vec<str>`, `Option<T>`, unit enums) — validated server config, never scanned as secrets and never exported to browser TypeScript.
  - `public: true` — explicitly browser-safe non-secret variables exported by `env schema --ts <path>`.
- **Capability-enforced resolver safety:** `djugular.read_env<T>()` only requests `{ std.sys.Env, std.sys.Fs }`, making `exec(...)` statically impossible unless callers opt in via `read_env_opts<T>(.{ allow_exec: true })`. Resolvers evaluate lazily for the winning layer only (so `varlock run -- ...` overrides never re-run shadowed commands) and never run on OS process env values. Interpolating a `Secret` into a non-secret or `public: true` variable fails validation.
- **Always-on runtime Secret Guard:** enabled whenever `Settings.env_secrets` is populated (`env.secrets()`). Scans buffered text responses and outgoing headers (`Location`, `Set-Cookie`, etc.), extracts embedded URL passwords, matches URL/JSON/HTML-escaped forms, skips values shorter than `min_secret_len` (default 12) and binary/compressed responses, and scrubs 500 `Reports`, debug autopsy pages, and `djugular.vitals` traces.
- **Pre-startup CLI:** `djugular.manage_env<T>()` handles `env schema`, `env check`, and `env scan` before `read_env()` or DB startup so schema checks work on clean checkouts with no credentials.

## In the framework today

Built in `src/djugular/env/` (`types.blood`, `loader.blood`, `derive.blood`, `guard.blood`, `cli.blood`, `env_tests.blood`), wired into `djugular.Settings`, `djugular.Configuration`, `middleware.blood`, `pages.blood`, `manage.blood`, and `vitals/ui.blood`, and documented in [docs/env.md](../../docs/env.md) and [docs/project.md](../../docs/project.md). The `@derive(djugular.Env)` and `read_env` stubs have been removed.

## Open

- **Streaming response scanning in Secret Guard:** buffered text responses and outgoing headers are scanned today; whether SSE/NDJSON/WebSocket streams should stay opt-in (with chunk-overlap buffering and connection abort on match) or share the default guard.