# Source: Josh on static files without mandatory collectstatic (2026-12-27)

Josh pushed back on mimicking Django's mandatory `collectstatic` workflow ("What would make the experience better for users?"), approved automatic startup indexing with optional `collectstatic` export, and approved the Astra + Gemini Neon docs-first council review refinements before building.

- **Whose:** Josh's direction ("What would make the experience better for users?", "I'll take those suggestions", "Yes"). Reviews are Astra's and Gemini Neon's; benchmarks and docs-first design are an agent's.

## What came out of it

- **Built design** summarized in [Views](../parts/views.md#in-the-framework-today) and [morgue](../parts/morgue.md#direction).
- **Updated docs** in [docs/project.md](../../docs/project.md#static-files), [docs/morgue.md](../../docs/morgue.md#change-how-it-looks), [docs/testing.md](../../docs/testing.md#test-the-whole-site), and [docs/inertia.md](../../docs/inertia.md#run-it).

## What Josh decided

- **Drop `collectstatic` as a required deploy step:** with `debug` off, `runserver` indexes `static_dirs` and built-in admin assets directly on startup, hashes filenames, rewrites CSS `url(...)`/`@import "..."`, and serves pre-compressed gzip/zstd text assets from memory and large/binary files from disk. `collectstatic [--clear] [--dry-run]` stays as an optional export command for nginx, Caddy, or a bucket.
- **Missing static files:** fail loudly with an error page when `debug` is on; render the unhashed URL and log once to stderr when `debug` is off so a typo never 500s a live page.
- **No extra line in `main`:** keep static indexing inside `djugular.Config` (using `std.sys.Fs` and `std.sys.Stdio` already provided by `djugular.Host`).
- **Admin assets always work:** built-in `admin/admin.css` and `admin/admin.js` are indexed automatically (overridable via `static_dirs`); drop the separate `<admin>/static/{file}` endpoint.
- **Allowlist serving only:** serve only indexed files; return a plain `404` for unknown hashes and missing paths under `static_url` (never fake old hashes with new bytes, and never fall through to catch-all views or `404.html`); return `405` (`Allow: GET, HEAD`) for non-GET/HEAD and `406` when `Accept-Encoding` refuses every available representation.
- **CSS dependencies:** warn on stderr and leave missing relative CSS targets unrewritten; fail startup and `collectstatic` on CSS cycles.
