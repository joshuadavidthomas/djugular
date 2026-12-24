# Debug toolbar

> [!WARNING]
> vitals isn't built yet. This page describes the plan.

vitals is a toolbar down the side of each page, with what the page did to get there. Check it while the page is alive. If a view fails, [the autopsy](views.md#stop-early) shows the same things, up to the moment it stopped.

> [!CAUTION]
> The toolbar shows your SQL, your visitors' sessions and what's in your cache. Never turn on `debug` for a site other people can reach.

## Turn it on

Put `djugular.vitals.Monitor()` last in `main`, so that it's outside everything it measures:

```blood
fn serve() needs { djugular.Host } fails { djugular.Error, sql.Error } {
    provide {
        djugular.Config(settings())
        sql.sqlite.Open("camp.db", readers: 4)
        hemorm.Sql
        templatelet.Dir("templates")
        Urls
        Site.App
        djugular.Middleware()
        djugular.vitals.Monitor()
    } {
        djugular.manage()?
    }
}
```

It works only with `debug` on, and only for the addresses in `internal_ips`, which is your own computer unless you change it. For everyone else it does nothing, so you can leave it in `main`.

## Read it

| Panel | What it shows |
|---|---|
| Pulse | How long the page took, and how much of that was queries and templates |
| Queries | Each query's SQL, how long it took and the line that ran it. A query that ran more than once is marked |
| Templates | Each template used, and the values it was given |
| Cache | What was looked up, and whether it was there |
| Drip | The [tasks](drip.md) the page queued |
| Request | The view that answered, the headers, the form data and the session |
| History | The last 25 requests, each with panels of its own |

The toolbar goes in just before `</body>`. A redirect or some JSON has nowhere to put it, so look for those in History on the next page you open.

## Find a page that queries too much

The usual cause is a loop that follows a foreign key, one query for each row:

```blood
fn bylines() -> Vec<str> needs { hemorm.Db } fails { hemorm.Error } {
    let names: Vec<str> = []
    for incident in Incident.objects().all()? {
        names.push(incident.reporter.get()?.username.clone())
    }
    names
}
```

In Queries, that's the same line marked again and again. Load the rows together with [`select_related`](hemorm.md#follow-a-foreign-key), and there's one query left. A template can't do this to you, because templates never run queries.
