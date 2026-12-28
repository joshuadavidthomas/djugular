# Source: Josh on feature flags (`tourniquet`) (2026-12-28)

- **Whose:** Josh's, picking feature flags (`tourniquet`) next and approving the synthesized design after a blind 2x2 A/B test (`claude-opus-5-6` and `gpt-6.3-astra`).

## What Josh decided

- Build `djugular.tourniquet` next, combining Proposal A's unit-enum derive (`@derive(djugular.tourniquet.Flags)`) with Proposal B's unified evaluation `Context` and `Decision`, plus all unanimous safety and Blood 0.0.21 fixes from the blind committee. [tourniquet](../parts/tourniquet.md)

## Blind 2x2 A/B test summary

Both models tied Proposal A (Typed Enum-First) and Proposal B (Per-Flag Structs + Multivariate + Explicit `Context`) at **26.0 / 40** (Opus: 24 vs 24; Astra: 28 vs 28), while Opus's Blood 0.0.21 probes and both models' operational audits caught six concrete traps fixed in the shipped design:

1. Blood 0.0.21 rejects generic `layer On<F: Flags>(...)`, generic service operations, and unannotated `ValueFlag<T>` inference; fixed with a non-generic string-keyed `Switches` service and a plain `RuleSet` builder whose methods are generic over `F: Flags`.
2. Defaulting `Host` to `AllOff` or `DefaultsOnly` hid forgotten production wiring in `main`; fixed with fail-closed `Disabled` and a loud `djugular.tourniquet.check()` startup error whenever `tourniquet.app(...)` is installed without `Database`/`DatabaseWith`.
3. Creating a blank DB row (`sync` or `staff`) previously canceled `default_on: true`; fixed by storing explicit `mode` (`default` | `on` | `off` | `targeted`) separately from `killed: bool`.
4. Hashing percentage buckets with `Settings.secret_key` reshuffled rollouts on key rotation; fixed with a dedicated per-flag `salt` and SHA-256 `0..10000` monotonic bucketing.
5. Returning off flags in `exposed` leaked unreleased feature names and risked truthy-`"false"` template bugs; fixed with active-only `active_exposed<F>() -> Vec<str>`.
6. Simple on/off test layers couldn't test targeting or percentage monotonicity; fixed with an in-memory `Rules(rules()...)` layer running the exact same production evaluator.
