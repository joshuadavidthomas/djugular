# Josh: deployment blind 2x2 A/B test and Pass 1 approval

Following [Josh's deployment direction](2026-12-28-josh-deploy-horizon.md), two competing specifications for `djugular.deploy` were evaluated blind by Claude Opus 5.6 and GPT 6.3 Astra (each writing a Camp Redwater deployment module + custom third-party plugin, probing Blood 0.0.21, and scoring out of 40):

| Evaluator | Proposal A (Service Registry + Pure `DeployPlan`) | Proposal B (Pre-Boot `Manifest` + Sandboxed `Host` + Unified `runtime`) |
|---|---:|---:|
| Claude Opus 5.6 | 18 / 40 | 18 / 40 |
| GPT 6.3 Astra | 22 / 40 | 21 / 40 |
| **Average** | **20.0 / 40** | **19.5 / 40** |

Both evaluators converged on the same Blood 0.0.21 realities and production safety fixes:

1. **Stacked `Platforms` service layers, not struct-of-`fn` pointers:** `fn(...) needs { Host }` struct fields are a syntax error in Blood 0.0.21, and `With(extra: Vec<Plugin>)` hit `view_escapes` while preventing configurable plugins. Stacked `Platforms` layers (`pub layer HetznerBox(size: str): djugular.deploy.Platforms needs { djugular.deploy.Platforms }`) compiled and passed tests cleanly.
2. **`region` is a reserved keyword in Blood 0.0.21:** renamed to `location`.
3. **Pre-boot `Manifest` + pure `probe -> plan`:** running `deploy` pre-boot avoids requiring a live production database or secrets on a laptop; read-only `Probe` declarations give plugins provider discovery and existing-file reads while keeping planning pure and dry-run honest; `check_manifest(manifest)` prevents `Manifest`/`Settings` drift.
4. **3-way SHA-256 reconciliation (`.djugular/deploy.state.json`)** replaces brittle comment markers, works for strict JSON/TOML, blocks path traversal, and refuses to clobber user-edited files without `--overwrite-modified`.
5. **Typed stdin-only secret delivery + redaction:** secrets are piped via `std.sys.spawn_stdin`, never passed in CLI arguments, and scrubbed from stdout, stderr, and `.djugular/deploy.log`.
6. **Exact-match health checks + `djugular.health.Readiness` service:** pure `fn()` callbacks cannot inspect live services; a `Readiness` service (`default Healthy`) supports DB/cache/queue checks with 2s caching, drain awareness (`503` on `SIGTERM`), and generic public bodies (details sent to `Coroner` only).
7. **Pre-open fail-closed SQLite restore:** `bloodbank.restore_if_missing` runs before `sql.sqlite.Open` (which creates a blank file before the `provide` body runs) and fails closed on unreachable buckets or blank DBs over existing backups.
8. **Cloudflare Workers Wasm reality:** Opus compiled a real Blood `http.Api` app to `wasm32-unknown-unknown` (~70 KB gzipped, answered `200` in Node with zero imports) and confirmed JSPI worked under Node 24 with zero Blood compiler changes, whereas a pure-Blood suspend/resume trampoline cannot suspend inside `hemorm.Db.run`.

## What Josh decided

- Approved plain `djugular.deploy` naming and the synthesized 3-pass plan (Pass 1: Core + Tier 1/2 `vps`, `docker`, `fly`, `kamal`, `cloudflare-containers`; Pass 2: Tier 3 AWS Lambda & Cloud Run + `deploy embed`; Pass 3: Tier 4 Cloudflare Workers Wasm via `EdgeHost` + JSPI).

## Pages fed

- [Deployment](../parts/deploy.md)
- [Roadmap](../roadmap.md)
- [Open questions](../open-questions.md)
