# Josh on the template API

Said in a Claude Code session on 2026-12-23. An agent had rewritten the docs for Jinja and asked "Is the template API right, or what would you change? Once you're happy, I'll build the engine." It listed its proposals: MiniJinja's rules, functions instead of most tags, escaping always, no `{% load %}`, Django's filters that Jinja lacks, rendering a block by name for htmx, and adding filters, functions and tests but no tags. It also proposed replacing most of the saved Django cases with MiniJinja's own.

It asked too whether to move `main` and push, and whether listing djugular on awesome-blood should wait until it can serve a page. Josh didn't answer the last one.

## Josh

> yes, move main and push, then build the engine

Later in the same session, the engine was built without Jinja's `random` filter, because MiniJinja keeps it in `minijinja-contrib`:

> why not random?

> well i would say let's stick to minijinja but.. we aren't going to have a contrib are we? maybe we should? or maybe it's too early?

The agent said it's too early, and proposed following MiniJinja for behavior but not for how it splits its packages. It proposed adding `random`, `cycler` and `joiner`, and skipping `lipsum`.

> yes, add those three, then move main and push

> wait, why skip lipsum?

The agent had no good reason, so it added that too.
