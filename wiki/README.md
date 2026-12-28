# djugular wiki

djugular's wiki: what the framework is meant to be, the decisions and ideas behind it, and references, plus the sources behind them. Agent config lives in [AGENTS.md](AGENTS.md).

The [Roadmap](roadmap.md) tracks what to build next. Everything else holds decisions, exploration and references.

## Whole project

- [What djugular is](what-djugular-is.md): a port of Django to Blood with no Python in it, the direction Josh agreed to, and the names of its parts.
- [Roadmap](roadmap.md): the seven steps that three reviews led to, what's built, and what comes later.
- [Testing against Django](testing-against-django.md): how saved results from real Django check the port.
- [Blood](blood.md): what the language gives djugular, and what works differently from Python.
- [Other ports](other-ports.md): Laravel Blood, Laravel for Rust and Go, Artery and Django Rusty Templates, and what each chose.
- [Packages](packages.md): the third-party packages everybody installs, which of them djugular brings in first and next, and a CMS.
- [Open questions](open-questions.md): everything unanswered and every contradiction, across all areas.
- [Sources](sources/README.md): one page per ingested source, saying what it holds and what it fed.

## Areas

- [Parts](parts/README.md): hemorm, templatelet, bloodline and intake, one page each, then bloodbank, views, environment and secrets, caching, uploaded files and storage, mail, auth, APIs, Inertia, drip, tourniquet, morgue, vitals, specimens, ribosome and deployment.
