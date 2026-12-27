# Josh on Inertia and hybrid Vite integration

From [Josh's remarks](../raw/2026-12-27-josh-inertia-vite.md) and the [blind 2x2 A/B test](../raw/2026-12-27-inertia-ab-results.md).

## What Josh decided

- Build **Inertia + Vite** next, integrating Vite so users don't have to babysit two separate build chains.
- **Hybrid model:** managed single-command Vite + same-origin proxy by default in development (`blood run -- runserver`), with an explicit opt-out (`.External { url }`) for people who prefer running Vite separately.
- Run a blind 2x2 A/B test on the ergonomics first, then build the synthesized winner (Proposal B + the 6 fixes surfaced by the blind runs) in two passes.

## Pages updated

- [Inertia](../parts/inertia.md)
- [Roadmap](../roadmap.md)
