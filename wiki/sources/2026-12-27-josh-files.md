# Josh on uploaded files and object storage

From Josh's feedback and decisions on 2026-12-27/28 to abstract S3/object storage into a shareable service (rather than coupling `files` into `bloodbank`), run a [blind 2x2 A/B test](../raw/2026-12-27-files-ab-results.md), and build the synthesized design.

## What Josh decided

- Do not reach into `djugular.bloodbank` internals for S3: extract a clean, shareable object-storage service (`djugular.storage`) that both `djugular.bloodbank` and `djugular.files` build on cleanly.
- Send the two-layer split vs unified-store + typed-policy shapes to the blind 2x2 committee to expose edge cases and security traps.
- Adopt the synthesized design combining shared `djugular.storage` (with isolated backup destinations in `bloodbank`) + declarative `@derive(djugular.files.Policy)` upload policies + all seven unanimous fixes from the blind review, update [docs/files.md](../../docs/files.md) and [docs/bloodbank.md](../../docs/bloodbank.md) first, and build `src/djugular/storage/` and `src/djugular/files/`.

## Pages updated

- [Uploaded files and storage](../parts/files.md)
- [Parts](README.md)
- [Packages](../packages.md)
- [Roadmap](../roadmap.md)
- [Open questions](../open-questions.md)
