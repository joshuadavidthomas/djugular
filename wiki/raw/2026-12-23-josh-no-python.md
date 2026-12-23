# Josh on keeping Python out

Said in the same Claude Code session as [Josh on the rest of the framework](2026-12-23-josh-whole-framework.md), on 2026-12-23, after pointing the agent to [Django Rusty Templates (Agentic)](2026-12-21-django-rusty-templates-agentic.md).

## The agent's suggestion

The end of its reply on that project. "Those 39 cases" are the project's saved test cases, and `dtl-core` is its core that renders from JSON.

> **Licensing:** it's BSD like Django, but the copyright is "Lily Foote and other contributors". `LICENSE-django` doesn't cover that, so copying its code or test cases would need a second notice.
>
> **My suggestion:** use `dtl-core` as a guide to what to build first, and start templatelet's tests with those 39 cases, including their notice. Is that OK with you?

At that point the project had one Python file, a script that checked the docs' examples, and its wiki proposed a second, to save results from Django.

## Josh

> yes, and to be clear, i don't want to have any Python -- those two rust projects are designed to be interoperable with Django, this is a pure port, spiritually inspired by Django and fitting their API shapes and philosophy but written in Blood completely with no interop
