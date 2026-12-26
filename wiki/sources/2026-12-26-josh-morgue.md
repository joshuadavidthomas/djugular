# Source: Josh on the plan for morgue (2026-12-26)

Josh approved writing djugular's own Jinja templates, CSS and vanilla JS under Django's admin template names, asked Astra and Gemini Neon (skipping Fable due to account usage) to review the reworked [docs/morgue.md](../../docs/morgue.md), and agreed to build it with their changes.

- **Whose:** Josh's approvals ("Yes", "And council votes please", "Oh skip fable, I'm out of usage on that account right now", "Go for it"). The reviews are Astra's and Gemini Neon's; the plan is an agent's.

## What came out of it

- **What the two reviews changed** in [morgue](../parts/morgue.md#what-the-reviews-changed).
- **Resolved open question:** our own Jinja templates, CSS and vanilla JS under Django's admin template names, rather than porting Django's. [Open questions](../open-questions.md#the-other-parts)

## What Josh decided

- Own Jinja templates, CSS and vanilla JS under Django's admin template names (no jQuery or Django template tags).
- Superuser-only privilege management in the admin (`is_superuser`, `is_staff`, `groups`, `user.permissions`, `Group.permissions`, and managing superuser accounts), enforced as an invariant surviving `ModelAdmin` overrides.
- `morgue.check()` refuses writable registration of a `hooks: true` model unless `skip_hooks: true` is set.
- Build the full [docs/morgue.md](../../docs/morgue.md) API across four stages: prerequisites and checks; core admin/lists/forms/history; actions/relations/autocomplete/built-in admins; cascade collector/inlines/`list_editable`/`date_hierarchy`.
