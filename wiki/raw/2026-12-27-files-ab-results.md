# Blind 2x2 A/B evaluation: djugular.storage and djugular.files

Conducted on 2026-12-27 after Josh flagged reusing `bloodbank`'s S3 code directly and asked for a clean shared service abstraction, followed by a blind committee review.

## Setup

Four isolated agents (no access to `docs/files.md`, `docs/bloodbank.md`, `src/djugular/bloodbank/`, or `wiki/`) were asked to implement Camp Redwater evidence uploads (public photo <= 5 MB JPEG/PNG/WebP with no SVG/HTML spoofing, optional private PDF <= 20 MB, CSRF-protected multipart form with cleanup on DB failure, template rendering inline image + 1-hour presigned PDF link, direct-to-bucket presigned PUT for 500 MB MP4/WebM video, and dev/prod/test wiring alongside `bloodbank`) against one of two proposals, then critique security, ergonomics, and Blood fit.

- **Proposal A:** Two-layer split (`djugular.storage.ObjectStore` + `djugular.files.Storage`) with imperative `Request.file()` + `files.save(folder, upload, opts)`.
- **Proposal B:** Single unified `djugular.storage.Store` service + declarative `@derive(djugular.files.Upload)` policies (`receive<P>`, `presign_upload<P>`, `url<P>`).

## Scoreboard

| Model | Proposal A (2-Layer Split) | Proposal B (Unified `Store` + Typed Policy) |
|---|---:|---:|
| Opus (`claude-opus-5-6`) | 24 / 40 *(7 / 4 / 6 / 7)* | 23 / 40 *(7 / 4 / 6 / 6)* |
| Astra (`gpt-6.3-astra`) | 27 / 40 *(8 / 4 / 7 / 8)* | 27 / 40 *(8 / 4 / 7 / 8)* |
| **Average** | **25.5 / 40** | **25.0 / 40** |

Both scored 4/10 on safety because both hit the same seven architectural traps.

## Unanimous findings (4/4)

1. **Share the `djugular.storage` service/protocol, never the ambient trust domain.** Sharing the object-storage implementation between `files` and `bloodbank` is right, but `bloodbank` must never share an ambient media `Store` (`to: .Store` risks putting SQLite backups containing sessions/passwords in a public bucket or giving app upload code delete credentials on backups).
2. **Privacy and routing are lost on bare `str` keys.** Support named stores (`public` + `private`, with fail-closed rejection when a `.Private` policy targets a non-private store), policy-aware URL generation (`url_for<P>`), and `Bucket.public_url` (since an R2 API endpoint is not a public browser URL).
3. **Direct-to-bucket uploads must be a two-step verified flow (`begin_upload` → `finish_upload`).** Raw `presign_put` cannot verify magic bytes or completion. `begin_upload<P>` allocates `pending/<uuid>`, locks `Content-Length` and `Content-Type`, and returns a signed owner-bound ticket; `finish_upload<P>` checks owner/expiry, calls `head` + `get_range` to verify size and magic bytes, and promotes to the final key.
4. **Local dev/test parity with S3 prod.** `Dir` and `Memory` must sign expiring private GET URLs (`/__files/signed/{token}`) and accept local direct PUTs (`PUT /__files/upload/{token}`) using `Settings.secret_key` so dev and tests exercise the same flow as S3/R2.
5. **Validate before writing + scoped transactional cleanup.** Split pure validation (`check<P>`, returning typed `djugular.files.Error` for form errors) from staged writes (`djugular.files.stage()` with `defer s.cleanup()` and `s.commit()`) so a second invalid file or DB failure never leaves orphaned objects.
6. **Fail closed on `Disabled` and `url()`.** `Disabled` must error loudly on writes (never drop files silently), and `url()` must be fallible so a failed private presign can never downgrade to a public URL.
7. **Blood 0.0.21 derive rules + stricter sniffing/serving.** `@derive` attributes don't accept enum lists (use compile-time-checked comma strings/presets on `@derive(djugular.files.Policy)`), check MP4 `ftyp` brands and WebM `DocType`, derive extensions strictly from sniffed MIME (never client filenames), and serve `/media/*` and `/__files/signed/*` with `X-Content-Type-Options: nosniff` and `Content-Disposition: attachment` for non-raster-image types (never SVG/HTML/PDF inline).
