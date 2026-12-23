# Feeds and sitemaps

> [!WARNING]
> Feeds and sitemaps aren't built yet. This page describes the plan.

## Feeds

```blood
fn latest() -> http.Response needs { djugular.Web } fails { hemorm.Error } {
    let incidents = Incident.objects().limit(20).all()?
    djugular.feeds.rss(djugular.feeds.Feed {
        title: "Camp Redwater"
        link: "https://example.com/"
        description: "What happened, once we've explained it"
        items: [djugular.feeds.Item {
            title: incident.title
            link: "https://example.com${Incidents.Url {}.detail(incident.id)}"
            published_at: incident.explained_at
        } for incident in incidents]
    })
}
```

For Atom, use `djugular.feeds.atom`.

## Sitemaps

```blood
fn sitemap() -> http.Response needs { djugular.Web } fails { hemorm.Error } {
    let incidents = Incident.objects().all()?
    let pages = [djugular.feeds.Page {
        url: "https://example.com${Incidents.Url {}.detail(incident.id)}"
        changed_at: incident.explained_at
    } for incident in incidents]
    djugular.feeds.sitemap(pages)
}
```
