# Environment and secrets

Keep passwords, API keys, and anything that changes from one machine to the next out of your code. Declare what the site needs in a Blood struct so djugular validates every variable in one pass, writes a [Varlock](https://varlock.dev) `@env-spec` `.env.schema` without exposing live values, and blocks secrets from leaking into responses, error reports, or `vitals` traces.

All of it is in `djugular.env`, a package that `djugular` is built on, so it can read the environment before anything else starts. There's nothing to add to `deps`. It fails with its own `djugular.env.Error`, so a `main` that reads the environment lists it beside `djugular.Error`:

| Variant | When |
|---|---|
| `Missing { name }` | `djugular.env.get(name)` found the variable neither in the environment nor in `.env` |
| `Invalid { message }` | One or more variables are missing or invalid; `message` lists every problem in one report |
| `Io { message }` | A file such as `.env` or `.env.schema` can't be read or written |
| `Failed { message }` | An `env` command found a problem: `.env.schema` drifted, `env check` failed, or `env scan` found secret names |

`e.message()` gives a one-line description. No message ever holds a secret's value.

## Declare your environment

Derive `djugular.env.Env` on a struct. Each field maps to an environment variable in `UPPER_SNAKE_CASE` (`secret_key` becomes `SECRET_KEY`), unless you set `env: "CUSTOM_NAME"`:

```blood
@derive(Copy, Eq, Show)
pub enum AppEnv { Development, Staging, Production, Test }

@derive(djugular.env.Env)
@djugular.env.Env(env_flag: "APP_ENV")
pub struct CampEnv {
    @djugular.env.Env(doc: "Active deployment environment")
    pub app_env: AppEnv = .Development

    @djugular.env.Env(min_length: 32, doc: "Signs sessions and cookies")
    pub secret_key: djugular.env.Secret

    @djugular.env.Env(kind: .Url, dev_default: "sqlite://src/camp/camp.db", required_in: "production,staging", doc: "Database URL")
    pub database_url: djugular.env.Secret

    @djugular.env.Env(doc: "Stripe API key")
    pub stripe_api_key: djugular.env.Secret

    pub debug: bool = false
    pub allowed_hosts: Vec<str> = ["localhost"]

    @djugular.env.Env(kind: .Port)
    pub port: i64 = 8000

    @djugular.env.Env(public: true, doc: "Shown in templates and frontend")
    pub public_site_name: str = "Camp Redwater"

    @djugular.env.Env(kind: .Url, doc: "Optional Sentry DSN")
    pub sentry_dsn: Option<djugular.env.Secret> = .None
}
```

Every variable falls into one of three categories:

| Category | Declaration | Behavior |
|---|---|---|
| Secret | `djugular.env.Secret` or `Option<djugular.env.Secret>` | `Show` and `std.Json` emit `"[REDACTED]"`. Unwrap with `.expose()`. Registered with the Secret Guard and never exported to TypeScript. |
| Server config | Plain `str`, `bool`, `i64`, `u64`, `f64`, `Vec<str>`, `Option<T>`, or unit enum | Validated at startup, never scanned as a secret, and never exported to browser TypeScript. |
| Public (browser-safe) | Plain field with `@djugular.env.Env(public: true)` | Safe for templates, Inertia props, and frontend TypeScript export (`--ts`). Cannot be placed on a `Secret` field or interpolate a `Secret` variable. |

### Field attributes

| Attribute | Meaning |
|---|---|
| `env: "NAME"` | Override the environment variable name (defaults to `UPPER_SNAKE_CASE`) |
| `doc: "..."` | Description written into `.env.schema` and CLI output |
| `kind: .Url \| .Email \| .Port \| .Host` | Format check (`.Port` checks `1..=65535`; `.Url` checks scheme and host, and tells Secret Guard to extract embedded URL passwords) |
| `min_length: N`, `max_length: N` | Character length bounds on `str`, `Secret`, and `Option<...>` |
| `min: N`, `max: N` | Numeric bounds on `i64`, `u64`, `f64`, and `Option<...>` |
| `dev_default: "..."` | Fallback used only in `development` or `test`, never in `production` or `staging` |
| `required_in: "production,staging"` | Comma-separated environments where the variable must be set and non-empty |
| `public: true` | Marks a non-secret field safe for frontend and TypeScript export |

Struct-level `@djugular.env.Env(env_flag: "APP_ENV")` names the variable that selects which `.env.<env>` file to load (default `"APP_ENV"`).

## `djugular.env.Secret`

`djugular.env.Secret` wraps a `str` so it cannot slip into output by accident:

- Formatting or interpolating `"$secret"` writes `"[REDACTED]"`.
- Encoding with `std.json.encode(secret)` writes `"[REDACTED]"`.
- Comparing two `Secret` values with `==` runs in constant time.
- Calling `secret.expose()` returns the underlying `str`, giving you one greppable word (`grep expose`) wherever a credential reaches a driver or header.

## Wire into `main`

Handle `env` CLI commands before loading secrets or opening the database, then pass `env.secrets()` into `djugular.Settings`:

```blood
@derive(djugular.env.Env)
struct AppEnvConfig {
    @djugular.env.Env(min_length: 32)
    pub secret_key: djugular.env.Secret
    @djugular.env.Env(dev_default: "sqlite://src/camp/camp.db")
    pub database_url: djugular.env.Secret
    pub debug: bool = false
    @djugular.env.Env(public: true)
    pub public_site_name: str = "Camp Redwater"
}

pub fn main() needs { djugular.Host } fails { djugular.Error, djugular.env.Error, djugular.hemorm.Error } {
    if djugular.env.manage<AppEnvConfig>()? { return }

    let env: AppEnvConfig = djugular.env.read()?
    let settings = djugular.Settings {
        apps: [djugular.auth.app(), djugular.morgue.app(), app()]
        urls: Site.urls()
        secret_key: env.secret_key.expose()
        env_secrets: env.secrets()
        debug: env.debug
        allowed_hosts: ["example.com"]
    }
    provide {
        djugular.Config(settings)
        djugular.Workers
        djugular.hemorm.Postgres(env.database_url.expose())
        djugular.templatelet.Dir("templates")
        visitors.Server
    } {
        djugular.manage()?
    }
}
```

Pass individual values or `Secret`s into the layers that need them (such as `StripeApi(env.stripe_api_key, env.public_site_name)`) rather than handing the whole `Env` struct to every view.

### Cross-field validation

Use `djugular.env.read_with<T>` to fold deployment rules, such as forbidding SQLite or `DEBUG=true` in production, into the same single-pass error report:

```blood
pub fn load_camp_env() -> CampEnv needs { djugular.Host } fails { djugular.env.Error } {
    djugular.env.read_with(|cfg, mut errors| {
        if cfg.app_env == .Production {
            if cfg.debug {
                errors.add("DEBUG", "must be false in production")
            }
            if cfg.database_url.expose().starts_with("sqlite:") {
                errors.add("DATABASE_URL", "cannot use SQLite in production")
            }
        }
    })?
}
```

## File layering, resolvers, and Varlock interop

`djugular.env.read<T>()` loads values from lowest to highest precedence:

1. Struct defaults (and `dev_default` in `development` or `test`) and `.env.schema` defaults
2. `.env`
3. `.env.<env>` (for example `.env.production` or `.env.development`, chosen by `env_flag`)
4. `.env.local` (gitignored; skipped when `APP_ENV` is `production` or `test`, when `CI=true`, or when the file starts with `# @disable=forEnv(<env>)`)
5. Process OS environment variables (always win)

Values in `.env*` files support Varlock-compatible expressions. Only the winning layer is evaluated, and expressions are never evaluated from OS environment variables:

| Expression | What it does |
|---|---|
| `${OTHER_VAR}` | Interpolates another resolved variable. Detects cycles and rejects non-secret or `public: true` fields that interpolate a `Secret`. |
| `file("/run/secrets/db_url")` | Reads the file and trims trailing whitespace and newlines. |
| `if(forEnv(production), "", "sqlite://camp.db")` | Picks a value based on the active environment. |
| `exec("op read op://camp/prod/db")` | Runs a command and trims stdout. Off by default in `djugular.env.read<T>()` (which does not need `std.sys.Process`); opt in with `djugular.env.read_options<T>(.{ allow_exec: true })`. |

Because OS variables win without re-running lower-layer resolvers, the same app runs under the upstream [Varlock](https://varlock.dev) CLI:

```sh
APP_ENV=production varlock run -- blood run src/camp -- runserver
```

## Runtime Secret Guard

Whenever `Settings.env_secrets` is set, Secret Guard runs by default.

Response and header scanning (`prevent_leaks: true`) checks buffered text responses (`text/*`, JSON, Problem Details, Inertia, XML) and response headers (`Location`, `Set-Cookie`, and others) for every registered secret. It extracts embedded passwords from `kind: .Url` secrets (such as `postgres://user:PASS@host/db`) and checks URL-encoded, JSON-escaped, and HTML-escaped forms. Values shorter than `min_secret_len` (default `12`) are ignored, and booleans, numbers, and enums are never registered, avoiding false-positive 500s and reflected-input guessing oracles. Binary and static responses (`image/*`, `video/*`, `audio/*`, `font/*`, `application/octet-stream`, `application/pdf`) are skipped.

When a leak is caught in production (`debug: false`), djugular replaces the response with a generic 500 and files a redacted `Report` naming only the leaked variable. In development (`debug: true`), it shows a **Secret leak blocked** page naming the variable without printing its value.

Diagnostic redaction (`redact_logs: true`) scrubs registered secrets from 500 error `Coroner` reports, debug autopsy pages, and `djugular.vitals` profiler traces.

Configure `Settings.secret_guard` when a route needs an exemption, such as a page that displays a newly minted API key once:

```blood
let guard = djugular.env.SecretGuard {
    prevent_leaks: true
    redact_logs: true
    min_secret_len: 12
    exempt_paths: ["/accounts/tokens/new/"]
}
let _ = guard.min_secret_len
```

## CLI commands and AI-agent workflow

Because `djugular.env.manage<CampEnv>()` runs before `djugular.env.read()`, all `env` commands work on a fresh checkout or broken environment without live secrets:

```sh
blood run src/camp -- env schema                         # write Varlock @env-spec .env.schema
blood run src/camp -- env schema --check                 # CI: fail if .env.schema drifted from struct
blood run src/camp -- env schema --ts web/src/env.d.ts   # emit TypeScript interface for public: true vars only
blood run src/camp -- env check                          # validate current env and print masked status table
blood run src/camp -- env check --json                   # same masked status as JSON on stdout
blood run src/camp -- env scan                           # statically scan templates/ and frontend/ for secret names
```

Commit `.env.schema` and keep `.env.local` out of git. Humans and AI agents can read `.env.schema` and run `env check`, `env schema --check`, and `env scan` to inspect names, types, docs, and status without seeing live credentials. `env schema` and `env scan` never evaluate `file(...)` or `exec(...)` resolvers.

## Testing with `djugular.env.Sources`

Use `djugular.env.Sources` and `djugular.env.read_from<T>` to test environment loading, precedence, resolvers, and validation errors in memory, without touching disk, process environment variables, or live vaults:

```blood
@derive(djugular.env.Env)
struct TestEnv {
    @djugular.env.Env(min_length: 16)
    pub secret_key: djugular.env.Secret
    @djugular.env.Env(kind: .Port)
    pub port: i64 = 8000
}

test "in-memory env loading" {
    let sources = djugular.env.Sources.empty()
    sources.dotenv(".env", "PORT=8001\nSECRET_KEY=file(\"/run/secrets/key\")")
    sources.file("/run/secrets/key", "0123456789abcdef0123456789abcdef\n")
    sources.os("PORT", "9000")
    let loaded = try { djugular.env.read_from<TestEnv>(sources)? }
    assert loaded is .Ok(_)
    if loaded is .Ok(env) {
        assert env.port == 9000
        assert env.secret_key.expose() == "0123456789abcdef0123456789abcdef"
    }
}
```

## Single-variable shortcut

For one-off scripts or quick lookups, `djugular.env.get("SECRET_KEY")?` reads the OS environment and falls back to `.env`.
