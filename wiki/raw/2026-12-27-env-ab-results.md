# Blind 2x2 A/B test: Environment and secrets (Varlock-inspired)

Date: 2026-12-27
Models: `claude-opus-5-6` (`claudeAgent`, effort `high`) and `gpt-6.3-astra` (`codex`, reasoningEffort `high`).
Proposals tested blindly on a shared Camp Redwater scenario (`SECRET_KEY`, `DATABASE_URL`, `STRIPE_API_KEY`, `APP_ENV`, `DEBUG`, `ALLOWED_HOSTS`, `PORT`, `PUBLIC_SITE_NAME`, `SENTRY_DSN`; local/prod/CI/AI-agent workflow; 3 unit tests including runtime leak blocking):

- **Proposal A — Blood-Struct-First + Varlock-compatible `.env.schema`:** `@derive(djugular.Env)` on a Blood struct, opaque `djugular.Secret` wrapper (`.expose()`), always-on Secret Guard attached to `djugular.Configuration`, CLI generates/verifies `.env.schema`.
- **Proposal B — `.env.schema`-First / Varlock `@env-spec` drives Blood:** `.env.schema` is single source of truth, `blood run -- env types` generates `env_gen.blood` with plain `str` + metadata table, opt-in `djugular.EnvGuard` layer in `main()`.

## Scoreboard (out of 40)

| Criterion | A (Opus) | A (Astra) | **A avg** | B (Opus) | B (Astra) | **B avg** |
|---|---:|---:|---:|---:|---:|---:|
| (a) First-try guessability | 6 | 7 | **6.5** | 6 | 7 | **6.5** |
| (b) Security & AI-agent safety | 6 | 7 | **6.5** | 5 | 5 | **5.0** |
| (c) Expressiveness & Varlock fidelity | 6 | 6 | **6.0** | 7 | 8 | **7.5** |
| (d) Fit with Blood & djugular idioms | 7 | 8 | **7.5** | 6 | 7 | **6.5** |
| **Total** | **25/40** | **28/40** | **26.5/40** | **24/40** | **27/40** | **25.5/40** |

## Unanimous findings (4/4)

1. **Proposal A wins on source of truth, adopting Proposal B's Varlock fidelity.** Both Proposal B evaluators hit a compile-time Catch-22: `blood run src/camp -- env types` compiles `src/camp`, which depends on `env_gen.blood`, so renaming a variable breaks compilation before codegen can run. `@derive(djugular.Env)` fits Blood/djugular cleanly while still emitting a real Varlock `@env-spec` `.env.schema` (`# @currentEnv=$APP_ENV`, `# @redactLogs=true`, `# @preventLeaks=true`, `# ---`, `# @required=forEnv(...)`, `if(forEnv(...), ..., ...)`).
2. **`djugular.Secret` wrapper beats tagged `str` (4/4).** Even both Proposal B evaluators independently argued for `djugular.Secret` (+ `Option<djugular.Secret>`): `Show` / JSON / template rendering always emits `"[REDACTED]"`, and `.expose()` makes every disclosure site greppable.
3. **Always-on runtime Secret Guard beats opt-in `EnvGuard` (4/4),** with tight rules: minimum secret length (>= 12 chars), never scan bools/ints/enums, scan buffered text responses + outgoing headers before compression, skip binary/static bodies, extract embedded URL passwords and URL/JSON/HTML-escaped forms, zero recursion, and always scrub `Reports`, debug pages, and `vitals`.
4. **Separate 3 concepts:** `Secret` (confidential), plain server config (`port`, `debug`, `allowed_hosts`), and `public: true` (browser/TS-safe).
5. **CLI bootstrap & resolver safety:** `env` subcommands must run before `read_env()` / DB startup; `env schema` and `env scan` never evaluate resolvers; resolvers run lazily for the winning layer only (so `varlock run -- ...` never re-runs `exec(...)`); OS process env values are literal and never evaluate `file(...)`/`exec(...)`; `exec(...)` is gated off by default; `.env.local` is skipped in `production`, `test`, and `CI=true`; interpolating a `Secret` into a non-secret/public var is a validation error.
6. **Per-env defaults & cross-field rules:** support `dev_default`, `required_in`, and a cross-field validation hook folded into the same aggregated error.
7. **First-class in-memory test builder (`EnvSources`)** and narrow value/secret passing to layers instead of a god-object `Env` service.
