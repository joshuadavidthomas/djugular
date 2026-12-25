# Fable 5.2 on where `create` belongs

An agent asked Fable 5.2 (high effort) on 2026-12-25, at Josh's request, how somebody should create a row, start a query, and save or delete a row. It got Josh's aim word for word, four options without a favorite, the docs, the code and a prototype of option B. This is its answer, without the link to its scratch files.

The options it names: **A** is `User.objects().create(..)` with a type of its own for `objects()`, **B** is `User.create(..)`, and **C** is `hemorm.create(..)`.

## Recommendation: option B, with one rule for what goes where

- **On the model,** what needs no row and no filter: `objects`, `create`, `bulk_create`.
- **On a row,** what's done to that row: `save`, `delete`, `key`.
- **On a query,** what uses its filter: `get_or_create`, `update`, `delete` and the rest.

```blood
let robin = User.create(.{ username: "robin", email: "robin@example.com" })?
let weapons = Weapon.bulk_create([.{ name: "machete" }, .{ name: "canoe paddle" }])?
let (rope, created) = Weapon.objects().filter { w => w.name.eq("rope") }.get_or_create(.{ name: "rope" })?
let loud = Incident.objects().filter { i => i.screams.gte(10) }.all()?
let theirs = robin.incidents().limit(5).all()?
incident.save()?
incident.delete()?
```

- **It's what Blood does.** Blood's own `sql.Table` derive writes `User.insert(User { .. })`, `User.find(1)`, `User.update(u)` and `User.delete(id)` onto the type, and its reference says constructors are called on the type's name.
- **C loses the short literal.** `hemorm.create(.{ .. })` doesn't compile, and neither does `hemorm.bulk_create([Weapon { .. }, Weapon { .. }])`. That one needs `bulk_create<Weapon>(..)`.
- **C is still there.** The derive calls `hemorm.create`, `hemorm.save` and `hemorm.delete`. Keep them public for code that takes any model. `djugular.specimens.create(row)` is that kind of function, so it's consistent as it is.
- **A isn't worth it.** A third type parameter does it without copying any method, but it lands in every named query's signature, Blood has no alias to hide it, and its errors are a bare `type_mismatch`.
- **`objects()` has to exist under some name.** `query<Weapon>()` can't find `Weapon.Fields`, so the derive must write each model's start. Keep Django's name: it's what a Django person types first.

**Name clashes:** the derive takes 10 names instead of 8. Your own `Incident.create` is a `duplicate_definition` that points at the `@derive` line, so a constructor of yours needs another name, like `djugular.auth.create_user`. Fields named `create`, `save`, `key`, `model`, `objects`, `delete` or `fields` are fine.

**Finding it:** `Incident.` lists it. `Incident.objects().create(..)` gets ``no method `.create` on `hemorm.QuerySet<..>` ``. After a `filter` with a block the message is only `dot_call: create`, so keep the draft's "A query can't create a row" paragraph.

**Consistency:** `save` and `delete` stay methods. `Weapon { .. }.create()?` compiles too; leave it undocumented.

## 1. What `objects` is for in Django

| Job | Verdict |
|---|---|
| Keep table-level calls off instances | Python. In Blood any function whose first argument is the type is a method, so `robin.create()` compiles. On a saved row it fails with `IntegrityError` |
| Keep its names apart from field names | Python. Blood keeps fields and functions apart already |
| Custom managers, `get_queryset`, several managers, `_base_manager` | Legacy. Named queries and layers do this |
| `robin.incident_set.create(..)` fills in the foreign key | Not needed. The compiler demands `reporter` |
| No `objects.delete()`: you must write `.all().delete()` | Worth having, and missing. See 4 |
| One obvious place to start a query | Worth having, and required |

## 3. The case against

The derive's names cost every model, and nobody can opt out or override one. B adds two and invites more (get by id, say). C costs no names, is documented once, and matches `hemorm.atomic`, `specimens.create` and Artery. B also leaves three spellings of one thing.

I'd change my mind if:

- **You expect more model-level verbs.** Then stop the derive at 8 names and make them all C.
- **`.{ .. }` reads as noise to you.** Then B's only edge is autocomplete.
- **A foreign key can be left blank and filled in by a relation,** as Artery's `User.posts()` could. Then creating through a relation has a job, and `create` belongs there, with A's type parameter.

## 4. Settle in the same change

1. **`Incident.objects().delete()?` empties the table,** and `update` has the same reach. Django kept `delete` off the manager on purpose. Refuse both when the query has no condition, unless it asks with a word of its own (`everything()` is taken).
2. **`get_or_create`'s filter and row are unrelated.** If they disagree, it makes a new row on every call. With no filter it's `MultipleObjectsReturned`. Refuse a query with no filter, and check the new row against the filter.
3. **`save` writes every column,** so the later of two saves undoes the earlier one's change to another field. Say so, and point at `update { .. }`. Say too that `create` always inserts: Django's `force_insert` and "update, else insert" are already gone.
4. **A deleted row is still usable.** A second `delete` is silent and `save` fails with `DoesNotExist`. With `move row`, using it afterwards doesn't compile.

## 5. Tested, and not

Tested on Blood 0.0.21 in a copy of the prototype, with `blood check` and `blood test -k advice` on SQLite in memory:

- The create, save and delete forms above, and fields named after the derive's functions.
- The `duplicate_definition`, both `dot_call` messages, and the two C forms that don't compile.
- `query<Weapon>()` ("takes 2 type arguments"), the third type parameter, and that `type X = ..` is refused.
- `create` on a saved row, a table-wide `delete`, both `get_or_create` cases, the lost update, and `delete` twice then `save`.
- Use after a `move` delete: `moved here`.

Read, not run: Blood's `sql.Table` derive, its README and its reference.

Not tested: the named query, PostgreSQL, an editor's autocomplete, A as a separate type, and the stubs check on the draft docs. The Django facts are from memory.
