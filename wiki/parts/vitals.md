# vitals

A debug toolbar. Django leaves this to [django-debug-toolbar](https://github.com/django-commons/django-debug-toolbar).

## In the framework today

Nothing is built yet. [docs/vitals.md](../../docs/vitals.md) drafts it. Josh [agreed to the name and to having one](../sources/2026-12-23-josh-more-names.md#what-josh-decided); the panels and the rest are an agent's proposals.

## What it asks of the other parts

- **hemorm, templatelet, the cache and drip** each have to report what they did. The toolbar is a layer around the app, so it sees only the request and the response.
- **The autopsy** shows the same panels, so the two should share the record of a request.

## Open

- **How the toolbar hears about a query:** a layer around each service, or each part keeping its own record when `debug` is on.
- **The line that ran a query:** the docs promise it, and nobody has checked that Blood can give it.
- **Counting queries in a test,** as Django's `assertNumQueries` does. The same record could answer it, and the docs don't offer it.
