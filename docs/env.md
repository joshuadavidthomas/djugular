# Environment and secrets

Keep passwords, API keys and anything that changes from one computer to the next out of your code. Say what your site needs in a Blood struct, and djugular checks every variable at once when the site starts. It writes a [Varlock](https://varlock.dev) `.env.schema` that people and agents can read without seeing a secret, and stops secrets from leaking into pages, error reports or the [debug toolbar](vitals.md).

`djugular.env` is a package of its own, next to `djugular`. Add `Dep { name: "djugular.env", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` to `deps` in your site's `package.blood`. It fails with `djugular.env.Error`, so a `main` that reads the environment lists that beside `djugular.Error`:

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

    @djugular.env.Env(kind: .Url, dev_default: "sqlite://camp.db", required_in: "production,staging", doc: "Database URL")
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

Every variable is one of three kinds:

| Kind | Declared as | What happens |
|---|---|---|
| Secret | `djugular.env.Secret` or `Option<djugular.env.Secret>` | `Show` and `std.Json` write `"[REDACTED]"`. Unwrap it with `.expose()`. [Secret Guard](#secret-guard) watches for it, and it's never written to TypeScript |
| Server setting | A plain `str`, `bool`, `i64`, `u64`, `f64`, `Vec<str>`, `Option<T>` or unit enum | Checked at startup. It isn't treated as a secret, and isn't written to TypeScript either |
| Public | A plain field with `@djugular.env.Env(public: true)` | Safe for templates, Inertia props and the browser's TypeScript (`env schema --ts`). A `Secret` can't be public, and a public value can't include one |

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

`djugular.env.Secret` wraps a `str` so it can't be printed by accident:

- Formatting or interpolating `"$secret"` writes `"[REDACTED]"`.
- Encoding with `std.json.encode(secret)` writes `"[REDACTED]"`.
- Comparing two `Secret` values with `==` runs in constant time.
- `secret.expose()` gives you the `str`. It's the one word to search for to find every place a secret reaches a driver or a header.

## Read it in `main`

Let `djugular.env.manage` answer the [`env` commands](#commands) before you read any secrets or open the database. Then read the environment, and give `env.secrets()` to `djugular.Settings`:

```blood
@derive(djugular.env.Env)
struct AppEnvConfig {
    @djugular.env.Env(min_length: 32)
    pub secret_key: djugular.env.Secret
    @djugular.env.Env(dev_default: "sqlite://camp.db")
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
        urls: Site.Http.urls()
        secret_key: env.secret_key.expose()
        env_secrets: env.secrets()
        debug: env.debug
        allowed_hosts: ["example.com"]
    }
    provide {
        tls.Unaudited
        crypto.Unaudited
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

Give each layer only the values it needs, such as `StripeApi(env.stripe_api_key, env.public_site_name)`, rather than the whole struct.

### Check one variable against another

`djugular.env.read_with<T>` adds your own rules, such as no SQLite and no `DEBUG=true` in production, to the same list of problems:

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

## Where values come from

`djugular.env.read<T>()` reads these in order, and a later one wins over an earlier one:

1. Struct defaults (and `dev_default` in `development` or `test`) and `.env.schema` defaults
2. `.env`
3. `.env.<env>` (for example `.env.production` or `.env.development`, chosen by `env_flag`)
4. `.env.local` (gitignored; skipped when `APP_ENV` is `production` or `test`, when `CI=true`, or when the file starts with `# @disable=forEnv(<env>)`)
5. The real environment, which always wins

Values in `.env` files can be expressions, written as Varlock writes them. Only the value that wins is worked out, and a value from the real environment is never treated as an expression:

| Expression | What it does |
|---|---|
| `${OTHER_VAR}` | Another variable's value. A loop is an error, and so is a `Secret` inside a value that isn't one |
| `file("/run/secrets/db_url")` | What's in the file, without the spaces and line breaks at the end |
| `if(forEnv(production), "", "sqlite://camp.db")` | One value or another, depending on `APP_ENV` |
| `exec("op read op://camp/prod/db")` | What a command prints, trimmed. `djugular.env.read<T>()` doesn't run commands, so it doesn't need `std.sys.Process`. To allow them, use `djugular.env.read_options<T>(.{ allow_exec: true })` |

Since the real environment wins, and isn't worked out again, the same site runs under [Varlock](https://varlock.dev)'s own command:

```sh
APP_ENV=production varlock run -- blood run -- runserver
```

## Secret Guard

Once `Settings.env_secrets` has your secrets, Secret Guard is on.

- **Pages and headers** (`prevent_leaks: true`). Every text answer (`text/*`, JSON, Problem Details, Inertia and XML) and its headers, such as `Location` and `Set-Cookie`, are checked for each secret, as it is and URL-encoded, JSON-escaped or HTML-escaped. For a `kind: .Url` secret, such as `postgres://user:PASS@host/db`, the password in it is checked too. Images, video, audio, fonts, PDFs and `application/octet-stream` aren't checked.
- **What isn't a secret.** Values shorter than `min_secret_len` (`12` unless you say) are left out, and so are booleans, numbers and enums. A short value would turn up in ordinary pages by chance, and a visitor could find it out by typing guesses into a form and watching for the error.
- **What happens.** With `debug` off, the page is swapped for a plain 500, and a report names the variable, never the value. With `debug` on, you get a "Secret leak blocked" page that names it.
- **Reports** (`redact_logs: true`). Secrets are taken out of `Coroner` reports, [the autopsy](views.md#stop-early) and [vitals](vitals.md) traces.

If a page has to show a secret, such as a new API key shown once, leave its path out with `Settings.secret_guard`:

```blood
fn camp_secret_guard() -> djugular.env.SecretGuard {
    djugular.env.SecretGuard {
        prevent_leaks: true
        redact_logs: true
        min_secret_len: 12
        exempt_paths: ["/accounts/tokens/new/"]
    }
}
```

## Commands

`djugular.env.manage<CampEnv>()` runs before `djugular.env.read()`, so the `env` commands work in a fresh checkout, or with the environment broken, and without any secrets:

```sh
blood run -- env schema                         # write .env.schema, in Varlock's @env-spec format
blood run -- env schema --check                 # for CI: fail if .env.schema doesn't match the struct
blood run -- env schema --ts web/src/env.d.ts   # write a TypeScript interface of the public: true variables
blood run -- env check                          # check the environment, and print each variable with secrets masked
blood run -- env check --json                   # the same, as JSON
blood run -- env scan                           # look through templates/ and frontend/ for the names of secrets
```

Commit `.env.schema`, and keep `.env.local` out of git. People and agents can read `.env.schema`, and run `env check`, `env schema --check` and `env scan`, to see each variable's name, type, description and whether it's set, without seeing a secret. `env schema` and `env scan` never run `file(...)` or `exec(...)`.

## Test it

`djugular.env.Sources` holds `.env` files, other files and environment variables in memory, and `djugular.env.read_from<T>` reads from it, so a test can check which value wins, what `file(...)` gives and what's missing, without the disk, the real environment or a vault:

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

## Read one variable

For a quick script, `djugular.env.get("SECRET_KEY")?` reads one variable from the environment, or else from `.env`.
