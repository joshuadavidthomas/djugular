# Source: what Blood allows in djugular's API (2026-12-23)

Small programs an agent compiled with Blood 0.0.19 while drafting the docs, to find out which API ideas the language accepts.

- **Raw:** [raw/2026-12-23-blood-api-probes.md](../raw/2026-12-23-blood-api-probes.md), with each result, the model deriver and the script that checks the docs' examples.
- **Whose:** an agent's.

## What came out of it

- **No list of URLs.** A Blood list can't hold functions that use the database, so views are a service that derives `http.Api`. [Blood](../blood.md#what-works-differently-from-python)
- **A model's fields can be derived** as typed values, from outside the compiler. [hemorm](../parts/hemorm.md#what-blood-changes)
- **A transaction has to be a function that takes a block,** not a layer. [hemorm](../parts/hemorm.md#what-blood-changes)
- **hemorm would have to depend on `http`** for views to pass its errors on. A [later probe](2026-12-23-blood-api-probes-2.md) found a way around it.

## What Josh decided

Nothing yet.
