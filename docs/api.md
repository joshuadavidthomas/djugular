# APIs

> [!WARNING]
> What works: `intake.Schema` (JSON, MessagePack, CBOR, NDJSON, query structs, multi-error validation, `impl intake.Check`), `djugular.api.check`, `Content-Type` / `Accept` negotiation, RFC 9457 Problem Details, Bearer tokens, cursor and offset pagination, `djugular.Cors`, `djugular.RateLimit`, `djugular.api.rate_limit`, `/openapi.json` (3.1), `/docs/` (Scalar in debug), and `blood run -- typescript`. [Streaming and WebSockets](#streaming-and-websockets) aren't built yet.

Some of the people asking about Camp Redwater are programs. A view for them takes a struct and gives one back, and djugular handles the wire format, validation, errors, OpenAPI document and TypeScript client.

## Write one

It's the same as [any other view](views.md), with structs that derive `intake.Schema`:

```blood
/// What the camp says about an incident.
@derive(intake.Schema)
pub struct IncidentOut {
    pub id: i64
    pub title: str
    pub screams: i64
}

/// Somebody who saw what happened.
@derive(intake.Schema)
pub struct WitnessIn {
    @intake.Schema(min_length: 1, max_length: 150) name: str
    @intake.Schema(max_length: 254, kind: .Email) email: str
}

/// What somebody may report.
@derive(intake.Schema)
@intake.Schema(check: true)
pub struct IncidentIn {
    @intake.Schema(min_length: 1, max_length: 200) title: str
    report: str = ""
    @intake.Schema(min: 0) screams: i64 = 0
    @intake.Schema(max_length: 50) witnesses: Vec<WitnessIn> = []
}

impl intake.Check for IncidentIn {
    fn check(data: Self, mut errors: intake.Errors) {
        if data.screams >= 5 && data.witnesses.is_empty() {
            errors.add_code("witnesses", "witness_required", "Five or more screams need at least one witness.")
        }
    }
}

/// Filters and cursor for listing incidents.
@derive(intake.Schema)
pub struct IncidentQuery {
    @intake.Schema(max_length: 100) q: Option<str> = .None
    explained_only: bool = false
    @intake.Schema(min: 0) min_screams: Option<i64> = .None
    sort: str = "-id"
    cursor: Option<str> = .None
    @intake.Schema(min: 1, max: 100) limit: u64 = 25
}

@derive(djugular.Views)
pub service IncidentApi {
    @http.get(path: "/incidents/")
    @http.query_struct(q)
    fn list(q: IncidentQuery) -> djugular.api.CursorPage<IncidentOut> fails { djugular.Error, hemorm.Error }

    @http.get(path: "/incidents/{id}/")
    fn detail(id: i64) -> IncidentOut fails { djugular.Error, hemorm.Error }

    @http.post(path: "/incidents/", status: 201)
    @http.body(data)
    fn report(data: IncidentIn) -> IncidentOut fails { djugular.Error, hemorm.Error }
}

fn shown(incident: Incident) -> IncidentOut {
    IncidentOut { id: incident.id, title: incident.title.clone(), screams: incident.screams }
}

pub layer IncidentApiViews: IncidentApi needs { djugular.Web } {
    fn list(q: IncidentQuery) -> djugular.api.CursorPage<IncidentOut> fails { djugular.Error, hemorm.Error } {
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

    fn detail(id: i64) -> IncidentOut fails { djugular.Error, hemorm.Error } {
        shown(djugular.get_object_or_404(Incident.objects().filter { i => i.id.eq(id) })?)
    }

    fn report(data: IncidentIn) -> IncidentOut fails { djugular.Error, hemorm.Error } {
        let user = djugular.api.login_required()?
        djugular.api.check(|mut errors| {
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

There's no way to return a `hemorm.Model` directly or ask for every field. `@derive(intake.Schema)` is refused on a model struct. When you add `killer` to `Incident`, nobody can see it until you put it in `IncidentOut` and copy it in `shown`.

## Formats

`intake.Schema` isn't tied to JSON. One derive generates format-agnostic encoding, decoding, validation, OpenAPI schemas and TypeScript types.

| Format | Media type | Use |
|---|---|---|
| JSON | `application/json` | Default for browsers, tools and OpenAPI |
| MessagePack | `application/msgpack` | Compact binary for services and Blood clients |
| CBOR | `application/cbor` | Binary with native bytes and timestamps |
| NDJSON | `application/x-ndjson` | Line-by-line [streaming exports](#stream-rows-as-ndjson) |

A view doesn't care which format a caller speaks:

- **`Content-Type`** chooses the decoder for `@http.body`. An unsupported media type answers `415`.
- **`Accept`** chooses the encoder for the return value (defaulting to JSON). If nothing matches, djugular answers `406`.

Struct and enum options go in `@intake.Schema(..)`:

| Option | What it does |
|---|---|
| `rename_all: .Camel` / `.Snake` / `.Kebab` | Renames every field on the wire |
| `tag: "type"` | Discriminator key for an enum union |
| `forbid_unknown: true` / `false` | Rejects unknown keys on decode. On by default for request inputs, so a typo like `scream: 9` fails instead of silently falling back to `0` |
| `check: true` | Calls your `impl intake.Check` right after field rules |
| `description: "..."` | Shown in OpenAPI and generated TypeScript |

Field options include `rename`, `min_length`, `max_length`, `min`, `max`, `kind` (`.Email`, `.Url`, `.Slug`, `.Uuid`), `pattern`, and `ts_type: .String` (for 64-bit numbers above JavaScript's safe integer limit of `2^53 - 1`).

The same codecs work away from views too, for a webhook, a file or another service's answer:

```blood
fn read_report(text: str) -> Option<IncidentIn> needs { std.sys.Stdio } {
    match intake.read_json<IncidentIn>(text) {
        .Right { data } => .Some(data)
        .Wrong { errors } => {
            for e in errors { std.sys.Stdio.eprintln("${e.field} (${e.code}): ${e.message}") }
            .None
        }
    }
}
```

Use `intake.read_msgpack<T>(bytes)` and `intake.read_cbor<T>(bytes)` for binary payloads, and `intake.write_json`, `intake.write_msgpack` or `intake.write_cbor` to encode. Custom formats implement `intake.Encoder` and `intake.Decoder`.

## Check what comes in

`intake.Schema` shares its field rules with [forms](intake.md#define-a-form): `min_length`, `max_length`, `min`, `max`, `kind` and `pattern`. A field can be another schema struct, a tagged enum, or a `Vec` of them.

Validation runs in a single pass and reports **every** mistake at once, with dotted paths (`witnesses.2.email`) and machine-readable codes:

1. **Field and type checks** run during decode, along with any pure cross-field rule in `impl intake.Check` (when `check: true` is set).
2. **Database or request checks** run inside the view with `djugular.api.check(|mut errors| { ... })?`, which fails with a `422` if any error was added.

By the time your view reaches its business logic, the input is valid.

## Filtering and pagination

Put filters in a `@http.query_struct` that derives `intake.Schema`. Query parameters coerce strings cleanly (`true`/`false`, numbers, optional values) and validate with the same rules as request bodies. Apply them to your `hemorm` query explicitly, and whitelist sort keys in a `match` with a unique tie-breaker such as `i.id.desc()`.

| Helper | Returns | When to use |
|---|---|---|
| `djugular.api.cursor_paginate(qs, cursor, limit, show)` | `djugular.api.CursorPage<T>` | Default for APIs: stable when new rows arrive, requires a unique ordering |
| `djugular.api.paginate(qs, page, limit, show)` | `djugular.api.Page<T>` | Offset pagination when callers need page numbers and total counts |

Both take a mapper closure (`{ i => shown(i) }`) so a `QuerySet` of models can never be returned directly.

## When it fails

Fail with a `djugular.Error`, [as in any view](views.md#stop-early). Because the view returns schema data, djugular formats the error as **RFC 9457 Problem Details** (`application/problem+json`, or the negotiated wire format):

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

`djugular.api.login_required()?` gives you the user, or answers `401`. It accepts either:

| From | How |
|---|---|
| Your own pages | The session they already have. Mutating requests still need [a CSRF token](middleware.md#csrf) |
| Another program | A token in an `Authorization: Bearer` header. No CSRF token needed |

Make a token for a user:

```blood
fn new_token(user: djugular.auth.User) -> str needs { djugular.Web } fails { hemorm.Error } {
    djugular.api.create_token(user, "the canoe tracker")?
}
```

That's the only time the raw token is shown. The database stores a hash, and staff can revoke it in [the admin](morgue.md) or with `djugular.api.revoke_token`.

[Permissions](auth.md#permissions) work the same way for both session and Bearer users. To require authentication for an entire mounted API before any request body is parsed, check `djugular.api.login_required()` inside the mount handler in `Urls` or in `visitors`.

## CORS and rate limiting

Both wrap the site in `main`, after `visitors.Server`, so `OPTIONS` preflights work and `429 Too Many Requests` answers still carry CORS headers:

```blood
provide {
    djugular.Config(settings())
    djugular.Workers
    sql.sqlite.Open("camp.db", readers: 4)
    hemorm.Sql
    templatelet.Dir("templates")
    visitors.Server
    djugular.RateLimit(djugular.RateLimitOptions { path: "/api/", max: 60, window_secs: 60 })
    djugular.Cors(djugular.CorsOptions { origins: ["https://parents.example.com"], paths: ["/api/"], credentials: true })
} {
    djugular.manage()?
}
```

For stricter per-action limits inside a view (such as filing an incident or requesting a token), call `djugular.api.rate_limit("report:${user.id}", max: 10, window_secs: 60)?`.

See [Middleware](middleware.md#let-other-sites-in) for CORS details.

## Streaming and WebSockets

Ordinary views run on djugular's 8-worker pool, which is built for short request/response work. Long-lived streams and sockets run off the worker pool on Blood's `http.SseHub` and `http.PipeLane`, so thousands of open tabs won't stall the site or hold database readers idle.

### Live updates with Server-Sent Events

Define a typed `djugular.api.Topic<T>` for events. Publish from a view (after the transaction commits), and subscribe on an SSE route after checking auth:

```blood
@derive(intake.Schema)
@intake.Schema(tag: "type")
pub enum IncidentEvent {
    Reported { incident: IncidentOut }
    Explained { id: i64 }
}

fn announce(incident: Incident) needs { djugular.Web, djugular.api.Broker } fails { djugular.Error } {
    djugular.api.publish("incidents", IncidentEvent.Reported { incident: shown(incident) })?
}
```

SSE streams support `Last-Event-ID` resumption, automatic keepalive comments, and clean disconnect handling without polling the database. Because browser `EventSource` cannot send `Authorization` headers, browser SSE routes use sessions with automatic `Origin` checks.

### Stream rows as NDJSON

For finite streams such as exports or incremental generation, a streaming handler writes records directly to a `djugular.api.StreamWriter<T>` without buffering the whole response in memory.

### WebSockets

WebSockets use a dedicated lifecycle service deriving `djugular.Socket`, keeping long-lived connections separate from request/response views:

```blood
@derive(intake.Schema)
@intake.Schema(tag: "type")
pub enum CounselorIn {
    CheckIn { @intake.Schema(min_length: 1, max_length: 50) cabin: str, @intake.Schema(min: 0) campers: i64 }
    Ping
}

@derive(intake.Schema)
@intake.Schema(tag: "type")
pub enum CounselorOut {
    Welcome { counselor: str }
    CheckedIn { cabin: str, campers: i64, by: str }
    Pong
}

@derive(djugular.Socket)
pub service CounselorSocket {
    fn on_connect(conn: djugular.api.Conn<CounselorOut>) fails { djugular.Error, hemorm.Error }
    fn on_message(conn: djugular.api.Conn<CounselorOut>, msg: CounselorIn) fails { djugular.Error, hemorm.Error }
    fn on_close(conn: djugular.api.Conn<CounselorOut>)
}
```

- **Auth before upgrade:** session or token checks and `Origin` verification run before the `101 Switching Protocols` handshake, so rejected connections receive a real `401` or `403`.
- **Broadcast:** `conn.join("cabin-checkins")?` and `djugular.api.broadcast("cabin-checkins", msg)?` reach every connected counselor.
- **Database safety:** handlers run on the worker pool while idle sockets wait on the network reactor, so a database query never blocks other connections.

## Describe it and generate clients

Add `djugular.api.app()` to `apps` in your settings:

- **`/openapi.json`** serves an OpenAPI 3.1 document built from your mounted services and compile-time `intake.Schema` definitions, including field constraints, discriminated unions and RFC 9457 error shapes.
- **`/docs/`** shows an interactive Scalar UI when `debug` is on.

### TypeScript client

```sh
blood run -- typescript
```

Along with [Inertia page types](inertia.md#typescript), `typescript` emits TypeScript types and a typed client (covering `fetch` endpoints, typed SSE subscriptions, WebSocket message unions and structured Problem Details errors) directly from your registered services. Rename a field in Blood and TypeScript flags every caller.

JavaScript can't represent integers above `9,007,199,254,740,991` (`2^53 - 1`) without precision loss. Annotate large 64-bit IDs with `@intake.Schema(ts_type: .String)` to emit and serialize them as strings.

### Blood client and testing

Every `@derive(djugular.Views)` service generates a typed Blood client with a method per endpoint (speaking JSON or MessagePack):

```blood
fn first_title() -> str needs { http.Call } fails { http.ClientError } {
    let camp = IncidentApi.Client { base: "http://localhost:8000/api" }
    camp.detail(1)?.title.clone()
}
```

In a test, provide `http.Call.Loopback` and it calls your views directly with no network. Another Blood program can use the same client over HTTP.
