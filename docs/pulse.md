# Real-time and streaming

pulse keeps a page up to date while somebody watches it: Server-Sent Events (`Topic<T>`), NDJSON streams with an end (`StreamWriter<T>`), and typed WebSockets (`@derive(djugular.pulse.Socket)`). They share one `djugular.pulse.Broker`, which passes each message on to whoever's listening.

## Live updates with Server-Sent Events

Write your events as an enum that derives `djugular.intake.Schema`. Publish one once the transaction that caused it has committed, and visitors who are allowed to see it get it from an SSE route:

```blood
@derive(djugular.intake.Schema)
pub struct IncidentSummary {
    pub id: i64
    pub title: str
}

@derive(djugular.intake.Schema)
@djugular.intake.Schema(tag: "type")
pub enum IncidentEvent {
    Reported { incident: IncidentSummary }
    Explained { id: i64 }
}

fn announce(incident: Incident) needs { djugular.Web, djugular.pulse.Broker } fails { djugular.Error } {
    let summary = IncidentSummary { id: incident.id, title: incident.title.clone() }
    djugular.pulse.publish("incidents", IncidentEvent.Reported { incident: summary })?
}
```

A stream picks up where it left off from `Last-Event-ID`, sends a comment now and then so the connection stays open, and ends when the browser goes away. A browser's `EventSource` can't send an `Authorization` header, so SSE routes use the session, and check `Origin`.

## Stream rows as NDJSON

For a stream with an end, such as an export, write records to a `djugular.pulse.StreamWriter<T>` inside `djugular.pulse.ndjson_stream`. Each record is one line of `application/x-ndjson`.

> [!NOTE]
> `StreamWriter` keeps every line, and sends them all once `ndjson_stream` returns. The whole export is held in memory, and the client sees nothing until the last row. Sending lines as they're written isn't built yet, so split a large export into pages.

## WebSockets

A WebSocket is a service of its own that derives `djugular.pulse.Socket`, apart from your views, since a connection stays open:

```blood
@derive(djugular.intake.Schema)
@djugular.intake.Schema(tag: "type")
pub enum CounselorIn {
    CheckIn { @djugular.intake.Schema(min_length: 1, max_length: 50) cabin: str, @djugular.intake.Schema(min: 0) campers: i64 }
    Ping
}

@derive(djugular.intake.Schema)
@djugular.intake.Schema(tag: "type")
pub enum CounselorOut {
    Welcome { counselor: str }
    CheckedIn { cabin: str, campers: i64, by: str }
    Pong
}

@derive(djugular.pulse.Socket)
pub service CounselorSocket {
    fn on_connect(conn: djugular.pulse.Conn<CounselorOut>) fails { djugular.Error, djugular.hemorm.Error }
    fn on_message(conn: djugular.pulse.Conn<CounselorOut>, msg: CounselorIn) fails { djugular.Error, djugular.hemorm.Error }
    fn on_close(conn: djugular.pulse.Conn<CounselorOut>)
}
```

Implement it with a layer. Inside a handler, `conn.join("cabin-checkins")?` subscribes the connection and `djugular.pulse.broadcast("cabin-checkins", msg)?` reaches every connected counselor:

```blood
layer CounselorSocketImpl: CounselorSocket needs { djugular.pulse.Broker } {
    fn on_connect(conn: djugular.pulse.Conn<CounselorOut>) fails { djugular.Error, djugular.hemorm.Error } {
        conn.join("cabin-checkins")?
        conn.send(.Welcome { counselor: "on duty" })?
    }
    fn on_message(conn: djugular.pulse.Conn<CounselorOut>, msg: CounselorIn) fails { djugular.Error, djugular.hemorm.Error } {
        match msg {
            .CheckIn { cabin, campers } => djugular.pulse.broadcast("cabin-checkins", CounselorOut.CheckedIn { cabin: cabin.clone(), campers, by: "counselor" })?
            .Ping => conn.send(.Pong)?
        }
    }
    fn on_close(conn: djugular.pulse.Conn<CounselorOut>) { conn.leave("cabin-checkins") }
}
```

A `djugular.pulse.Sockets` layer tells the server which paths are WebSockets, checks each upgrade, and hands the connection to its socket:

```blood
layer CampSockets: djugular.pulse.Sockets needs { CounselorSocket, djugular.pulse.Broker, djugular.hemorm.Db, djugular.Configuration, djugular.auth.BearerTokens, djugular.auth.Config, std.sys.Net, std.sys.Clock, std.tasks.Tasks, tls.Tls } {
    fn paths() -> Vec<str> { ["/ws/counselors/"] }
    fn handshake(_path: str, req: http.Request) -> djugular.pulse.WsHandshake { djugular.pulse.ws_login_required(req) }
    fn serve(path: str, conn_id: u64, move duplex: http.Duplex) -> Option<http.Duplex> {
        if path != "/ws/counselors/" { return .Some(move duplex) }
        CounselorSocket.serve_duplex(move duplex, conn_id)
        .None
    }
}
```

The handshake runs before `101 Switching Protocols`, so a rejected client gets a real HTTP answer:

- `djugular.pulse.ws_handshake(req)` checks the upgrade headers (`400`) and, when the browser sends cookies, that `Origin` is the site's own or in `csrf_trusted_origins` (`403`).
- `djugular.pulse.ws_login_required(req)` does the same, then turns away a visitor without a session or an unscoped `Authorization: Bearer` token with `401`. `djugular.pulse.ws_user(req)` says who they are, for a check of your own. Both need `djugular.auth.BearerTokens`, and a token only gets in with [`djugular.api.Tokens`](api.md#set-it-up) provided.

Messages can arrive in fragments, which djugular puts back together. A message longer than `djugular.pulse.WS_MAX_MESSAGE` (1 MiB), or an unmasked frame, closes the connection.

## Set it up

`djugular.pulse` is a package of its own, next to `djugular`. Add `Dep { name: "djugular.pulse", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` to `deps` in your site's `package.blood`.

`djugular.Host` leaves real-time off. To turn it on, provide in `main`:

- `http.SseHub.Memory(http.SseHubConfig {})`, which holds open SSE streams on the network reactor.
- `djugular.pulse.MemoryBroker()`, the pub/sub that `publish`, `broadcast`, and `conn.join` use. It needs the `SseHub`, so it comes after it.
- [`djugular.auth`'s layers](auth.md#set-it-up), since `ws_login_required` and `ws_user` read the session and Bearer tokens through them.
- Your socket layers, and the `Sockets` layer that lists them. A site with SSE and no WebSockets provides `djugular.pulse.NoSockets` instead.
- `djugular.pulse.Live`, which hands the server's WebSocket upgrades to `Sockets` and its SSE streams to the broker. It comes after them.
- `djugular.pulse.Registered(..)` with your streams and sockets, so [`blood run -- typescript`](api.md#typescript-client) (from [`djugular.api`](api.md#set-it-up)) emits typed `EventSource` subscriptions and `TypedSocket<In, Out>` wrappers alongside your REST client, and `inspect` lists them.

```blood
pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error, std.sys.IoError } {
    let incidents = djugular.pulse.Topic<IncidentEvent> { name: "incidents" }
    provide {
        tls.Unaudited
        djugular.Config(settings())
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        djugular.templatelet.Dir("templates")
        djugular.auth.Defaults
        djugular.auth.Middleware
        http.SseHub.Memory(http.SseHubConfig {})
        djugular.pulse.MemoryBroker()
        CounselorSocketImpl
        CampSockets
        djugular.pulse.Live
        djugular.pulse.Registered(streams: [incidents.spec("/api/events/")], sockets: [CounselorSocket.spec("/ws/counselors/")])
        visitors.Server
    } {
        if djugular.auth.manage()? { return }
        djugular.manage()?
    }
}
```

WebSockets run on their own fixed pool of 16 tasks, off the request workers, so a socket never takes a worker from ordinary pages. Each open connection holds one of those tasks until it closes: at most 16 WebSockets are served at once, and further upgrades (up to 128) wait, already switched to the WebSocket protocol, until one closes. That suits a staff dashboard or a few cabins of counselors, not thousands of open tabs.
