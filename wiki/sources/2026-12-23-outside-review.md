# Source: Three models review djugular (2026-12-23)

Fable 5.2, GPT 6.3 Astra and Gemini 4 Neon each read the docs, the planned API and the code, and tried things out on Blood 0.0.19. Then Astra and Neon checked an agent's plan for the databases. None of them saw another's report, or the wiki.

- **Raw:** the reviews by [Fable](../raw/2026-12-23-review-fable.md), [Astra](../raw/2026-12-23-review-astra.md) and [Neon](../raw/2026-12-23-review-neon.md), and the checks by [Astra](../raw/2026-12-23-database-check-astra.md) and [Neon](../raw/2026-12-23-database-check-neon.md).
- **Whose:** the models'. Josh [asked for both rounds](2026-12-23-josh-review-and-plan.md).

## What came out of it

- **All three want hemorm on Blood's `sql` package.** Today a transaction belongs to whoever holds the one connection, so two requests at once would share it. [hemorm](../parts/hemorm.md#moving-to-bloods-sql)
- **A PostgreSQL bug that loses data.** If a query fails inside `atomic` and the block carries on, PostgreSQL undoes everything and hemorm says it saved. `sql.pg` reports it. [hemorm](../parts/hemorm.md#moving-to-bloods-sql)
- **SQLite can move too,** with the settings people use in production. [SQLite in production](2026-12-23-sqlite-in-production.md)
- **How to answer several requests at once.** Neon built a way that turns people away when it's full and stops cleanly. The agent's own way could hang, and could save a row after telling the visitor it had failed. [Views](../parts/views.md#several-requests-at-once)
- **Smaller bugs,** fixed on 2026-12-23: text that stopped the server, a migration that left rows pointing at nothing, a `COMMIT` in a migration, a password that couldn't be hashed, `paginate` on a sliced query, and rules that didn't cover what a query writes.
- **For later steps:** a 404 in JSON becomes HTML, a form's body is read twice, `.clear()` compiles on a required field, and `filter(..).create(..)` ignores its filter. [Roadmap](../roadmap.md#now-the-reviews-seven-steps)

## What they'd keep

All three name the typed queries, relations that load only when asked, forms that return a checked struct, and tests that swap the database for one in memory.

## Where they disagree

- **Order.** Neon would handle each request in one place before moving the databases. Astra would move the databases first. The plan does what Astra says.
- **How SQLite answers several requests.** Astra would rather Blood made its pool public, and use a fixed number of tasks until then. Neon's way needs nothing from Blood.
