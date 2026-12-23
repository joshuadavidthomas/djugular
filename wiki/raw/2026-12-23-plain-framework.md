# Plain, on 2026-12-23

A stub for [Plain](https://plainframework.com), a Python web framework forked from Django by Dave Gaeddert. BSD-3. Read on 2026-12-23: its [about page](https://plainframework.com/about/), and the [README](https://github.com/dropseed/plain/blob/1d2073fdc14a33014844c76e76a607bb57e00e08/README.md) at commit `1d2073fdc14a33014844c76e76a607bb57e00e08`. Both are too long to save whole, so these are the parts that matter here.

## Origins

From the about page:

> Plain was forked from Django in 2023 by me, Dave Gaeddert.

> The first thing I tried was building *around* Django by writing third-party packages, as is generally suggested. I've done different levels of that over the years, ultimately even trying an entire set of packages named "Forge" (for various trademark reasons...).

> That was an interesting experiment, and a lot of that work carried forward into Plain, but Forge was really a "meta-framework" working around the fact that there were deeper changes I wanted to try.

> (Plain also includes some code forked from whitenoise and pytest-django.)

## First-party packages

From the README:

> 31 packages, one framework. All with built-in docs. Decisions that usually take a sprint are already made.

- **Foundation:** `plain`, `plain.postgres`, `plain.auth`, `plain.sessions`
- **Backend:** `plain.api`, `plain.mcp`, `plain.jobs`, `plain.email`, `plain.cache`, `plain.vendor`
- **Frontend:** `plain.htmx`, `plain.tailwind`, `plain.elements`, `plain.pages`
- **Development:** `plain.dev`, `plain.testing`, `plain.toolbar`, `plain.code`, `plain.portal`, `plain.tunnel`, `plain.start`
- **Production:** `plain.admin`, `plain.connect`, `plain.flags`, `plain.scan`
- **Users:** `plain.passwords`, `plain.oauth`, `plain.loginlink`
