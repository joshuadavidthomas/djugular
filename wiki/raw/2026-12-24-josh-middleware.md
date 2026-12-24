# Josh on what middleware is for

Said in a Claude Code session on 2026-12-24, about docs in which `djugular.Middleware()` was gone from `main` and `djugular.Request.Current` took its place.

## Josh

> Wait, no middleware????? Why

After the agent explained, Josh asked for GPT 6.3 Astra's opinion. It preferred a `djugular.Middleware()` line that a program can't compile without. Then:

> I'm confused as to, i dunno... Still feels like we're either fighting the language or trying to preserve the django way because it's always been the way, rather than seeing back from first principles and thinking about what it is were trying to accomplish with middleware

> But still, what is middleware doing, why would django have something like csrf as one to turn off and on, why do they give you the ability to reorder at will, etc First principles what is middleware

Josh then asked for Astra's advice again.

## What Astra advised

- **What middleware is:** code that decides whether the next step runs, and what happens to its answer. What sets it apart is choosing what it surrounds: a login rule goes around the private views, and a log goes around everything.
- **Where each job goes:** the request is provided when it arrives. The session and user are looked up when asked for. Hosts, CSRF, error pages, cookies and headers belong to the framework. A login rule goes at the mount, or in a function of the project's. A log goes in a layer around the finished site.
- **Order is sometimes a real choice.** A cache needs the final `Vary` header, for example. So optional pieces keep an order, and the safety checks stay out of it.
- **Packages** are other people's code doing the same jobs. They get two places: around the views, and around the whole site.
- **Its version, which it built:** the project's `Site` names a function, `visitors`, with `@djugular.site(serve: visitors)`, and gets a `Site.Server` for `main`.
- **Against it:** more generated code, and two places to install packages.

## The agent's question

It showed Astra's version, with `visitors` in full, and said what it costs. It asked: "Should I rewrite the step 4 docs around it for you to read?" The project's code would still wait until Josh had seen them.

## Josh, answering

> Yes
