# Source: Josh on `objects` and `create` (2026-12-25)

Josh asked whether `objects` belongs in Blood at all, saw that `create` can clash with a project's own names, and asked for Fable 5.2's advice.

- **Raw:** [raw/2026-12-25-josh-create.md](../raw/2026-12-25-josh-create.md), and [Fable's advice](../raw/2026-12-25-create-advice-fable.md)
- **Whose:** Josh's questions and answer. The advice is Fable's, and the proposal an agent's.

## What came out of it

- **What goes on the model, on a row and on a query.** [hemorm](../parts/hemorm.md#what-goes-where)
- **Safer `delete` and `get_or_create`.** [hemorm](../../docs/hemorm.md#create-change-and-delete)
- **Fields know whether they can be empty,** which was [step 6](../roadmap.md#now-the-reviews-seven-steps) already.

## What Josh decided

"yeah i think so" ([raw](../raw/2026-12-25-josh-create.md#josh-answering)) agreed to `User.create(..)`, and to what the agent would do about the four problems nearby.

Josh also said what the port is for: "to port django faithfully, while utilizing blood fully and not being beholden to Python quirks (or the legacy backwards compat that django follows), with a good api that makes sense to use".
