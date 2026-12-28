# Josh: deployment and the v2 horizon

Source: [raw remarks](../raw/2026-12-28-josh-deploy-horizon.md) from 2026-12-28, plus an empirical Blood 0.0.21 `wasm32-unknown-unknown` feasibility probe run against `templatelet`, `hemorm`, `intake`, `bloodline`, and `djugular`.

## What Josh decided

- **Deployment moves to #1 on the v2 horizon**, ahead of history (`forensics`), full-text search (`bloodhound`), scaffolding, and CMS building blocks, because deployment is one of Django's biggest enduring pain points.
- **Follow a `django-simple-deploy`-style plugin architecture** (inspired by Eric Matthes's project and its plugin pivot, which Josh contributed to directly and indirectly): a core inspection and automation engine with pluggable platform adapters.
- **Cover all four deployment tiers**, explicitly closing Django's gap on Cloudflare-style serverless/edge platforms (Cloudflare Containers and Cloudflare Workers, plus AWS Lambda / Cloud Run) alongside traditional VPS (`systemd` + Caddy) and container platforms (Docker, Fly.io, Kamal).

## Empirical Blood 0.0.21 `wasm32-unknown-unknown` probe

Compiled three probes directly against Blood 0.0.21 (`--target wasm32-unknown-unknown --emit ir`, no repo edits) and walked the LLVM IR call graph from each `@export` root:

| Probe | Reachable LLVM defs | `sqlite` refs | Reachable unresolved external symbols |
|---|---:|---:|---|
| `templatelet` standalone (`render_tpl`) | 1,144 (1,394 standalone) | 0 | `[]` (zero external imports) |
| Full `djugular` + `djugular.Host` + `hemorm.Memory` (`dj_handle`) | 11,356 | 4,296 | 10 (`__wasi_clock_time_get`, `getentropy`, 8 POSIX FS syscalls) |
| Full `djugular` + `djugular.Host` + custom `EdgeDb` (`dj_edge`) | 4,063 | 0 | 8 (`__wasi_clock_time_get`, `getentropy`, 6 POSIX FS syscalls from `std.sys.Fs`) |

Key findings:
- All five packages (`templatelet`, `hemorm`, `intake`, `bloodline`, `djugular`) and Blood's `http` compile cleanly to `wasm32-unknown-unknown` LLVM IR with zero compiler errors and zero C `native-src` entries.
- Swapping `hemorm.Db` to a custom edge layer eliminates 100% of `sqlite` code and trims reachable functions by 64% under `-ffunction-sections -fdata-sections`.
- The remaining 6 POSIX FS symbols come solely from `djugular.Host` bundling `std.sys.Fs`; a dedicated `djugular.EdgeHost` only needs host-provided `Clock` and `Random` plus async-capable bridges for D1/KV/R2/Queues.
- Linking a final `.wasm` cdylib locally requires `wasm-ld` (`brew install lld` or `BLOOD_WASM_LD`).

## Pages fed

- [Deployment](../parts/deploy.md)
- [Parts index](../parts/README.md)
- [Roadmap](../roadmap.md)
- [Packages](../packages.md)
- [Open questions](../open-questions.md)
