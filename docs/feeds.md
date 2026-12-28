# Feeds and sitemaps

`djugular.feeds` generates standards-compliant **RSS 2.0**, **Atom 1.0**, **JSON Feed 1.1**, **XML sitemaps** (including sitemap indexes and `hreflang` alternates), and **`robots.txt`** responses. Every helper is pure—no extra services required—and sets `Content-Type`, deterministic `ETag`, and `Last-Modified` headers automatically.

## Feeds (RSS 2.0, Atom 1.0, and JSON Feed 1.1)

Build a `djugular.feeds.Feed` once and serve it as RSS, Atom, or JSON Feed:

```blood
fn latest_rss() -> http.Response needs { djugular.Web } fails { hemorm.Error } {
    let incidents = Incident.objects().limit(20).all()?
    djugular.feeds.rss(djugular.feeds.Feed {
        title: "Camp Redwater"
        link: "https://example.com/"
        self_url: "https://example.com/feeds/rss.xml"
        description: "What happened, once we've explained it"
        language: "en"
        items: [djugular.feeds.Item {
            title: incident.title
            link: "https://example.com${Incidents.Url {}.detail(incident.id)}"
            description: incident.report
            published_at: incident.explained_at
            categories: ["incidents"]
        } for incident in incidents]
    })
}
```

Use `djugular.feeds.atom(feed)` for Atom 1.0 (`application/atom+xml; charset=utf-8`) or `djugular.feeds.json_feed(feed)` for JSON Feed 1.1 (`application/feed+json; charset=utf-8`). Use `rss_xml`, `atom_xml`, or `json_feed_str` when you need the raw document text (for static generation or tests).

Optional fields on `Feed` and `Item`:

- **`content_html`:** full HTML body (emitted via `<content:encoded>` in RSS, `<content type="html">` in Atom, and `content_html` in JSON Feed).
- **`id`:** explicit GUID / Atom `<id>` (defaults to `link`).
- **`author`:** `djugular.feeds.Author { name, email, url }`.
- **`enclosure`:** `djugular.feeds.Enclosure { url, length, media_type }` for podcasts and media attachments.
- **`updated_at` / `ttl_minutes` / `copyright` / `categories`:** feed and item metadata.

All XML output escapes `&`, `<`, `>`, `"`, and `'`, strips illegal XML 1.0 control characters, and refuses non-`http(s)` URL schemes (such as `javascript:` or `data:`) in links and enclosures.

## Sitemaps

Return an XML sitemap (`application/xml; charset=utf-8`) from a slice of `djugular.feeds.Page`:

```blood
fn sitemap() -> http.Response needs { djugular.Web } fails { hemorm.Error } {
    let incidents = Incident.objects().all()?
    let pages = [djugular.feeds.Page {
        url: "https://example.com${Incidents.Url {}.detail(incident.id)}"
        changed_at: incident.explained_at
        changefreq: .Some(.Weekly)
        priority: .Some(0.8)
    } for incident in incidents]
    djugular.feeds.sitemap(pages)
}
```

- **`alternates`:** pass `alternates: [djugular.feeds.Alternate { lang: "es", url: "https://example.com/es/..." }]` on a `Page` to emit `<xhtml:link rel="alternate" hreflang="..." href="..."/>` (the `xmlns:xhtml` namespace is added automatically when used).
- **Large sites (sitemap indexes):** sitemaps are capped at the sitemaps.org limit of `50,000` URLs (`djugular.feeds.MAX_SITEMAP_URLS`). Split larger sites into multiple sitemap views and list them with `djugular.feeds.sitemap_index`:

```blood
fn sitemap_root() -> http.Response {
    djugular.feeds.sitemap_index([
        djugular.feeds.SitemapRef { url: "https://example.com/sitemaps/incidents.xml" }
        djugular.feeds.SitemapRef { url: "https://example.com/sitemaps/cabins.xml" }
    ])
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

Combine any feed or sitemap view with [`djugular.cache.page(...)`](cache.md#http-page-caching) to cache generated XML and answer `If-None-Match` with `304 Not Modified`.
