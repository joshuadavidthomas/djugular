# Source: Josh on before_save and after_save (2026-12-23)

Josh asked to think about the two hooks, and agreed to treat them as different things.

- **Raw:** [raw/2026-12-23-josh-save-hooks.md](../raw/2026-12-23-josh-save-hooks.md)
- **Whose:** the question and the yes are Josh's. The proposal was an agent's.

## What Josh decided

- **`before_save` is the model's,** and can tidy a row or refuse it. [hemorm](../parts/hemorm.md#what-replaces-inheritance)
- **After a save is a layer's job.** There's no `after_save`. [hemorm](../parts/hemorm.md#what-replaces-inheritance)
