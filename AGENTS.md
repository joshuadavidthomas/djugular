# djugular

An arteries included web framework written in [Blood](https://blood-lang.org).

## Layout

Blood source goes in `src/`, one folder per package, listed in `workspace.blood`. Keep it out of the top level. Run `blood` from the top level.

## Docs first

The [README](README.md) and [docs/](docs/README.md) describe djugular as it should be, and are written before the code. To change the API, change the docs first, then build to match them. After editing an example, run `blood run src/stubs/check.blood` to check that they all still compile ([src/stubs/](src/stubs/README.md)). They are written for people using djugular, so open questions go in the wiki.

## Wiki

- **Direction:** read [wiki/what-djugular-is.md](wiki/what-djugular-is.md) before designing or building a part, then the part's page in [wiki/parts/](wiki/parts/README.md) and [wiki/blood.md](wiki/blood.md).
- **What to build next:** read [wiki/roadmap.md](wiki/roadmap.md) when picking up planned work. Tick items off there when they ship.
- **Project wiki:** [wiki/](wiki/README.md), an LLM-maintained wiki with its own rules in [wiki/AGENTS.md](wiki/AGENTS.md). Read them before ingesting a source, answering a question about the project's intent, or filing an idea.
- In a fresh checkout, run `npx --yes @sentry/dotagents --project install` to get the `llm-wiki` skill; `.agents/skills/` isn't committed.
