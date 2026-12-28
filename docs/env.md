# Environment and secrets

> [!NOTE]
> Everything on this page is built: `@derive(djugular.Env)`, `djugular.Secret`, `djugular.read_env`, `djugular.read_env_with`, `djugular.read_env_opts`, `djugular.read_env_from`, `djugular.EnvSources`, `djugular.manage_env`, Varlock `@env-spec` `.env.schema` generation and layering, runtime Secret Guard response/header scanning and log redaction, and `djugular.env`.

Keep passwords, API keys, and anything that changes from one machine to the next out of your code. Define what your site needs in a Blood struct, let djugular validate every variable in one pass, generate a [Varlock](https://varlock.dev) `@env-spec` `.env.schema` so humans, CI, and AI agents can read the contract without ever seeing live values, and let the built-in **Secret Guard** stop secrets from leaking into responses, error reports, or `vitals` traces.

## Declare your environment

Derive `djugular.Env` on a struct. Each field maps to an environment variable in `UPPER_SNAKE_CASE` (`secret_key` → `SECRET_KEY`), unless you set `env: "CUSTOM_NAME"`:

```blood
@derive(Copy, Eq, Show)
pub enum AppEnv { Development, Staging, Production, Test }

@derive(djugular.Env)
@djugular.Env(env_flag: "APP_ENV")
pub struct CampEnv {
    @djugular.Env(doc: "Active deployment environment")
    pub app_env: AppEnv = .Development

    @djugular.Env(min_length: 32, doc: "Signs sessions and cookies")
    pub secret_key: djugular.Secret

    @djugular.Env(kind: .Url, dev_default: "sqlite://src/camp/camp.db", required_in: "production,staging", doc: "Database URL")
    pub database_url: djugular.Secret

    @djugular.Env(doc: "Stripe API key")
    pub stripe_api_key: djugular.Secret

    pub debug: bool = false
    pub allowed_hosts: Vec<str> = ["localhost"]

    @djugular.Env(kind: .Port)
    pub port: i64 = 8000

    @djugular.Env(public: true, doc: "Shown in templates and frontend")
    pub public_site_name: str = "Camp Redwater"

    @djugular.Env(kind: .Url, doc: "Optional Sentry DSN")
    pub sentry_dsn: Option<djugular.Secret> = .None
}
```

Every variable falls into one of three clear categories:

| Category | Declaration | Behavior |
|---|---|---|
| **Secret** | `djugular.Secret` or `Option<djugular.Secret>` | `Show` and `std.Json` always emit `"[REDACTED]"`. Must call `.expose()` to unwrap. Registered with the Secret Guard. Never exported to TypeScript. |
| **Server config** | Plain `str`, `bool`, `i64`, `u64`, `f64`, `Vec<str>`, `Option<T>`, or unit enum | Validated at startup, never scanned as a secret, and never exported to browser TypeScript. |
| **Public (browser-safe)** | Plain field with `@djugular.Env(public: true)` | Explicitly safe for templates, Inertia props, and frontend TypeScript export (`--ts`). Cannot be placed on a `Secret` field, and cannot interpolate a `Secret` variable. |

### Field attributes

| Attribute | Meaning |
|---|---|
| `env: "NAME"` | Override the environment variable name (defaults to `UPPER_SNAKE_CASE` of the field name) |
| `doc: "..."` | Human description written into `.env.schema` and CLI output |
| `kind: .Url \| .Email \| .Port \| .Host` | Format validation (`.Port` checks `1..=65535`; `.Url` checks scheme + target and teaches Secret Guard to extract embedded URL passwords) |
| `min_length: N`, `max_length: N` | Character length bounds (works on `str`, `Secret`, and inside `Option<...>`) |
| `min: N`, `max: N` | Numeric bounds (works on `i64`, `u64`, `f64`, and inside `Option<...>`) |
| `dev_default: "..."` | Fallback used **only** when the active environment is `development` or `test` — never in `production` or `staging` |
| `required_in: "production,staging"` | Comma-separated environments where the variable must be set (cannot be omitted or empty) |
| `public: true` | Marks a non-secret field safe for frontend/TypeScript export |

Struct-level `@djugular.Env(env_flag: "APP_ENV")` names the variable that chooses which `.env.<env>` file to load (default `"APP_ENV"`).

## `djugular.Secret`

`djugular.Secret` is an opaque wrapper around `str`:

- Formatting or interpolating `"$secret"` always writes `"[REDACTED]"`.
- Encoding with `std.json.encode(secret)` always writes `"[REDACTED]"`.
- Comparing two `Secret` values with `==` uses constant-time comparison.
- Calling `secret.expose()` returns the underlying `str`, leaving a single greppable audit trail (`grep expose`) wherever a credential crosses into a driver or HTTP header.

## Wire into `main`

Handle `env` CLI commands **before** loading secrets or connecting to the database, then pass `env.secrets()` into `djugular.Settings`:

```blood
@derive(djugular.Env)
struct AppEnvConfig {
    @djugular.Env(min_length: 32)
    pub secret_key: djugular.Secret
    @djugular.Env(dev_default: "sqlite://src/camp/camp.db")
    pub database_url: djugular.Secret
    pub debug: bool = false
    @djugular.Env(public: true)
    pub public_site_name: str = "Camp Redwater"
}

pub fn main() needs { djugular.Host } fails { djugular.Error, hemorm.Error } {
    if djugular.manage_env<AppEnvConfig>()? { return }

    let env: AppEnvConfig = djugular.read_env()?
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
        hemorm.Postgres(env.database_url.expose())
        templatelet.Dir("templates")
        visitors.Server
    } {
        djugular.manage()?
    }
}
```

Pass individual values or `Secret`s into the layers that need them (for example, `StripeApi(env.stripe_api_key, env.public_site_name)`) instead of passing the whole `Env` struct to every view.

### Cross-field validation

Use `djugular.read_env_with<T>` to fold deployment policies (such as forbidding SQLite or `DEBUG=true` in production) into the same single-pass error report:

```blood
pub fn load_camp_env() -> CampEnv needs { djugular.Host } fails { djugular.Error } {
    djugular.read_env_with(|cfg, mut errors| {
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

`djugular.read_env<T>()` loads configuration in strict precedence order (lowest to highest):

1. Struct defaults (and `dev_default` in `development` / `test`) and `.env.schema` defaults
2. `.env`
3. `.env.<env>` (for example `.env.production` or `.env.development`, chosen by `env_flag`)
4. `.env.local` (gitignored; automatically **skipped** when `APP_ENV` is `production` or `test`, when `CI=true`, or when the file starts with `# @disable=forEnv(<env>)`)
5. Process OS environment variables (always win)

Values in `.env*` files support Varlock-compatible expressions, evaluated **lazily for the winning layer only** and **never** evaluated from OS process environment variables:

| Expression | What it does |
|---|---|
| `${OTHER_VAR}` | Interpolates another resolved variable (detects cycles; fails validation if a non-secret or `public: true` field interpolates a `Secret` variable) |
| `file("/run/secrets/db_url")` | Reads the file and trims trailing whitespace/newlines |
| `if(forEnv(production), "", "sqlite://camp.db")` | Picks a value based on the active environment |
| `exec("op read op://camp/prod/db")` | Runs a command and trims stdout — **disabled by default** in `read_env<T>()` (which does not even require `std.sys.Process`). Opt in explicitly with `djugular.read_env_opts<T>(.{ allow_exec: true })` |

Because OS variables always win without re-running lower-layer resolvers, djugular works seamlessly under the upstream [Varlock](https://varlock.dev) CLI too:

```sh
APP_ENV=production varlock run -- blood run src/camp -- runserver
```

## Runtime Secret Guard

Whenever `Settings.env_secrets` is populated, djugular's **Secret Guard** is **on by default**:

- **Response and header leak prevention (`prevent_leaks: true`):** scans buffered text responses (`text/*`, JSON, Problem Details, Inertia, XML) and response headers (`Location`, `Set-Cookie`, etc.) for every registered live secret value.
  - Also extracts embedded passwords from `kind: .Url` secrets (such as `postgres://user:PASS@host/db`) and checks URL-encoded, JSON-escaped, and HTML-escaped forms.
  - Ignores values shorter than `min_secret_len` (default `12` characters) and never registers booleans, numbers, or enums — preventing false-positive 500s and reflected-input guessing oracles.
  - Skips binary and static responses (`image/*`, `video/*`, `audio/*`, `font/*`, `application/octet-stream`, `application/pdf`).
  - When a leak is caught in production (`debug: false`), djugular replaces the response with a generic 500 and files a redacted `Report` naming **only** the leaked variable name. In development (`debug: true`), it shows a **Secret leak blocked** page naming the variable without printing its value.
- **Diagnostic redaction (`redact_logs: true`):** automatically scrubs registered secret values from 500 error `Coroner`, debug autopsy pages, and `djugular.vitals` profiler traces.

Configure it in `Settings.secret_guard` when you need a per-route exemption (for example, a page that displays a newly minted API key once):

```blood
let guard = djugular.SecretGuard {
    prevent_leaks: true
    redact_logs: true
    min_secret_len: 12
    exempt_paths: ["/accounts/tokens/new/"]
}
let _ = guard.min_secret_len
```

## CLI commands and AI-agent workflow

Because `djugular.manage_env<CampEnv>()` runs before `read_env()`, all `env` commands work on a fresh checkout or broken environment without live secrets:

```sh
blood run src/camp -- env schema                         # write Varlock @env-spec .env.schema
blood run src/camp -- env schema --check                 # CI: fail if .env.schema drifted from struct
blood run src/camp -- env schema --ts web/src/env.d.ts   # emit TypeScript interface for public: true vars only
blood run src/camp -- env check                          # validate current env and print masked status table
blood run src/camp -- env scan                           # statically scan templates/ and frontend/ for secret names
```

Commit `.env.schema` (never `.env.local`). Both humans and AI agents can read `.env.schema` and run `env check` / `env schema --check` / `env scan` to inspect names, types, docs, and status without ever seeing live credentials. `env schema` and `env scan` never evaluate `file(...)` or `exec(...)` resolvers.

## Testing with `EnvSources`

Use `djugular.EnvSources` and `djugular.read_env_from<T>` to test environment loading, precedence, resolvers, and validation errors purely in memory — without touching disk, process environment variables, or live vaults:

```blood
@derive(djugular.Env)
struct TestEnv {
    @djugular.Env(min_length: 16)
    pub secret_key: djugular.Secret
    @djugular.Env(kind: .Port)
    pub port: i64 = 8000
}

test "in-memory env loading" {
    let sources = djugular.EnvSources.empty()
    sources.dotenv(".env", "PORT=8001\nSECRET_KEY=file(\"/run/secrets/key\")")
    sources.file("/run/secrets/key", "0123456789abcdef0123456789abcdef\n")
    sources.os("PORT", "9000")
    let loaded = try { djugular.read_env_from<TestEnv>(sources)? }
    assert loaded is .Ok(_)
    if loaded is .Ok(env) {
        assert env.port == 9000
        assert env.secret_key.expose() == "0123456789abcdef0123456789abcdef"
    }
}
```

## Single-variable shortcut

For one-off scripts or quick lookups, `djugular.env("SECRET_KEY")?` reads the OS environment and falls back to `.env`.
