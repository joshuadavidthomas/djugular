# APIs

Some of the people asking about Camp Redwater are programs. A view for them takes a struct and gives one back, and djugular handles the wire format, validation, errors, OpenAPI document and TypeScript client.

## Set it up

Views that take and return schema structs come with `djugular`, and so do [the formats](#formats), `djugular.check` and [Problem Details](#when-it-fails). Pagination, Bearer tokens and scopes, `rate_limit`, the OpenAPI document and the `typescript` command are in `djugular.api`, a package of its own, next to `djugular`.

1. Add `Dep { name: "djugular.api", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` to `deps` in your site's `package.blood`.
2. Add `djugular.api.app()` to `apps` in your [settings](project.md#settings). It has the table tokens are kept in.
3. Provide `djugular.api.Tokens`, its [token settings](#scoped-personal-access-tokens) and `djugular.api.Docs` before `visitors.Server` in `main`.
4. Let `djugular.api.manage()` go before `djugular.manage()`, so it can run `typescript`.

```blood
pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        tls.Unaudited
        djugular.Config(settings())
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        djugular.templatelet.Dir("templates")
        djugular.auth.NoSignInProviders
        djugular.auth.NoSecondStep
        djugular.auth.DefaultAccountHook
        djugular.auth.DefaultConfig
        djugular.api.Configured(token_options())
        djugular.api.Tokens
        djugular.auth.Middleware
        djugular.api.Docs
        visitors.Server
    } {
        if djugular.api.manage()? { return }
        if djugular.auth.manage()? { return }
        djugular.manage()?
    }
}
```

| Provide | What happens |
|---|---|
| `djugular.api.Tokens` | Lets in requests that carry an `Authorization: Bearer` token, and keeps the tokens [`/accounts/tokens/`](#scoped-personal-access-tokens) makes. It's a `djugular.auth.BearerTokens`. Without it, the default `djugular.auth.NoBearerTokens` lets no token in |
| `djugular.api.Configured(options)` or `djugular.api.DefaultConfig` | The [token settings](#scoped-personal-access-tokens) `Tokens` reads. `DefaultConfig` leaves `/accounts/tokens/` off |
| `djugular.api.Docs` | Serves [`/openapi.json`](#describe-it-and-generate-clients), and `/docs/` while `debug` is on. It's a `djugular.Observer`, so it answers before CSRF and your views |

`djugular.api.manage()` runs `typescript` and says it did, so `main` stops there. Before `runserver` and `check`, `djugular.api.check_tokens()` stops the site if the token settings don't add up: `enabled` on without `djugular.api.app()` or `Tokens`, a scope key that's invalid or listed twice, or a `default_lifetime_days` longer than `max_lifetime_days`.

[`djugular.auth.Middleware`](auth.md#set-it-up) reads the token on each request. `Tokens` takes the place of `NoBearerTokens`, one of the five layers in [`djugular.auth.Defaults`](auth.md#set-it-up), so `main` above lists the other four (`NoSignInProviders`, `NoSecondStep`, `DefaultAccountHook` and `DefaultConfig`) instead of the bundle. A test that sends a token provides `djugular.api.Tokens` and its settings before `visitors.Server` too.

## Write one

It's the same as [any other view](views.md), with structs that derive `djugular.intake.Schema`:

```blood
/// What the camp says about an incident.
@derive(djugular.intake.Schema)
pub struct IncidentOut {
    pub id: i64
    pub title: str
    pub screams: i64
}

/// Somebody who saw what happened.
@derive(djugular.intake.Schema)
pub struct WitnessIn {
    @djugular.intake.Schema(min_length: 1, max_length: 150) name: str
    @djugular.intake.Schema(max_length: 254, kind: .Email) email: str
}

/// What somebody may report.
@derive(djugular.intake.Schema)
@djugular.intake.Schema(check: true)
pub struct IncidentIn {
    @djugular.intake.Schema(min_length: 1, max_length: 200) title: str
    report: str = ""
    @djugular.intake.Schema(min: 0) screams: i64 = 0
    @djugular.intake.Schema(max_length: 50) witnesses: Vec<WitnessIn> = []
}

impl djugular.intake.Check for IncidentIn {
    fn check(data: Self, mut errors: djugular.intake.Errors) {
        if data.screams >= 5 && data.witnesses.is_empty() {
            errors.add_code("witnesses", "witness_required", "Five or more screams need at least one witness.")
        }
    }
}

/// Filters and cursor for listing incidents.
@derive(djugular.intake.Schema)
pub struct IncidentQuery {
    @djugular.intake.Schema(max_length: 100) q: Option<str> = .None
    explained_only: bool = false
    @djugular.intake.Schema(min: 0) min_screams: Option<i64> = .None
    sort: str = "-id"
    cursor: Option<str> = .None
    @djugular.intake.Schema(min: 1, max: 100) limit: u64 = 25
}

@derive(djugular.Views)
pub service IncidentApi {
    @http.get(path: "/incidents/")
    @http.query_struct(q)
    fn list(q: IncidentQuery) -> djugular.api.CursorPage<IncidentOut> fails { djugular.Error, djugular.hemorm.Error }

    @http.get(path: "/incidents/{id}/")
    fn detail(id: i64) -> IncidentOut fails { djugular.Error, djugular.hemorm.Error }

    @http.post(path: "/incidents/", status: 201)
    @http.body(data)
    fn report(data: IncidentIn) -> IncidentOut fails { djugular.Error, djugular.hemorm.Error }
}

fn shown(incident: Incident) -> IncidentOut {
    IncidentOut { id: incident.id, title: incident.title.clone(), screams: incident.screams }
}

pub layer IncidentApiViews: IncidentApi needs { djugular.Web, djugular.auth.Config } {
    fn list(q: IncidentQuery) -> djugular.api.CursorPage<IncidentOut> fails { djugular.Error, djugular.hemorm.Error } {
        let qs = Incident.objects()
        if q.q is .Some(text) { qs = qs.filter { i => i.title.icontains(text) } }
        if q.explained_only { qs = qs.filter { i => i.explained_at.is_not_null() } }
        if q.min_screams is .Some(n) { qs = qs.filter { i => i.screams.gte(n) } }
        qs = match q.sort {
            "id" => qs.order_by { i => [i.id.asc()] }
            "-screams" => qs.order_by { i => [i.screams.desc(), i.id.desc()] }
            _ => qs.order_by { i => [i.id.desc()] }
        }
        djugular.api.cursor_paginate(qs, q.cursor, q.limit, { i => shown(i) })?
    }

    fn detail(id: i64) -> IncidentOut fails { djugular.Error, djugular.hemorm.Error } {
        shown(djugular.get_object_or_404(Incident.objects().filter { i => i.id.eq(id) })?)
    }

    fn report(data: IncidentIn) -> IncidentOut fails { djugular.Error, djugular.hemorm.Error } {
        let user = djugular.api.login_required()?
        djugular.check(|mut errors| {
            let taken = Incident.objects().filter { i => i.title.iexact(data.title) }.exists()?
            if taken {
                errors.add_code("title", "duplicate", "That incident has already been filed.")
            }
        })?
        shown(Incident.create(.{ title: data.title.clone(), report: data.report.clone(), screams: data.screams, reporter: user.key() })?)
    }
}
```

[Mount it](views.md#mount-an-app) at a path of its own, such as `/api`.

A view can't return a `djugular.hemorm.Model` directly, or ask for every field. A struct can't derive both `djugular.hemorm.Model` and `djugular.intake.Schema`: it fails to compile with `duplicate_definition`. When you add `killer` to `Incident`, nobody can see it until you put it in `IncidentOut` and copy it in `shown`.

## Formats

`djugular.intake.Schema` isn't tied to JSON. One derive generates format-agnostic encoding, decoding, validation, OpenAPI schemas and TypeScript types.

| Format | Media type | Use |
|---|---|---|
| JSON | `application/json` | Default for browsers, tools and OpenAPI |
| MessagePack | `application/msgpack` | Compact binary for services and Blood clients |
| CBOR | `application/cbor` | Binary with native bytes and timestamps |
| NDJSON | `application/x-ndjson` | Line-by-line [streaming exports](pulse.md#stream-rows-as-ndjson) |

A view doesn't care which format a caller speaks:

- **`Content-Type`** chooses the decoder for `@http.body`. An unsupported media type answers `415`.
- **`Accept`** chooses the encoder for the return value (defaulting to JSON). If nothing matches, djugular answers `406`.

Struct and enum options go in `@djugular.intake.Schema(..)`:

| Option | What it does |
|---|---|
| `rename_all: .Camel` / `.Snake` / `.Kebab` | Renames every field on the wire |
| `tag: "type"` | Discriminator key for an enum union |
| `forbid_unknown: true` / `false` | Rejects unknown keys on decode. On by default for request inputs, so a typo like `scream: 9` fails instead of silently falling back to `0` |
| `check: true` | Calls your `impl djugular.intake.Check` right after field rules |
| `description: "..."` | Shown in OpenAPI and generated TypeScript |

Field options include `rename`, `min_length`, `max_length`, `min`, `max`, `kind` (`.Email`, `.Url`, `.Slug`, `.Uuid`), `pattern`, and `ts_type: .String` (for 64-bit numbers above JavaScript's safe integer limit of `2^53 - 1`).

The same codecs work away from views too, for a webhook, a file or another service's answer:

```blood
fn read_report(text: str) -> Option<IncidentIn> needs { std.sys.Stdio } {
    match djugular.intake.read_json<IncidentIn>(text) {
        .Right { data } => .Some(data)
        .Wrong { errors } => {
            for e in errors { std.sys.Stdio.eprintln("${e.field} (${e.code}): ${e.message}") }
            .None
        }
    }
}
```

Use `djugular.intake.read_msgpack<T>(bytes)` and `djugular.intake.read_cbor<T>(bytes)` for binary payloads, and `djugular.intake.write_json`, `djugular.intake.write_msgpack` or `djugular.intake.write_cbor` to encode. Custom formats implement `djugular.intake.Encoder` and `djugular.intake.Decoder`.

## Check what comes in

`djugular.intake.Schema` shares its field rules with [forms](intake.md#define-a-form): `min_length`, `max_length`, `min`, `max`, `kind` and `pattern`. A field can be another schema struct, a tagged enum, or a `Vec` of them.

Validation runs in a single pass and reports every mistake at once, with dotted paths (`witnesses.2.email`) and machine-readable codes:

1. **Field and type checks** run during decode, along with any pure cross-field rule in `impl djugular.intake.Check` (when `check: true` is set).
2. **Database or request checks** run inside the view with `djugular.check(|mut errors| { ... })?`, which fails with a `422` if any error was added.

By the time your view reaches its business logic, the input is valid.

## Filtering and pagination

Put filters in a `@http.query_struct` that derives `djugular.intake.Schema`. Query parameters are read from text (`true`/`false`, numbers, optional values) and validate with the same rules as request bodies. Apply them to your `hemorm` query explicitly, and whitelist sort keys in a `match` with a unique tie-breaker such as `i.id.desc()`.

| Helper | Returns | When to use |
|---|---|---|
| `djugular.api.cursor_paginate(qs, cursor, limit, show)` | `djugular.api.CursorPage<T>` | Default for APIs: a row added or deleted between pages is never repeated or skipped |
| `djugular.api.paginate(qs, page, limit, show)` | `djugular.api.Page<T>` | Offset pagination when callers need page numbers and total counts |

Both take a mapper closure (`{ i => shown(i) }`) so a `QuerySet` of models can never be returned directly.

`cursor_paginate` is keyset pagination. Its cursors hold the ordering values of the row at the edge of the page, and the next page is the rows after it, so it doesn't count rows the way an offset does. It orders by your `order_by` (or the model's `ordering`), then by `id` if that isn't already there, so no two rows tie. Order by the model's own columns, ones that are never `NULL`. A cursor from another order, or one that's been changed by hand, gets a `422`.

## When it fails

Fail with a `djugular.Error`, [as in any view](views.md#stop-early). Because the view returns schema data, djugular formats the error as RFC 9457 Problem Details (`application/problem+json`, or the negotiated wire format):

```json
{
  "type": "https://djugular.dev/problems/validation",
  "title": "Unprocessable Content",
  "status": 422,
  "detail": "One or more fields are invalid.",
  "errors": [
    {"field": "title", "code": "required", "message": "This field is required."},
    {"field": "witnesses.2.email", "code": "invalid_email", "message": "Enter a valid email address."}
  ]
}
```

A `404` looks like:

```json
{
  "type": "about:blank",
  "title": "Not Found",
  "status": 404,
  "detail": "Not Found"
}
```

With `debug` on, `detail` says what happened. An address that no view matches is still a page unless it sits under a mounted API prefix.

## Say who is asking

`djugular.api.login_required()?` gives you the user, or answers `401`. With [`Tokens`](#set-it-up) provided, it accepts either of these. Like everything that asks who's logged in, it reads [auth's settings](auth.md#settings), so a view that calls it names `djugular.auth.Config` next to `djugular.Web`:

| From | How |
|---|---|
| Your own pages | The session they already have. Mutating requests still need [a CSRF token](middleware.md#csrf) |
| Another program | A token in an `Authorization: Bearer` header. No CSRF token needed |

Bearer tokens are only for API routes; `/admin/*` and browser `/accounts/*` pages answer `403` to `Authorization: Bearer`.

### Scoped personal access tokens

Declare your API's scopes as a unit enum with `@derive(djugular.api.Scopes)` (checked for duplicate and valid keys at compile time) and register them in the token settings, a `djugular.api.TokenOptions` that `main` provides with `djugular.api.Configured(token_options())`:

```blood
@derive(Copy, Eq, Show, djugular.api.Scopes)
pub enum Scope {
    @djugular.api.Scopes(key: "incidents:read", description: "Read incident reports")
    IncidentsRead
    @djugular.api.Scopes(key: "incidents:write", description: "File and edit incident reports")
    IncidentsWrite
}

fn token_options() -> djugular.api.TokenOptions {
    djugular.api.TokenOptions {
        enabled: true
        scopes: Scope.specs()
        max_per_user: 10
        max_lifetime_days: 90
        default_lifetime_days: 30
    }
}
```

A personal access token has scopes and an expiry date. Make one in code, passing the scopes it gets, or let people make, rotate and revoke their own at `/accounts/tokens/`. That page asks them to [prove who they are again](auth.md#ask-for-a-second-step) first, and shows the `dj_...` secret once:

```blood
fn new_pat(user: djugular.auth.User) -> str needs { djugular.Web, djugular.auth.Config, djugular.api.Config } fails { djugular.Error, djugular.hemorm.Error } {
    djugular.api.create_pat(user, "the canoe tracker", [Scope.IncidentsRead, Scope.IncidentsWrite])?
}
```

Check scopes inside API views. A token without the scope gets a `403` Problem Details answer with `WWW-Authenticate: Bearer error="insufficient_scope"`, and so does a scoped token on a view that only calls `login_required()`:

```blood
fn write_incident_user() -> djugular.auth.User needs { djugular.Web, djugular.auth.Config } fails { djugular.Error, djugular.hemorm.Error } {
    djugular.api.require_scope(Scope.IncidentsWrite)?
}
```

| `TokenOptions` field | Default | What it does |
|---|---|---|
| `enabled` | `false` | Turns on `/accounts/tokens/` |
| `scopes` | `[]` | The `djugular.api.ScopeSpec`s a token can be given, `Scope.specs()` |
| `max_per_user` | `25` | Live tokens one person can have |
| `max_lifetime_days`, `default_lifetime_days` | `365`, `90` | How long a token can last, and lasts unless they say. `0` allows tokens that never expire |
| `allow_unscoped_legacy` | `false` | Lets `create_token`'s unscoped tokens through `require_scope` |

| Helper | What it does |
|---|---|
| `require_scope(Scope.X)?` | Accepts browser sessions and Bearer tokens holding `Scope.X` (`require_token_scope` rejects browser sessions; `require_all_scopes` requires every listed scope) |
| `has_scope(Scope.X)?` | Returns `true` for browser sessions, or checks granted scopes on a Bearer token |
| `rotate_token(user, token_id)?` | Atomically revokes an existing token and mints a replacement with the same name, scopes, and expiry |
| `user_tokens(user)?` | Lists `djugular.auth.TokenInfo` summaries without hashes. `revoke_user_token`, `revoke_all_tokens` and `prune_expired_tokens` clear them out, and a password reset or `reset2fa` revokes all of them |

`djugular.api.create_token(user, name)?` makes a token with no scopes, for your own scripts. `require_scope(...)` turns it away unless `allow_unscoped_legacy: true` is in the token settings. In [the admin](morgue.md#whats-already-in-the-admin), `djugular.morgue.api_admins()` shows `ApiToken` read-only, with a **Revoke selected** action.

[Permissions](auth.md#permissions) work the same way for both session and Bearer users. To require authentication for an entire mounted API before any request body is parsed, check `djugular.api.login_required()` or `djugular.api.require_scope(...)` inside the mount handler in `Urls` or in `visitors`.

## CORS and rate limiting

Both wrap the site in `main`, after `visitors.Server`, so `OPTIONS` preflights work and `429 Too Many Requests` answers still carry CORS headers:

```blood
provide {
    tls.Unaudited
    djugular.Config(settings())
    djugular.Workers
    sql.sqlite.Open("camp.db", readers: 4)
    djugular.hemorm.Sql
    djugular.templatelet.Dir("templates")
    visitors.Server
    djugular.RateLimit(djugular.RateLimitOptions { path: "/api/", max: 60, window_secs: 60 })
    djugular.Cors(djugular.CorsOptions { origins: ["https://parents.example.com"], paths: ["/api/"], credentials: true })
} {
    djugular.manage()?
}
```

`RateLimit` counts each visitor's requests separately, by the address worked out as for [vitals](vitals.md#set-it-up): the address a debug server on `127.0.0.1` knows, or the one a proxy gives with `trust_proxy_headers: true` in your [settings](project.md#settings). Without that, `X-Forwarded-For` and `X-Real-IP` are ignored, so a visitor can't get a fresh allowance by making them up. Visitors whose address isn't known share one allowance, so behind a proxy, turn on `trust_proxy_headers` and have the proxy set `X-Forwarded-For`.

For stricter per-action limits inside a view (such as filing an incident or requesting a token), call `djugular.api.rate_limit("report:${user.id}", max: 10, window_secs: 60)?`.

See [Middleware](middleware.md#let-other-sites-in) for CORS details.

## Streaming and WebSockets

[pulse](pulse.md) has typed Server-Sent Events (`Topic<T>`), NDJSON streams (`StreamWriter<T>`) and WebSockets (`@derive(djugular.pulse.Socket)`), with typed clients from `blood run -- typescript`.

Ordinary views run on djugular's pool of 8 workers, which is built for short requests. Server-Sent Events run off that pool on Blood's `http.SseHub`, so an open `EventSource` tab doesn't hold a worker. WebSockets run on a separate pool of 16 tasks, one per open connection, so at most 16 are served at once ([more](pulse.md#set-it-up)). NDJSON exports are built in full before the response is sent, not sent row by row ([more](pulse.md#stream-rows-as-ndjson)).

## Describe it and generate clients

Provide [`djugular.api.Docs`](#set-it-up) in `main`:

- **`/openapi.json`** serves an OpenAPI 3.1 document built from your mounted services and compile-time `djugular.intake.Schema` definitions, including field constraints, discriminated unions and RFC 9457 error shapes.
- **`/docs/`** shows an interactive Scalar UI when `debug` is on.

### TypeScript client

```sh
blood run -- typescript
```

`djugular.api.manage()` runs it. It writes TypeScript types and a typed client, with a `fetch` call for each endpoint and typed Problem Details errors, from your mounted services. Rename a field in Blood and TypeScript flags every caller.

Packages beside djugular add to the same file through `djugular.Extras`: `djugular.pulse.Registered` adds [typed SSE subscriptions and WebSocket clients](pulse.md#set-it-up), and `djugular.inertia.Registered` adds [Inertia page types](inertia.md#typescript). A layer of your own can add more, with a `djugular.TypescriptPart`, using `djugular.ts_type` for a schema's TypeScript type.

JavaScript can't represent integers above `9,007,199,254,740,991` (`2^53 - 1`) without precision loss. Annotate large 64-bit IDs with `@djugular.intake.Schema(ts_type: .String)` to emit and serialize them as strings.

### Blood client and testing

Every `@derive(djugular.Views)` service generates a typed Blood client with a method per endpoint (speaking JSON or MessagePack):

```blood
fn first_title() -> str needs { http.Call } fails { http.ClientError } {
    let camp = IncidentApi.Client { base: "http://localhost:8000/api" }
    camp.detail(1)?.title.clone()
}
```

In a test, provide `http.Call.Loopback` and it calls your views directly with no network. Another Blood program can use the same client over HTTP.
