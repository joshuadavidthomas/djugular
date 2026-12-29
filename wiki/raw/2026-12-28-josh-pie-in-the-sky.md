# Josh: pie-in-the-sky horizon ideas

From an agent conversation on 2026-12-28 after shipping deployment (Tiers 1–4), the human docs cleanup, `skills/djugular`, `llms.txt`, `blood run -- inspect --json`, and `blood run -- check --json`.

## Josh

> Okay what pie in the sky features should we be thinking about?

(After reviewing the proposed list below: Blood-effect testing/replay/simulation, compile-time tenant isolation, zero-config smoke crawler, built-in MCP server, structured LLM primitives, live agent benchmark, self-hosted Sentry in `morgue`, zero-JS reactive HTML partials, search + row audit -> Wagtail-style CMS, browser Service Worker Wasm mode, and multi-node LTX SQLite read replicas:)

> Yep, you read my mind, testing framework but also all of that, lets capture it to the roadmap

## Proposed ideas discussed

1. **Blood-effect superpowers (impossible in Python/Django without monkey-patching):**
   - Deterministic bug replay & FoundationDB-style simulation testing (placeholder name: `seance`) across all Blood layers (`Clock`, `Random`, `hemorm.Db`, `http.Client`, `capillary`, `drip`, `cache`, `tourniquet`, `bloodbank`).
   - Compile-time tenant isolation (placeholder name: `quarantine`): `@hemorm.Model(tenant: "...")` + `ScopedDb` layer so querying a tenant-scoped model without an active tenant scope fails to compile.
   - Zero-config full-site smoke crawler (`blood run -- smoke`): walks `Site.urls()`, seeds via `specimens`, asserts zero 500s, zero N+1s (`vitals`), zero Secret Guard triggers, and valid HTML/OpenAPI output.
2. **Agent-first web framework:**
   - Built-in MCP server for every djugular app (`blood run -- mcp`) exposing `inspect`, `check`, `vitals` traces, migrations, dev flags, `drip` queues, and `coroner` reports over stdio.
   - First-class structured LLM primitives (placeholder name: `oracle` / `djugular.ai`) built on `intake.Schema` JSON Schema + validation-feedback retries, `pulse` streaming, `vitals` cost/token tracking, and offline `FakeLlm` layers.
   - Live agent benchmark ("dogfood the one-liner"): hand fresh agents the README one-liner with real app briefs, measure first-shot compile + test pass rates, and feed failures back into `skills/djugular/` and `check --json`.
3. **Django ecosystem white whales:**
   - Self-hosted Sentry inside `morgue` (`coroner`): fingerprint grouping, occurrence counts, first/last seen, and scrubbed `vitals` SQL waterfalls + request snapshots attached to each 500.
   - Zero-JS reactive HTML partials (`pulse` v2): combine `hemorm.Db` write layers, `templatelet` single-block rendering, and `pulse` SSE to push HTML diffs on commit.
   - Unified FTS5/`tsvector` search (`bloodhound`) + row revision history/audit (`forensics`) leading to a compile-checked Wagtail-style CMS (`StreamField` as Blood tagged enums).
4. **Moonshots:**
   - Run the whole app offline inside a browser tab via `djugular.edge` (`wasm32-unknown-unknown`) + Service Worker + OPFS/IndexedDB.
   - Multi-node SQLite read replicas (placeholder name: `bloodstream`) tailing `bloodbank` LTX frames over HTTP/SSE and proxying writes to primary.
