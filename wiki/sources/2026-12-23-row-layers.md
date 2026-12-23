# Source: what replaces inheritance (2026-12-23)

- **Raw:** [raw/2026-12-23-row-layers.md](../raw/2026-12-23-row-layers.md), with the code.
- **Whose:** an agent's, from tests on Blood 0.0.19 and SQLite.

## What matters here

- **A layer around the database can narrow every query,** and can depend on who's asking. [hemorm](../parts/hemorm.md#what-replaces-inheritance)
- **It doesn't cover inserts or SQL written by hand,** and it doesn't know about a rollback. [hemorm](../parts/hemorm.md#what-replaces-inheritance)
- **It has to sit in a `provide` inside the request's.** [hemorm](../parts/hemorm.md#what-replaces-inheritance)
- **A derive can't add a field to a struct, or write a service.** [Blood](../blood.md#what-works-differently-from-python)
