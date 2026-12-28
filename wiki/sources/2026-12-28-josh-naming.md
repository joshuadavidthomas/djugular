# Source: Josh settles the naming roster (2026-12-28)

- **Whose:** Josh's, following an outside review of the README and naming audit across built, planned, and future modules.

## What Josh decided

- **Keep existing themed names:** `hemorm`, `templatelet`, `bloodline`, `bloodbank`, `intake`, `morgue`, `drip`, `vitals`, and `specimens`.
- **`bloodbank` restore command → `transfusion`** (keeping `restore` as a quiet alias). [bloodbank](../parts/bloodbank.md)
- **Real-time & streaming (SSE, NDJSON, WebSockets) → `pulse`** (`djugular.pulse`, [docs/pulse.md](../../docs/pulse.md)), split out of `djugular.api`. [APIs](../parts/api.md)
- **Error reporting (`Reports`) → `Coroner`** (`djugular.Coroner`, pairing with the `autopsy` debug page). [Mail](../parts/mail.md)
- **Email & outbound delivery (`mail`) → `capillary`** (`djugular.capillary`, [docs/capillary.md](../../docs/capillary.md)). [Mail](../parts/mail.md)
- **Feature flags (`flags`) → `tourniquet`** (`djugular.tourniquet`, [docs/tourniquet.md](../../docs/tourniquet.md)). [Packages](../packages.md)
- **Translation (`i18n`) → `ribosome`** (`djugular.ribosome`, [docs/ribosome.md](../../docs/ribosome.md)). [What djugular is](../what-djugular-is.md)
- **Clarify `vitals`** in [docs/vitals.md](../../docs/vitals.md) so readers know it is server-side debugging and profiling, not browser Core Web Vitals. [vitals](../parts/vitals.md)
- **Keep plain on purpose:** `views`, `middleware`, `api` (REST/OpenAPI/TS), `auth` and `env` (security stays plain), `inertia` and `vite` (external protocol/tool names), `cache`, `storage`, `files`, and `feeds`.
- **Reserved for future packages:** `bloodhound` (full-text search), `corpus` (CMS), and `forensics` (row history / audit log). [Packages](../packages.md)
