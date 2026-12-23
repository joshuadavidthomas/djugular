# Uploaded files

> [!WARNING]
> This describes uploads as they should be. None of it is built yet.

A form that sends files needs `enctype`:

```html
<form method="post" enctype="multipart/form-data">
  {% csrf_token %}
  <input type="file" name="photo">
  <button>Upload</button>
</form>
```

Take the file from the request, save it, and keep the name it was saved under:

```blood
fn add_photo(evidence: Evidence) needs { djugular.Web, djugular.files.Storage } fails { djugular.Error, hemorm.Error } {
    let upload = djugular.Request.file("photo") ?? fail djugular.Error.BadRequest
    if upload.size > 5_000_000 { fail djugular.Error.BadRequest }

    let saved = djugular.files.save("evidence/", upload)?
    let _ = Evidence.objects().filter { e => e.id.eq(evidence.id) }.update { e => [e.photo.set(saved)] }?
}
```

In the model, a file is text:

```blood
@derive(hemorm.Model)
pub struct Evidence {
    id: i64 = 0
    @hemorm.Model(kind: .Image) photo: str = ""
}
```

With `kind: .Image` or `.File`, the admin shows an upload button. In a template, `{{ evidence.photo.url }}` is its address.

`save` never overwrites. If `blurry.jpg` is taken, the new one gets another name.

> [!CAUTION]
> `upload.name` and `upload.content_type` are whatever the visitor's browser said. Don't trust either.

## Say where to keep them

| Provide | Kept in |
|---|---|
| `djugular.files.Dir("media")` | A folder |
| `djugular.files.S3(..)` | Amazon S3, or anything that speaks it, such as Cloudflare R2 |
| `djugular.files.Memory` | Nowhere, for [tests](testing.md) |

With `debug` on, djugular serves the folder at `/media/`. For your real site, have your web server do it, ideally from another domain.

## Keep them in the cloud

```blood
fn evidence_room() -> djugular.files.Bucket needs { djugular.Host } fails { djugular.Error } {
    djugular.files.Bucket {
        name: "redwater-evidence"
        location: "us-east-1"
        key: djugular.env("S3_KEY")?
        secret: djugular.env("S3_SECRET")?
        private: true
    }
}
```

Provide `djugular.files.S3(evidence_room()?)` in place of `Dir`. For a service other than Amazon's, set `endpoint` as well.

With `private: true`, `{{ evidence.photo.url }}` is a link that works for an hour, and nobody can open a file without one. Otherwise anybody with the address can.
