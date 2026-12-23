# Open questions

Everything unanswered across the project, and every contradiction, by area, with the pages it touches. Strike an item off by deleting it in the commit that answers it.

## The port

- **The API in the drafted docs:** Josh [agreed to the main choices](sources/2026-12-23-josh-whole-framework.md#what-josh-decided) and hasn't reviewed the rest. → [Roadmap](roadmap.md)
- **Names for the rest:** proposed: only one that describes the job, and nothing for security. → [What djugular is](what-djugular-is.md#open)
- **Another bloodline:** another Blood project has the name. Proposed: keep ours. → [What djugular is](what-djugular-is.md#open)
- **The user model:** fixed, or one a project can replace. Proposed in the docs: fixed. → [What djugular is](what-djugular-is.md#open)
- **Unaudited cryptography:** ship logins with a warning, or wait. Proposed in the docs: a warning. → [What djugular is](what-djugular-is.md#open)
- **What the first version holds,** besides leaving out the admin. → [Roadmap](roadmap.md#open)
- **Which Django:** the version to follow. Proposed: 6.1.4 now, 6.2 LTS in April 2027. → [What djugular is](what-djugular-is.md#open)
- **Why Blood:** what made it the choice. → [What djugular is](what-djugular-is.md#open)
- **What follows templatelet:** hemorm, or enough HTTP to serve a page. → [Roadmap](roadmap.md#open)
- **Which Blood version to pin,** and how often to move. → [Blood](blood.md#open)

## Packages

- **The order of [the first group](packages.md#first),** and whether the first version has any of it. Proposed: serialization, then JSON APIs, with CORS, schedules and htmx whenever, because they're small. → [Packages](packages.md#open)
- **In the box, or beside it.** → [Packages](packages.md#open)
- **Where checking lives:** in intake, or in a part of its own that forms and APIs share. Proposed: its own. → [Packages](packages.md#open)
- **A name for JSON APIs,** and for the checking if it's a part of its own. → [Packages](packages.md#open)
- **CSP is missing from the docs,** and Django has it built in since 6.0. → [Packages](packages.md#open)

## templatelet

- **Calling methods:** whether `{{ user.get_full_name }}` works, and how. Proposed: no. → [templatelet](parts/templatelet.md#open)
- **When templates compile:** while running, or also into the program. Proposed: while running. → [templatelet](parts/templatelet.md#open)
- **Python-only filters:** match `stringformat` and `pprint`, or leave them out. Proposed: leave them out. → [templatelet](parts/templatelet.md#open)
- **Tags that need a service,** such as the database. → [templatelet](parts/templatelet.md#open)
- **Extending the template you replace,** as people do to the admin's. Proposed: let a loader look past the templates already in use. → [templatelet](parts/templatelet.md#open)
- **An unloaded relation:** how a template value says it isn't loaded. → [templatelet](parts/templatelet.md#open)

## hemorm

- **On Blood's `sql` package or not.** → [hemorm](parts/hemorm.md#open)
- **Lookup style:** typed columns, or closer to `title__contains`. Proposed: typed columns with Django's names. → [hemorm](parts/hemorm.md#open)
- **Lazy relations:** an error, or a query. Proposed: a query you ask for. → [hemorm](parts/hemorm.md#open)
- **Where the shared value type lives:** in templatelet, or a package of its own. → [hemorm](parts/hemorm.md#open)
- **Dates and decimals:** field types the docs don't have. → [hemorm](parts/hemorm.md#open)

## bloodline

- **Reversing:** both ways, or only forward. Proposed: both ways. → [bloodline](parts/bloodline.md#open)
- **What a migration file is:** Blood, SQL or data. Proposed: Blood. → [bloodline](parts/bloodline.md#open)
- **Listing the models:** by hand, or by a tool. Proposed: by hand. → [bloodline](parts/bloodline.md#open)

## The other parts

- **A shorter mount:** whether a derive could write the four lines each app needs. → [Views](parts/views.md#open)
- **Where a session lives** during a request: in memory, or written on each change. → [Views](parts/views.md#open)
- **Asking Blood for a default error status,** which could replace most of `djugular.Views`. → [Views](parts/views.md#open)
- **A form field its model doesn't have:** whether `check` reports it. → [intake](parts/intake.md#open)
- **Formsets:** only for the admin, or for everyone. → [intake](parts/intake.md#open)
- **An admin without functions:** whether it's enough, with no way to limit rows by who is asking. → [morgue](parts/morgue.md#open)
- **The admin's templates and CSS:** reuse Django's or not. → [morgue](parts/morgue.md#open)
- **How vitals hears about a query,** and whether Blood can say which line ran it. → [vitals](parts/vitals.md#open)
- **Counting queries in a test.** → [vitals](parts/vitals.md#open)
- **Which number a blank foreign key's specimen gets.** → [specimens](parts/specimens.md#open)
- **A command that fills a site with specimens.** → [specimens](parts/specimens.md#open)
