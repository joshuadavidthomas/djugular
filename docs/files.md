# Uploaded files and storage

> [!NOTE]
> Everything on this page is built: the shared `djugular.storage` object-storage service (`ObjectStore`, `Bucket`, `Local`, `S3`, `Memory`, `Disabled`), byte-safe `multipart/form-data` parsing, `@derive(djugular.files.Policy)` policies, magic-byte sniffing, staged transactional uploads, two-step verified direct-to-bucket uploads (`begin_upload` → `finish_upload`), named public/private stores, HMAC-signed local dev URLs, safe `/media/` serving, `file_url(...)` in templates, and `morgue` file upload inputs.

Handle browser uploads and cloud object storage safely — with magic-byte verification, collision-free keys, transactional cleanup, signed private URLs, and a shared `djugular.storage` protocol layer that also backs [bloodbank](bloodbank.md) backups without sharing credentials or buckets.

## Upload policies (`@derive(djugular.files.Policy)`)

Declare each kind of upload as a struct with `@derive(djugular.files.Policy)`. Folder prefix, byte limit, allowed magic-byte types, visibility, naming, and store name live in one place and are validated at compile time:

```blood
@derive(djugular.files.Policy)
@djugular.files.Policy(
    folder: "evidence/photos/"
    max_bytes: 5000000
    allow: "image/jpeg,image/png,image/webp"
    visibility: .Public
    naming: .Uuid
    store: "public"
)
pub struct EvidencePhoto {}

@derive(djugular.files.Policy)
@djugular.files.Policy(
    folder: "evidence/reports/"
    max_bytes: 20000000
    allow: "application/pdf"
    visibility: .Private
    naming: .Uuid
    store: "private"
)
pub struct EvidenceReport {}
```

- `allow` accepts comma-separated MIME types (`image/jpeg`, `image/png`, `image/webp`, `image/gif`, `image/avif`, `application/pdf`, `video/mp4`, `video/webm`, `application/zip`, `text/plain`) or presets (`"images"`, `"pdf"`, `"videos"`). Leaving `allow` empty is a compile error.
- **Magic-byte verification:** djugular sniffs the file's real bytes (including MP4 `ftyp` brands and WebM `DocType`) and derives the saved extension from the detected type. Browser `name` and `client_content_type` are never trusted, and SVG/HTML uploads are rejected by default.
- **`naming`:** `.Uuid` (default, server-generated `<uuid>.<ext>`) or `.SlugWithRandom` (sanitized stem + random suffix). Uploads never overwrite an existing object (`put_if_absent`).

## Receive and stage form uploads

A form that sends files needs `enctype="multipart/form-data"`. CSRF tokens and regular text fields (`djugular.Request.post()`) work alongside file parts automatically:

```html
<form method="post" enctype="multipart/form-data">
  {{ csrf_input }}
  <input type="file" name="photo" required>
  <input type="file" name="report_pdf">
  <button>Upload</button>
</form>
```

Validate every uploaded file **before** writing anything, then write inside a `djugular.files.stage()` so a failed database insert automatically cleans up any newly stored objects:

```blood
@derive(hemorm.Model)
pub struct Evidence {
    id: i64 = 0
    @hemorm.Model(kind: .Image) photo: str = ""
    @hemorm.Model(kind: .File) report_pdf: str = ""
}

fn add_evidence() -> Evidence needs { djugular.Web } fails { djugular.Error, djugular.files.Error, hemorm.Error } {
    // 1. Validate all files in memory first (no storage writes yet).
    let checked_photo = djugular.files.check<EvidencePhoto>("photo")?
    let checked_pdf = djugular.files.check_opt<EvidenceReport>("report_pdf")?

    // 2. Stage writes; if DB creation fails, defer deletes every newly written key.
    let s = djugular.files.stage()
    defer s.cleanup()
    let saved_photo = s.save(checked_photo)?
    let saved_pdf = match checked_pdf {
        .Some(p) => s.save(p)?.key
        .None => ""
    }

    let row = Evidence.create(Evidence { photo: saved_photo.key, report_pdf: saved_pdf })?
    s.commit()
    row
}
```

For a single-file view, `let saved = djugular.files.receive<EvidencePhoto>("photo")?` validates and writes in one call. For one-off untyped uploads, `djugular.Request.file("photo")` and `djugular.files.save("evidence/", upload, .{ max_bytes: 5_000_000, allow: "images" })?` are also available.

Upload validation errors use typed `djugular.files.Error` (`Missing`, `TooLarge`, `WrongType`, `InvalidTicket`, `InvalidKey`, `Unavailable`) so views can turn size/type mistakes into form field errors instead of 500s.

With `kind: .Image` or `.File` on a `str` model field, [morgue](morgue.md) automatically switches the admin form to `enctype="multipart/form-data"` and renders a file upload input.

## URLs and private downloads

Resolve a key using its policy so public files get direct URLs and private files get short-lived signed URLs (1 hour by default) — failing closed if signing is misconfigured:

```blood
fn links(e: Evidence) -> (str, str) needs { djugular.Web } fails { djugular.Error } {
    let img = djugular.files.url_for<EvidencePhoto>(e.photo)?
    let pdf = djugular.files.url_for<EvidenceReport>(e.report_pdf, 3600)?
    (img, pdf)
}
```

In templates, use `file_url`:

```html
<img src="{{ file_url(evidence.photo, store="public") }}" alt="Evidence">
{% if evidence.report_pdf %}
  <a href="{{ file_url(evidence.report_pdf, store="private", private=true) }}">Download report (PDF)</a>
{% endif %}
```

Both `S3` (SigV4 query signing) and `Dir` / `Memory` (HMAC-SHA256 signed `/__files/signed/...` URLs using `Settings.secret_key`) enforce expiring private links, so local development and tests match production.

## Direct-to-bucket uploads (`begin_upload` → `finish_upload`)

For large files (like video) that shouldn't buffer through your app server, use the two-step verified upload flow. It uses the same `@derive(djugular.files.Policy)` policy:

```blood
@derive(djugular.files.Policy)
@djugular.files.Policy(
    folder: "evidence/videos/"
    max_bytes: 500000000
    allow: "videos"
    visibility: .Private
    naming: .Uuid
    store: "private"
)
pub struct EvidenceVideo {}

fn start_video_upload(user_id: i64, filename: str, size: u64, content_type: str) -> djugular.files.DirectUpload needs { djugular.Web } fails { djugular.Error, djugular.files.Error } {
    djugular.files.begin_upload<EvidenceVideo>(filename, size, content_type, "$user_id", 900)?
}

fn complete_video_upload(user_id: i64, ticket: str) -> djugular.files.Stored<EvidenceVideo> needs { djugular.Web } fails { djugular.Error, djugular.files.Error } {
    djugular.files.finish_upload<EvidenceVideo>(ticket, "$user_id")?
}
```

1. `begin_upload<P>` checks `size <= max_bytes` and `content_type` in `allow`, allocates a `pending/<uuid>` key, and returns `{ upload_url, method: "PUT", headers, ticket }` (SigV4 presigned PUT on S3/R2, or signed `PUT /__files/upload/<token>` on `Dir` and `Memory`).
2. The browser `PUT`s the bytes straight to `upload_url`.
3. `finish_upload<P>` verifies the HMAC ticket, expiry, policy name, and owner, then inspects the uploaded object (`head` + first 4 KB `get_range` magic-byte check) before atomically promoting it from `pending/` to its final key and deleting the pending object.

## Configure stores

For a single store, provide one of:

| Provide | Kept in |
|---|---|
| `djugular.files.Dir("media")` | Local folder (`/media/` served safely in `debug` mode; signed private URLs via `/__files/signed/...`) |
| `djugular.files.S3(bucket)` | Amazon S3, Cloudflare R2, MinIO, Tigris, Backblaze B2, or any S3-compatible store |
| `djugular.files.Memory` | In-memory store for [tests](testing.md) |
| `djugular.files.FromStore(.{})` | Wraps an ambient `djugular.storage.ObjectStore` layer |

For apps that separate public media from private documents, provide named stores with `djugular.files.Stores`:

```blood
fn public_bucket(env_key: str, env_secret: djugular.Secret) -> djugular.storage.Bucket {
    djugular.storage.Bucket {
        name: "redwater-public"
        location: "auto"
        key: env_key.clone()
        secret_key: .Some(env_secret.clone())
        endpoint: "https://acct.r2.cloudflarestorage.com"
        public_url: "https://media.campredwater.example"
        private: false
    }
}

fn private_bucket(env_key: str, env_secret: djugular.Secret) -> djugular.storage.Bucket {
    djugular.storage.Bucket {
        name: "redwater-private"
        location: "auto"
        key: env_key.clone()
        secret_key: .Some(env_secret.clone())
        endpoint: "https://acct.r2.cloudflarestorage.com"
        private: true
    }
}

fn wire_prod(k: str, s: djugular.Secret) -> Vec<(str, djugular.files.StoreConfig)> {
    [
        ("public", .S3(public_bucket(k.clone(), s.clone())))
        ("private", .S3(private_bucket(k, s)))
    ]
}
```

- Attempting to write a `visibility: .Private` policy to a store whose bucket has `private: false` fails closed with an error.
- Attempting to write when `djugular.files.Disabled` (the default on `Host`) is active fails loudly instead of silently dropping files.
- Serving `/media/*` in `debug` mode and `/__files/signed/*` always sets `X-Content-Type-Options: nosniff` and forces `Content-Disposition: attachment` on anything outside safe raster images (`jpeg`, `png`, `webp`, `gif`, `avif`) so uploaded HTML/SVG/PDF files never execute inline on your origin.

## Shared `djugular.storage` service

Under the hood, both `djugular.files` and [bloodbank](bloodbank.md) share the vendor-neutral `djugular.storage` package (`ObjectStore`, `Bucket`, `Local`, `S3`, `Memory`, `Disabled`, SigV4 header & query signing, range reads, conditional `If-None-Match` puts, prefix listing, and S3 multipart uploads).

By design, `bloodbank` always takes its own isolated `djugular.storage.Bucket` or folder rather than sharing your app's ambient media store — so SQLite backups never land in a public bucket and app upload code never holds credentials that can touch backups.
