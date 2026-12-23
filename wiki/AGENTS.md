# djugular wiki

djugular's wiki: what the framework is meant to be, the decisions and ideas behind it, and references. Josh reads it on GitHub and in an editor.

## Two kinds of pages

- **As-built and plan** pages track the live code and what gets built next. The [Roadmap](roadmap.md) is the plan, and there are no as-built pages yet. The [docs](../docs/README.md) outside the wiki say how djugular should work for the people using it. When one is added, list it here and in the root [AGENTS.md](../AGENTS.md). Update these pages in the same commit as the code change; they need no source citations.
- **Everything else** holds exploration, ideas and references. When a page touches something already built, summarize what exists under **In the framework today** and link to the as-built page instead of repeating implementation detail.

## Keeping ideas distinct from decisions

- Keep what Josh has decided apart from un-adopted proposals, agent brainstorms and external references, with separate sections or plain attribution such as "Proposed" or "In" followed by the reference's title. Plain attribution is enough; omit meta-tags and boilerplate disclaimers.
- Cite a source once in the section lead-in when every bullet shares it; cite per bullet only when mixing sources.
- When Josh pushes back on an idea, record the pushback beside the idea, and keep both.
- Names invented in brainstorms are placeholders until Josh adopts them; say so where they first appear and in [open questions](open-questions.md).

## Structure and style

- Read [README.md](README.md) first to orient.
- Each area's `README.md` owns the one-line summary of every page in it. Pages open however their subject needs, without repeating that line.
- `sources/` holds one summary page per ingested source; `sources/README.md` describes the folder rather than listing files.
- `raw/` holds immutable source material. After saving, edit only links: point image links to local copies in `raw/assets/`, and fix links into this repo when a file moves. Files too large for git stay external, with a stub `.md` in `raw/` and sampled images (~800 px) in `raw/assets/`.
- One subject per page, organized however the subject wants. Common sections: **In the framework today**, **Tensions** (conflicts with other pages or the code) and **Open** (unanswered questions); Tensions and Open are mirrored in [open questions](open-questions.md).
- Plain, concrete prose. Write for Josh, who knows the project.
- Use only Markdown that renders where Josh reads the wiki: standard GitHub-flavored Markdown. Put side-by-side images in a Markdown table.
- Link with relative Markdown links, `[page](page.md)`, so links work on GitHub and in any editor. When you move or rename a page, fix every inbound link in the same change.
- The git log is the wiki's change log: commit each ingest, filed answer or maintenance pass as one `wiki: …` commit whose body says what changed and why. `git log --follow -p` on a page shows its history. Agents commit directly.

## Operations

Load the `llm-wiki` skill to ingest a source, file an answer back, or lint, merge or compact pages. Every edit ends with `python3 .agents/skills/llm-wiki/scripts/lint.py wiki`, run from the repository root, printing `clean`.
