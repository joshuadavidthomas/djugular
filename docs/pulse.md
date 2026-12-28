# Real-time and streaming

pulse is djugular's real-time layer: typed Server-Sent Events (`Topic<T>`), finite NDJSON streams (`StreamWriter<T>`), and typed WebSockets (`@derive(djugular.pulse.Socket)`), backed by a shareable pub/sub `djugular.pulse.Broker`.

## Live updates with Server-Sent Events

Define an `intake.Schema` enum for your events, publish from any view (after the transaction commits), and stream from an SSE route after checking auth:

```blood
@derive(intake.Schema)
pub struct IncidentSummary {
    pub id: i64
    pub title: str
}

@derive(intake.Schema)
@intake.Schema(tag: "type")
pub enum IncidentEvent {
    Reported { incident: IncidentSummary }
    Explained { id: i64 }
}

fn announce(incident: Incident) needs { djugular.Web, djugular.pulse.Broker } fails { djugular.Error } {
    let summary = IncidentSummary { id: incident.id, title: incident.title.clone() }
    djugular.pulse.publish("incidents", IncidentEvent.Reported { incident: summary })?
}
```

SSE streams support `Last-Event-ID` resumption, automatic keepalive comments, and clean disconnect handling without polling the database. Because browser `EventSource` cannot send `Authorization` headers, browser SSE routes use sessions with automatic `Origin` checks.

## Stream rows as NDJSON

For finite streams such as exports or incremental generation, a streaming handler writes records directly to a `djugular.pulse.StreamWriter<T>` without buffering the whole response in memory.

## WebSockets

WebSockets use a dedicated lifecycle service deriving `djugular.pulse.Socket`, keeping long-lived connections separate from request/response views:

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

@derive(djugular.pulse.Socket)
pub service CounselorSocket {
    fn on_connect(conn: djugular.pulse.Conn<CounselorOut>) fails { djugular.Error, hemorm.Error }
    fn on_message(conn: djugular.pulse.Conn<CounselorOut>, msg: CounselorIn) fails { djugular.Error, hemorm.Error }
    fn on_close(conn: djugular.pulse.Conn<CounselorOut>)
}
```

- **Auth before upgrade:** session or token checks and `Origin` verification run before the `101 Switching Protocols` handshake, so rejected connections receive a real `401` or `403`.
- **Broadcast:** `conn.join("cabin-checkins")?` and `djugular.pulse.broadcast("cabin-checkins", msg)?` reach every connected counselor.
- **Database safety:** handlers run on the worker pool while idle sockets wait on the network reactor, so a database query never blocks other connections.
- **TypeScript client:** register your SSE and WebSocket specs on `djugular.Settings`, and [`blood run -- typescript`](api.md#typescript-client) emits typed `EventSource` subscriptions and `TypedSocket<In, Out>` wrappers alongside your REST client.
