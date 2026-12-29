# djugular Agent Skill (Maintainer Notes)

Maintainer context and provenance for `skills/djugular/SKILL.md`. This file is not loaded into runtime agent context unless explicitly read.

## Sources

| Source | Trust | Contribution |
|--------|-------|--------------|
| `docs/*.md` (29 pages, 208 compiled examples verified by `tools/doctest/check.blood`) | Primary | Canonical public API, signatures, CLI commands, and settings |
| `src/djugular/*.blood` & `examples/camp/*.blood` | Primary | Verified wiring patterns, `Configuration`, `inspect`, `check`, and `--json` flags |
| 20+ blind A/B agent evaluations on Blood 0.0.21 (`files`, `tourniquet`, `specimens`, `social`, `2fa`, `auth-pack1`, `auth-pack2`, `ribosome`, `deploy`) | Empirical | Real failure modes: pure traits rejecting `needs`, `moved_read_param` on borrowed `str`, `ambiguous_provider` alongside `djugular.Host`, `default` layers absent in `test` blocks, enum variant inference on generics, and `sql.sqlite.Open` ordering |

## Design Decisions

- **Single router skill (`skills/djugular/`)** with 5 focused, one-level-deep reference files under `references/` so agents pay ~100 tokens for discovery, ~1.5k tokens on activation, and load domain references only when touching that subsystem.
- **Empirical traps first:** the 10 most expensive compiler and runtime pitfalls observed in blind evaluations appear in the first 50 lines of `SKILL.md`.
- **Machine-readable CLI first:** directs agents to `blood run -- inspect --json` and `blood run -- check --json` before manual file searching.

## Activation Test Plan

Should trigger:
1. "Add a new hemorm model and migration in this djugular app"
2. "Why am I getting `ambiguous_provider` when wiring `djugular.Host` in a test?"
3. "Add a REST endpoint with `djugular.intake.Schema` and regenerate the TypeScript client"
4. "Set up passkey login and 2FA with `djugular.auth.Configured`"
5. "Configure `bloodbank` backups and `deploy init fly`"
6. "Add a background job with `drip` and a feature flag with `tourniquet`"
7. "Fix `moved_read_param` in my `djugular.Views` layer"
8. "Write a query budget test with `djugular.vitals.Profiler` and `specimens`"

Should NOT trigger:
1. "Write a Python Django view" (Python Django, not Blood/djugular)
2. "Configure GitHub Actions for a Node.js repo"
3. "Edit a PostgreSQL query in a Go service"

## Validation

Validate structure with:

```sh
~/.agents/skills/skill-authoring/scripts/validate.sh skills/djugular
```
