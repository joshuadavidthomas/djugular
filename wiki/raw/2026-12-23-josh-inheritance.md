# Josh on mixins, inheritance and dependency injection

Said in the same Claude Code session as [Josh on being ambitious](2026-12-23-josh-be-ambitious.md), later on 2026-12-23.

## Josh asks

> now how does blood handle something like mixins and inheritence. e.g. a django model has all this default behavior, plus an id field already there (on top of i'm sure many things else)... traits? macros?

The agent answered: derives, a nested struct for shared fields, and no good answer for overriding `save()`.

> can we leverage DI here?

The agent proposed a layer around `hemorm.Db`, "middleware for rows", for anything that needs the database, mail or the current user, with the derive, included structs and a pure `before_save` for the rest. It offered to write that up and to test reads first.

> yes, write it up and test the reads idea first
