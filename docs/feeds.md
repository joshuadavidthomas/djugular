# Feeds and sitemaps

Parents want to know what happened at camp without visiting the site, and search engines want to know which pages there are. `djugular.feeds` turns plain Blood structs into RSS 2.0, Atom 1.0, JSON Feed 1.1, XML sitemaps and `robots.txt`. None of it needs a service of its own, and each answer gets its `Content-Type`, `ETag` and `Last-Modified` headers.

`djugular.feeds` is a package of its own, next to `djugular`. Add `Dep { name: "djugular.feeds", caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio, .Tty] }` to `deps` in your site's `package.blood`.

## Feeds

Build a `djugular.feeds.Feed` once and serve it as RSS, Atom, or JSON Feed:

```blood
fn latest_rss() -> http.Response needs { djugular.Web } fails { djugular.hemorm.Error } {
    let incidents = Incident.objects().limit(20).all()?
    djugular.feeds.rss(djugular.feeds.Feed {
        title: "Camp Redwater"
        link: "https://example.com/"
        self_url: "https://example.com/feeds/rss.xml"
        description: "What happened, once we've explained it"
        language: "en"
        items: [djugular.feeds.Item {
            title: incident.title.clone()
            link: "https://example.com${Incidents.Http.Url {}.detail(incident.id)}"
            description: incident.report.clone()
            published_at: incident.explained_at
            categories: ["incidents"]
        } for incident in incidents]
    })
}
```

Use `djugular.feeds.atom(feed)` for Atom 1.0 (`application/atom+xml; charset=utf-8`) or `djugular.feeds.json_feed(feed)` for JSON Feed 1.1 (`application/feed+json; charset=utf-8`). When you want the raw document string for static generation or tests, call `rss_xml`, `atom_xml`, or `json_feed_str`.

Optional fields on `Feed` and `Item`:

| Field | What it sets |
|---|---|
| `content_html` | Full HTML body (`<content:encoded>` in RSS, `<content type="html">` in Atom, `content_html` in JSON Feed) |
| `id` | Explicit GUID or Atom `<id>` (defaults to `link`) |
| `author` | `djugular.feeds.Author { name, email, url }` |
| `enclosure` | `djugular.feeds.Enclosure { url, length, media_type }` for audio or other attachments |
| `updated_at`, `ttl_minutes`, `copyright`, `categories` | Extra feed and item metadata |

Every feed comes out valid even when you leave fields out. A JSON Feed item without `content_html` gets its `description` as `content_text`, since JSON Feed 1.1 needs one or the other on every item. Atom 1.0 needs an `<author>` on the feed or on every entry, so if `Feed.author` isn't set and some entry has no author, the feed's `title` is used as the feed-level author name.

XML output escapes `&`, `<`, `>`, `"`, and `'`, strips illegal XML 1.0 control characters, and refuses non-`http(s)` URL schemes such as `javascript:` or `data:` in links and enclosures.

## Sitemaps

Return an XML sitemap (`application/xml; charset=utf-8`) from a list of `djugular.feeds.Page`:

```blood
fn sitemap() -> http.Response needs { djugular.Web } fails { djugular.hemorm.Error, djugular.Error } {
    let incidents = Incident.objects().all()?
    let pages = [djugular.feeds.Page {
        url: "https://example.com${Incidents.Http.Url {}.detail(incident.id)}"
        changed_at: incident.explained_at
        changefreq: .Some(.Weekly)
        priority: .Some(0.8)
    } for incident in incidents]
    djugular.feeds.sitemap(pages)?
}
```

For translated pages, pass `alternates: [djugular.feeds.Alternate { lang: "es", url: "https://example.com/es/..." }]` on a `Page`. djugular emits `<xhtml:link rel="alternate" hreflang="..." href="..."/>` and adds the `xmlns:xhtml` namespace when needed.

A single sitemap holds at most the sitemaps.org limit of `50,000` URLs (`djugular.feeds.MAX_SITEMAP_URLS`). Past that, `sitemap` and `sitemap_xml` fail with `djugular.Error.Broken` rather than silently dropping URLs (as do `sitemap_index` and `sitemap_index_xml` for more than `50,000` refs). For larger sites, split the URLs across multiple sitemap views and list them with `djugular.feeds.sitemap_index`:

```blood
fn sitemap_root() -> http.Response fails { djugular.Error } {
    djugular.feeds.sitemap_index([
        djugular.feeds.SitemapRef { url: "https://example.com/sitemaps/incidents.xml" }
        djugular.feeds.SitemapRef { url: "https://example.com/sitemaps/cabins.xml" }
    ])?
}
```

## `robots.txt`

Serve a `robots.txt` pointing crawlers to your sitemap:

```blood
fn robots() -> http.Response {
    djugular.feeds.robots(
        [djugular.feeds.RobotsRule { user_agent: "*", disallow: ["/admin/", "/accounts/"] }],
        ["https://example.com/sitemap.xml"],
    )
}
```

Wrap any feed or sitemap view in [`djugular.cache.page(...)`](cache.md#cache-whole-http-responses) to cache the XML and answer `If-None-Match` with `304 Not Modified`.
