# Uploaded files and storage

Handle browser uploads and object storage without trusting the browser's filename or content type. Policies check magic bytes, generate collision-free keys, roll back writes if the database fails, sign private URLs, and share `djugular.storage` with [bloodbank](bloodbank.md) without sharing buckets or credentials.

## Set it up

`djugular.files` is a package of its own, next to `djugular`. Add `Dep { name: "djugular.files", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` to `deps` in your site's `package.blood`, and `Dep { name: "djugular.storage", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` too if you name a [`djugular.storage.Bucket`](#configure-stores) yourself.

Provide a [store](#configure-stores) in `main`. After it, provide `djugular.files.Serve`, which answers `/media/...` (with `debug` on), signed private downloads at `/__files/signed/...` and direct uploads at `PUT /__files/upload/...` before CSRF and your views, and `djugular.files.Links` after your templates, which gives them [`file_url`](#urls-and-private-downloads). `djugular.Web` doesn't include the store, so a view that saves or links files lists `djugular.files.Storage` in `needs`, and so does the function with `@derive(djugular.Serve)`:

```blood
@derive(djugular.Serve)
fn visitors(mut req: http.Request) -> http.Response needs { djugular.Web, djugular.files.Storage } {
    provide { Urls, Site.Http.App } { http.App.handle(mut req) }
}

pub fn main() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        tls.Unaudited
        djugular.Config(settings())
        djugular.Workers
        sql.sqlite.Open("camp.db", readers: 4)
        djugular.hemorm.Sql
        djugular.templatelet.Dir("templates")
        djugular.files.Dir("media")
        djugular.files.Serve
        djugular.files.Links
        visitors.Server
    } {
        djugular.manage()?
    }
}
```

Reading what was sent doesn't need the package. `djugular.Request.file("photo")` and `djugular.Request.files("photo")` give `djugular.Upload`s, which come with `djugular` itself, so a multipart form's text fields and CSRF token work either way.

## Upload policies

Declare each kind of upload as a struct with `@derive(djugular.files.Policy)`. Folder prefix, byte limit, allowed types, visibility, naming, and store live in one place and are checked at compile time:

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

`allow` takes comma-separated MIME types (`image/jpeg`, `image/png`, `image/webp`, `image/gif`, `image/avif`, `application/pdf`, `video/mp4`, `video/webm`, `application/zip`, `text/plain`) or presets (`"images"`, `"pdf"`, `"videos"`). Leaving `allow` empty is a compile error.

djugular sniffs the file's real bytes (including MP4 `ftyp` brands and WebM `DocType`) and picks the saved extension from the detected type. The browser's `name` and `client_content_type` are ignored, and SVG and HTML uploads are rejected by default. `naming` is `.Uuid` (default, `<uuid>.<ext>`) or `.SlugWithRandom` (sanitized stem plus a random suffix), and writes use `put_if_absent` so an upload never overwrites an existing object.

## Receive and stage form uploads

A form that sends files needs `enctype="multipart/form-data"`. CSRF tokens and regular text fields (`djugular.Request.post()`) work alongside file parts:

```html
<form method="post" enctype="multipart/form-data">
  {{ csrf_input }}
  <input type="file" name="photo" required>
  <input type="file" name="report_pdf">
  <button>Upload</button>
</form>
```

Validate every uploaded file before writing anything, then write inside a `djugular.files.stage()` so a failed database insert deletes any newly stored objects:

```blood
@derive(djugular.hemorm.Model)
pub struct Evidence {
    id: i64 = 0
    @djugular.hemorm.Model(kind: .Image) photo: str = ""
    @djugular.hemorm.Model(kind: .File) report_pdf: str = ""
}

fn add_evidence() -> Evidence needs { djugular.Web, djugular.files.Storage } fails { djugular.Error, djugular.files.Error, djugular.hemorm.Error } {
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

For a single file, `let saved = djugular.files.receive<EvidencePhoto>("photo")?` checks and saves in one call. For one-off untyped uploads, `djugular.Request.file("photo")` and `djugular.files.save("evidence/", upload, .{ max_bytes: 5_000_000, allow: "images" })?` work without a policy struct.

Validation errors return `djugular.files.Error` (`Missing`, `TooLarge`, `WrongType`, `InvalidTicket`, `InvalidKey`, `Unavailable`), so views can turn size and type mistakes into form errors instead of 500s.

When a `str` model field has `kind: .Image` or `.File`, [morgue](morgue.md) switches the admin form to `enctype="multipart/form-data"`, renders a file input, and saves an uploaded file with `djugular.files.save` into the `"default"` store, keeping the old key when no new file is sent. That's why `djugular.morgue.AdminViews` needs `djugular.files.Storage`.

## URLs and private downloads

Resolve a key through its policy so public files get direct URLs and private files get short-lived signed URLs (one hour by default). If signing is misconfigured, the call fails instead of exposing an unsigned link:

```blood
fn links(e: Evidence) -> (str, str) needs { djugular.Web, djugular.files.Storage } fails { djugular.Error } {
    let img = djugular.files.url_for<EvidencePhoto>(e.photo)?
    let pdf = djugular.files.url_for<EvidenceReport>(e.report_pdf, 3600)?
    (img, pdf)
}
```

With `djugular.files.Links` provided after your templates, they use `file_url`:

```html
<img src="{{ file_url(evidence.photo, store="public") }}" alt="Evidence">
{% if evidence.report_pdf %}
  <a href="{{ file_url(evidence.report_pdf, store="private", private=true) }}">Download report (PDF)</a>
{% endif %}
```

Both `S3` (SigV4 query signing) and `Dir` / `Memory` (HMAC-SHA256 signed `/__files/signed/...` URLs using `Settings.secret_key`) enforce expiring private links (`djugular.files.Serve` answers the local ones), so local development and tests match production.

## Upload straight to the bucket

A large file, such as a video, doesn't have to pass through your site. `begin_upload` gives the browser somewhere to send it, and `finish_upload` checks it against the same policy afterwards:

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

fn start_video_upload(user_id: i64, filename: str, size: u64, content_type: str) -> djugular.files.DirectUpload needs { djugular.Web, djugular.files.Storage } fails { djugular.Error, djugular.files.Error } {
    djugular.files.begin_upload<EvidenceVideo>(filename, size, content_type, "$user_id", 900)?
}

fn complete_video_upload(user_id: i64, ticket: str) -> djugular.files.Stored<EvidenceVideo> needs { djugular.Web, djugular.files.Storage } fails { djugular.Error, djugular.files.Error } {
    djugular.files.finish_upload<EvidenceVideo>(ticket, "$user_id")?
}
```

1. `begin_upload<P>` checks `size <= max_bytes` and `content_type` against `allow`, allocates a `pending/<uuid>` key, and returns `{ upload_url, method: "PUT", headers, ticket }` (a SigV4 presigned PUT on S3/R2, or a signed `PUT /__files/upload/<token>` on `Dir` and `Memory`).
2. The browser `PUT`s the bytes straight to `upload_url`.
3. `finish_upload<P>` verifies the HMAC ticket, expiry, policy name, and owner, inspects the uploaded object (`head` plus a 4 KB `get_range` magic-byte check), promotes it from `pending/` to its final key with the detected `Content-Type`, and deletes the pending copy.

The browser can `PUT` again until the ticket expires, so `finish_upload` checks the object hasn't changed since it was inspected: it compares `head` before and after the check, copies on S3 only while the ETag still matches (`x-amz-copy-source-if-match`), and compares the promoted copy with what it inspected. A changed object fails with `Error.InvalidTicket` and nothing is promoted. A missing object is `Error.Missing` (`400`); a store that can't be reached, while checking or while promoting, is `Error.Unavailable` (`503`), and the pending object is kept for another try. Only a rejected file (too large, wrong type, or changed) or a finished promotion deletes it.

## Configure stores

For a single store, provide one of:

| Provide | Kept in |
|---|---|
| `djugular.files.Dir("media")` | Local folder (public files linked and, in `debug` mode, served under `Settings.media_url`; signed private URLs at `/__files/signed/...`) |
| `djugular.files.S3(bucket)` | Amazon S3, Cloudflare R2, MinIO, Tigris, Backblaze B2, or any S3-compatible store |
| `djugular.files.Memory` | In-memory store for [tests](testing.md) |
| `djugular.files.FromStore(.{})` | Wraps an ambient `djugular.storage.ObjectStore` layer |

To separate public media from private documents, provide named stores with `djugular.files.Stores`:

```blood
fn public_bucket(env_key: str, env_secret: djugular.env.Secret) -> djugular.storage.Bucket {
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

fn private_bucket(env_key: str, env_secret: djugular.env.Secret) -> djugular.storage.Bucket {
    djugular.storage.Bucket {
        name: "redwater-private"
        location: "auto"
        key: env_key.clone()
        secret_key: .Some(env_secret.clone())
        endpoint: "https://acct.r2.cloudflarestorage.com"
        private: true
    }
}

fn wire_prod(k: str, s: djugular.env.Secret) -> Vec<(str, djugular.files.StoreConfig)> {
    [
        ("public", .S3(public_bucket(k.clone(), s.clone())))
        ("private", .S3(private_bucket(k, s)))
    ]
}
```

Local and in-memory stores link public files under `Settings.media_url` (`/media/` unless you set it), so with `media_url: "/uploads/"` a file is at `/uploads/...`. A `.Dir { url_prefix: "/evidence/" }` store (or `DirWith(dir, .{ url_prefix })`) uses its own prefix instead. Public URLs percent-encode each part of the key, so `camp photos/bear #1.png` is served at `/media/camp%20photos/bear%20%231.png`. A `HEAD` request gets the same headers as `GET` (`Content-Type`, `Content-Disposition`, `Cache-Control`, `X-Content-Type-Options`), without the body.

Uploads are read with RFC 7578's rules. A quoted `filename="a;b.png"` keeps its `;`, a part with only `filename*=UTF-8''...` (RFC 5987) is still a file, and only a whole delimiter line ends a part, so file bytes that happen to start like the boundary are kept. A body without its closing `--boundary--` is refused rather than saved half-finished, and so is one with anything but spaces, tabs, and a line break after it (`--abc--other`).

Writing a `visibility: .Private` policy to a bucket with `private: false` fails with an error, and writing while `djugular.files.Disabled` (for a site that keeps no files) is provided fails instead of silently dropping files. Public files `Serve` answers under `media_url` (in `debug` mode) and at `/__files/signed/*` always set `X-Content-Type-Options: nosniff` and force `Content-Disposition: attachment` on anything outside safe raster images (`jpeg`, `png`, `webp`, `gif`, `avif`), so uploaded HTML, SVG, or PDF files never run inline on your origin.

## `djugular.storage`

`djugular.storage` is a package of its own, which both `djugular.files` and [bloodbank](bloodbank.md) are built on (`ObjectStore`, `Bucket`, `Local`, `S3`, `Memory`, `Disabled`, SigV4 header and query signing, range reads, conditional `If-None-Match` puts, prefix listing, and S3 multipart uploads).

A conditional write never quietly turns into an overwrite. `Local` publishes it with a hard link, which the operating system refuses if the file exists, so its folder has to be on a disk with hard links. An S3-compatible server that answers `501 Not Implemented` to `If-None-Match: *` fails with `Error.Misconfigured` instead of being asked again without it. S3 can answer `CopyObject` and `CompleteMultipartUpload` with `200 OK` and an `<Error>` in the body, so those count only when the body says they finished. `djugular.storage.s3_copy_with` adds `x-amz-copy-source-if-match` and a new `Content-Type`.

`Local` keeps unfinished multipart uploads in `.djugular-multipart/<upload id>/`, which `list` skips and keys can't start with, so starting or aborting an upload never touches another object.

`bloodbank` always takes its own `djugular.storage.Bucket` or folder instead of sharing the app's media store, so SQLite backups never land in a public bucket and upload code never holds backup credentials.
