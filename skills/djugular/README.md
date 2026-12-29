# djugular Agent Skill (Maintainer Notes)

Provenance and design notes for `skills/djugular/SKILL.md`. Agents don't load this file unless they open it.

## Sources

| Source | Trust | Contribution |
|--------|-------|--------------|
| `docs/*.md` and `README.md` (219 examples on 31 pages, compiled by `tools/doctest/check.blood`) | Primary | Public API, signatures, wiring, CLI commands and settings |
| `src/djugular*/` (30 packages) and `examples/camp/` | Primary | Bundle contents, the Serve derive's bundle expansion (`in_bundle` in `src/djugular/project.blood`), `manage()` signatures, CLI flags |
| `wiki/blood.md` | Primary | Blood 0.0.21 traps: `UseUninit` after `blood check`, `tests.blood` skipped by `blood run`, closures in `if` headers, misleading unprovided-service errors |
| Blind A/B agent evaluations on Blood 0.0.21 (`files`, `tourniquet`, `specimens`, `social`, `2fa`, `auth`, `ribosome`, `deploy`) | Empirical | Pure traits rejecting `needs`, `moved_read_param`, `ambiguous_provider` beside `djugular.Host`, no `default` layers in tests, enum inference in generic calls, `sql.sqlite.Open` ordering |

## Design Decisions

- **One router skill** with six one-level-deep references. Discovery costs about 150 tokens, activation about 1.7k, and a reference loads only for the subsystem at hand.
- **`references/packages.md` is the wiring source of truth.** Each package's `Dep`, `app()`, layers, `manage()` and `needs` live in its row there; other references describe usage and link back instead of repeating the wiring.
- **The Serve `needs` trap sits in `SKILL.md`,** with a full `visitors` example, because it costs agents the most turns.
- **Machine-readable CLI first:** `inspect --json` and `check --json` before reading files.
- **Memory rule up front in Verify:** one `blood test <package>` at a time on 16 GB machines; never bare `blood test` at the workspace root.

## Known Docs Drift

- `docs/project.md` lists `dumpdata`, `loaddata` and `flush`, but `djugular.manage()` doesn't run them at `610521c`. The skill leaves them out.

## Activation Test Plan

Should trigger:

1. "Add a new hemorm model and migration in this djugular app"
2. "Why am I getting `ambiguous_provider` when wiring `djugular.Host` in a test?"
3. "The compiler says `djugular.auth.Config` isn't provided in my `visitors` function"
4. "Add a REST endpoint with `djugular.intake.Schema` and regenerate the TypeScript client"
5. "Add GitHub login with `djugular.auth.social` and passkeys with `djugular.auth.mfa`"
6. "Configure `bloodbank` backups and `deploy init fly`"
7. "Add a background job with `drip` and a feature flag with `tourniquet`"
8. "Write a query budget test with `djugular.vitals.Profiler` and `specimens`"

Should not trigger:

1. "Write a Python Django view" (Python Django, not Blood)
2. "Configure GitHub Actions for a Node.js repo"
3. "Edit a PostgreSQL query in a Go service"

## Validation

```sh
~/.agents/skills/skill-authoring/scripts/validate.sh skills/djugular
```
