# Josh on vitals (debug toolbar and profiler)

From Josh's decision on 2026-12-27 and the [blind 2x2 A/B test](../raw/2026-12-27-vitals-ab-results.md).

## What Josh decided

- Build **`vitals`** next after `drip`, running a blind 2x2 A/B test first.
- Adopt the synthesized winner: Proposal B's unified `Profile` + budget assertions paired with Proposal A's one-line `djugular.vitals.Monitor(.{ ... })` setup and all unanimous fixes from the blind runs, update [docs/vitals.md](../../docs/vitals.md) first, and build `src/djugular/vitals/`.

## Pages updated

- [vitals](../parts/vitals.md)
- [Roadmap](../roadmap.md)
- [Open questions](../open-questions.md)
