# Josh on `objects` and `create`

Said in a Claude Code session on 2026-12-25, about docs for fields that keep their types. In them, `User.create(..)` took the place of `User.objects().create(..)`, which ignored the query's filter.

## Josh

> Yeah, i guess objects is metaprogeamming from Python that doesn’t suit Blood? Or not?

The agent said `objects()` suits Blood, and that it would keep it for finding rows and put `create` on the model. Putting `filter` and the rest on the model too would add about 20 names that could clash with a project's own.

> Doesn’t create clash too potentially?

It does. The agent tried it: a function of your own called `Canoe.create` doesn't compile, and a field called `create` is fine. It offered `hemorm.create(User { .. })` as the way without a clash.

> Ask fable 5.2 high for advice here. The idea is to port django faithfully, while utilizing blood fully and not being beholden to Python quirks (or the legacy backwards compat that django follows), with a good api that makes sense to use

## What the agent brought back

[Fable's advice](2026-12-25-create-advice-fable.md), which was `User.create(..)`, and what the agent would do about the four problems it found nearby:

- Refuse `delete` without a filter, and add `delete_all()`.
- Have `get_or_create` refuse a row that its filter doesn't find, or a query with no filter.
- Keep `save` writing every column, as Django does, but say so in the docs.
- Leave a deleted row usable. Fable would have Blood refuse to compile that, which also stops harmless code, such as a message with the row's title.

It would also leave `update` without a filter as it is in Django. Fable would refuse that.

"Should I go ahead with `User.create(..)` and my suggestions in the table?"

## Josh, answering

> yeah i think so
