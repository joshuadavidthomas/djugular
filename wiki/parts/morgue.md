# morgue

The admin: Django's `contrib.admin`.

## In the framework today

Nothing is built yet. [docs/morgue.md](../../docs/morgue.md) drafts the API.

## Direction

Josh [agreed to the name](../sources/2026-12-23-josh-more-names.md#what-josh-decided). The site is still at `/admin/`, and `ModelAdmin` and its options keep Django's names.

It's built after the first version, but its docs are written now, in full. When an agent proposed only sketching them, Josh wrote "it's cheap to add the admin to the docs right now, let's not be lazy here. we don't have to build it yet" ([source](../sources/2026-12-23-josh-whole-framework.md#what-josh-decided)).

## What Blood changes

An agent's proposals:

- **`ModelAdmin` is data, not a class.** Nothing can store a function that uses the database, so there's no `save_model` or `get_queryset` to override. [A rule around the database](hemorm.md#what-replaces-inheritance) does what they're mostly for. An action is a change to the ticked rows, `[i.status.set(.Explained)]`, and a column of your own names a template filter that's given the row. Anything more is a view of your own that the admin links to.
- **`added_by`** covers the commonest reason to override `save_model`: filling in the logged-in user.

## What it asks of the other parts

- **hemorm** has to describe a model while running (labels, kinds, choices, relations), read and set a field by name, and filter and sort by a column's name. This was the main reason both [advisers](../sources/2026-12-23-model-advice.md) gave for designing the admin early.
- **Users and permissions,** sessions, forms, pagination and static files all have to exist first.

## Open

- **Is an admin without functions enough?** Limiting rows by who is asking was the big gap, and [a rule](../../docs/morgue.md#limit-who-sees-which-rows) fills it. A rule that narrows only updates and deletes would let people see a row and not change it, but the admin wouldn't know to hide the Save button.
- **Django's templates and CSS:** reusing them keeps the look, and brings in [Django's license](../what-djugular-is.md#license).
