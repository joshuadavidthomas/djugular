# djugular

An arteries included web framework written in [Blood](https://blood-lang.org).

## Layout

- `src/`: the framework, 31 packages listed in `workspace.blood`. `src/djugular` is the core; each other part is a sibling package with a namespace of its own, such as `src/djugular.auth` for `djugular.auth` and `src/djugular.auth.mfa` for `djugular.auth.mfa`.
- `examples/camp`: the runnable example site.
- `tools/doctest`: checks that the docs' examples compile.

Keep Blood source out of the top level, and run `blood` from the top level (add `export PATH="$HOME/.blood:$PATH"` if `blood` is not on `PATH`).

## Docs first

The [README](README.md) and [docs/](docs/README.md) describe djugular as it should be, and are written before the code. To change the API, change the docs first, then build to match them. After editing an example, run `blood run tools/doctest/check.blood` to check that they all still compile ([tools/doctest/](tools/doctest/README.md)). They are written for people using djugular, so open questions go in the wiki.

## Agent docs and verification

- **Using djugular:** [skills/djugular/SKILL.md](skills/djugular/SKILL.md) and [llms.txt](llms.txt) document djugular for agents building apps with it. Keep them in sync when you add a CLI flag, a package, or a wiring rule; each package's wiring is one row in [skills/djugular/references/packages.md](skills/djugular/references/packages.md).
- **Verify changes:** before committing, run `blood test src/<package>` for each package you touched (one at a time: the whole workspace at once can use more than 16 GB of RAM), `blood run tools/doctest/check.blood`, `blood run examples/camp -- check --json`, and `bash scripts/smoke.sh`.

## Wiki

- **Direction:** read [wiki/what-djugular-is.md](wiki/what-djugular-is.md) before designing or building a part, then the part's page in [wiki/parts/](wiki/parts/README.md) and [wiki/blood.md](wiki/blood.md).
- **What to build next:** read [wiki/roadmap.md](wiki/roadmap.md) when picking up planned work. Tick items off there when they ship.
- **Project wiki:** [wiki/](wiki/README.md) (config in [wiki/AGENTS.md](wiki/AGENTS.md)). Load the `llm-wiki` skill before editing wiki pages, ingesting a source, filing an answer, or linting.
- In a fresh checkout, run `npx --yes @sentry/dotagents --project install` to get the `llm-wiki` skill; `.agents/skills/` isn't committed.
