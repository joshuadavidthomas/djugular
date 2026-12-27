# Blind 2x2 A/B Evaluation: Inertia + Hybrid Vite Integration

Date: 2026-12-27
Models: `claude-opus-5-6` (`claudeAgent`, effort: high) and `gpt-6.3-astra` (`codex`, reasoningEffort: high)
Blindness: Models saw only their assigned spec and `src/camp/` syntax; `docs/inertia.md`, `docs/project.md`, `src/stubs/djugular/inertia.blood`, and `wiki/` were excluded.

## Proposals tested

- **Proposal A ("Explicit Classic + Settings-driven Managed Vite"):** `intake.Form` + `set_errors`/`redirect`, Vite fields on `djugular.Settings`, `vite.config.ts` reading `DJUGULAR_*` env vars, separate `ErrorPage` wrapper layer, `vite_react_refresh()` + `vite_asset(...)`, and `frontend/djugular.d.ts` (prop types only).
- **Proposal B ("Schema-Unified + Zero-Duplication Vite Bridge + Typed Routes"):** `@derive(djugular.inertia.Page)` built on `intake.Schema`, auto-flashing `djugular.inertia.validate<T>()?` / `check`, dedicated `djugular.vite.Assets` layer + `.djugular/vite.json` bridge + `djugular()` Vite plugin, single `{{ vite_head(...) }}` tag, `error_component` on `Config`, `blood run -- build`, and unified `frontend/djugular.ts` with Wayfinder-style `routes.*` helpers + API client.

## Scores (1-10)

| Dimension | A (Opus) | A (Astra) | A avg | B (Opus) | B (Astra) | B avg |
|---|---:|---:|---:|---:|---:|---:|
| (a) First-try guessability | 6 | 6 | 6.0 | 6 | 6 | 6.0 |
| (b) Safety | 6 | 7 | 6.5 | 7 | 7 | 7.0 |
| (c) Dev / Build / Vite UX | 5 | 6 | 5.5 | 5 | 8 | 6.5 |
| (d) Blood + TypeScript fit | 7 | 7 | 7.0 | 8 | 7 | 7.5 |
| **Overall** | **6.00** | **6.50** | **6.25** | **6.50** | **7.00** | **6.75** |

## Convergent findings across all 4 runs

1. **Single dev proxy prefix (`/__vite/`) instead of a hardcoded path list:** Proxying `/@vite/*`, `/@react-refresh`, `/frontend/*`, `/node_modules/*` misses `/@id/*`, `/@fs/*`, `public/*`, and HMR at `/`. Setting `base: '/__vite/'` in managed dev mode via the `djugular()` Vite plugin lets djugular proxy one prefix cleanly (HTTP via `http.PipeLane.Live` + HMR WebSocket via `http.Outcome.Upgrade` / `http.Duplex`).
2. **Generate TypeScript `type`, not `interface`:** `@inertiajs/react`'s `usePage<T extends PageProps>()` requires an implicit index signature, which `interface` fails to satisfy. Deferred and optional props must be emitted as optional (`prop?: T`). Also add `typescript --check` for CI.
3. **`djugular.vite.Fake` for tests:** Blood unit tests rendering full initial HTML must not depend on Node or a built `manifest.json`.
4. **Manifest location & `root`:** Vite defaults to `.vite/manifest.json` (in a dot-directory skipped by static collectors); set `manifest: 'manifest.json'` via the plugin, accept both paths, skip double-hashing manifest files, and expose `root: str = "."` for workspace-subpath apps like `src/camp`.
5. **Session & redirect safety:** Validate same-origin `Referer` in `validate<T>()` (prevent open redirects), always send `Vary: X-Inertia`, script-safe JSON (`<\/script>`), `303` on mutating redirects, `409 X-Inertia-Location` when redirecting an Inertia visit to a non-Inertia page, and auto-clear history on logout.
6. **Dev vs. prod SSR:** Use Vite's built-in `/__inertia_ssr` during managed dev (avoiding stale built bundles) and a supervised Node/Bun SSR process (or external URL) in prod with graceful CSR fallback.
7. **Publish exact signatures:** Both Proposal A runs independently requested a first-party `djugular()` Vite plugin, and all 4 runs flagged missing explicit signatures for `Shared`, `@djugular.inertia.Page(...)` field attrs, and test helpers.
