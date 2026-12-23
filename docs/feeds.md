# Feeds and sitemaps

> [!WARNING]
> This describes feeds as they should be. None of it is built yet.

## Feeds

```blood
fn latest() -> http.Response needs { djugular.Web } fails { hemorm.Error } {
    let posts = Post.objects().limit(20).all()?
    djugular.feeds.rss(djugular.feeds.Feed {
        title: "Ada's blog"
        link: "https://example.com/"
        description: "Notes on Blood"
        items: [djugular.feeds.Item {
            title: post.title
            link: "https://example.com${Blog.Url {}.detail(post.id)}"
            published_at: post.published_at
        } for post in posts]
    })
}
```

For Atom, use `djugular.feeds.atom`.

## Sitemaps

```blood
fn sitemap() -> http.Response needs { djugular.Web } fails { hemorm.Error } {
    let posts = Post.objects().all()?
    let pages = [djugular.feeds.Page {
        url: "https://example.com${Blog.Url {}.detail(post.id)}"
        changed_at: post.published_at
    } for post in posts]
    djugular.feeds.sitemap(pages)
}
```
