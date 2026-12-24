# GPT 6.3 Astra's review of djugular

Written on 2026-12-23 by GPT 6.3 Astra, one of three models that reviewed djugular's docs, planned API and use of Blood when [Josh asked for it](2026-12-23-josh-review-and-plan.md#the-review). It read commit `40bbe00e`, with Blood 0.0.19. Its first run was stopped by its provider's filter, and this is the second. The text is unchanged, except that links to files on the reviewer's computer are now plain text.

**Verdict.** djugular already feels like a Blood framework that a Django developer could learn quickly. Its best ideas are the typed query language, explicit loading of relationships, and interchangeable service implementations. The biggest risk is losing those guarantees where independently designed parts meet, especially transactions, model metadata and HTTP error handling.

I reviewed `40bbe00e` against Blood 0.0.19. Below, **Blood** refers to the supplied language source. All probes ran in an isolated copy.

## Findings, in priority order

### 1. Establish transaction ownership before adding concurrency

**Verified architecture, likely PostgreSQL correctness bug. High cost, much higher later.**

manage.blood:65–70 uses `http.serve_with`. Its reactor dispatches application handlers synchronously (Blood `pkg/http/server/app_service.blood:341–349,757–790`). A slow database query holds up other requests on that reactor.

Both database layers hold one connection and a transaction depth behind a mutex acquired **per query** (postgres.blood:16–28, sqlite.blood:34–40). That works for serial requests. Sharing that state across workers would let one request's statements enter another's transaction.

There is also a present-day issue. PostgreSQL commit discards the command tag and never checks transaction status (`postgres.blood:52–80`). Catch a failed statement inside `atomic`, let the block succeed, and a server-reported rollback could appear successful. Blood's own `pkg/sql/pg/pool.blood:1015–1035` explicitly checks both.

Keep `hemorm.Db` as the semantic query interface. Prototype a `sql.Db` execution adapter beneath it. Blood already has pooled PostgreSQL connections, SQLite readers, linear transaction handles and savepoints (`pkg/sql/pg/README.md:66–70`, `pkg/sql/sqlite/README.md:36–40`, `pkg/sql/tx.blood:15–30,68–93`). Preserve the pleasant `atomic` API if possible. Hide the public unscoped `begin`, `commit` and `rollback`.

Then investigate `WorkerHandler` and `WorkerPool`. This requires deliberate service wiring because workers require shareable dependencies (Blood `pkg/http/server/worker.blood:68–92`, `docs/guide/concurrency.md:16`). Document the current serving limitation now.

### 2. SQLite migrations can commit broken relationships

**Verified. Small fix.**

bloodline/commands.blood:243–270 disables foreign keys during a rebuild, then checks only tables belonging to the migrating app.

My two-app probe, lines 68–87, rebuilt `a.Cabin` and deleted its row in the same migration. `b.Camper` referenced that cabin. Migration succeeded. The parent query printed `[]` and the child query printed `[[Val.Int { value: 1 }]]`.

That contradicts bloodline.md:139, even though the advice to separate data migrations is sound. Check every affected referencing table before committing. Add this case alongside the existing same-app regression test.

### 3. Preserve field identity and nullability through the whole API

**Verified. Medium cost now, expensive after morgue ships.**

The model derive:167–185 unwraps `Option<T>` when generating `Field<M,V>`. Consequently, `.clear()` compiles on a required field. My probe got `IntegrityError`. Projecting an optional column containing `NULL` produced `DatabaseError` (queryset.blood:125–130).

Keep plain values for comparisons, but encode nullability in a distinct field handle or generic parameter. Expose `clear` only on nullable fields and return `Vec<Option<T>>` when projecting one.

Meanwhile, Field.name:9–16 splits a comma-separated string of SQL columns on every lookup. `Article.fields().author.name()` printed `author_id`. Forms match logical field names. The planned admin:44–59 immediately converts handles to strings, losing the owning model too.

Generate separate logical names and SQL columns. Keep admin configuration typed until registration. Replace runtime string classifications with enums where practical. Blood's `docs/blood-style.md:50–64` recommends deriving repeated facts and representing valid states directly.

### 4. Database middleware cannot reliably distinguish saves from updates

**Verified. Small fix.**

sql.blood:43–48,382–383 infers a save from the shape of the query. My observing layer printed `1` saved row for `.filter { t => t.id.eq(id) }.update(...)`, then `0` for an update by title.

Both calls were queryset updates. hemorm.md:419 promises neither triggers `saved()`.

Give `Query` explicit write intent, such as `.Save` and `.Update`. A notification or history layer must behave consistently when somebody changes a filter or default ordering.

### 5. Make typed request parameters and mounted URLs the ordinary path

**Verified. Low cost.**

Camp manually reads `q` and constructs its redirect with a literal `/camp/` (views.blood:36,56). The framework already supports a better API.

```blood
@http.get(path: "/search")
@http.query_params(q)
@http.last_wins(q)
fn search(q: Option<str>) -> http.Response
```

My probe returned `last` for repeated `q` and generated `/search?q=x%20y`. Blood documents these bindings in `pkg/http/app/api.blood:69–80`.

Likewise, replace the literal redirect with:

```blood
djugular.redirect(Site.Url {}.camp(Incidents.Url {}.detail(filed.id)))
```

My probe generated `/camp/incidents/42/` and `/camp/` for the index. Teach this first. Retain `Request.get` for genuinely dynamic input.

The repetitive `Request.Of` → `handle` → `finish` mount sequence deserves a generated default, with handwritten mounts available for custom layers.

### 6. Separate HTML error presentation from failure conversion

**Verified. Medium cost before JSON and Inertia.**

pages.blood:18–23 treats every 400 or 404 problem response as an unfinished HTML page. My probe passed `http.problem(404, "gone")` through `finish` and got `text/html; charset=utf-8` with body `mine`.

Choose error presentation at the mount or endpoint. Preserve deliberate responses. Keep `Failure` for custom domain errors, and avoid flattening template failures into `.Broken` strings earlier than necessary.

The Views derive:65–95 rewrites calls inside Blood's generated expression graph. Isolate that adapter and test its contract on every compiler upgrade. The planned JSON validation must integrate before Blood's standard decoder, which already answers with one 422 on failure (`pkg/http/app/routes.blood:1039–1056`). Its built-in OpenAPI output is also summary-only (`pkg/http/app/api.blood:149–175`).

### 7. Rendering repeatedly copies the entire context

**Verified by measurement. Small fix.**

response.blood:5–10 rebuilds and clones all accumulated entries for every incoming field.

I measured a warmed render of `{{ f0 }}` with 80 string fields and no shared values using `std.perf.heap_bytes()` (Blood `std/perf.blood:12–13`). It allocated **1,030,032 bytes**. Changing just the merge to move the view's entries and append missing shared ones reduced that to **27,336 bytes**, with identical output. This measures allocations, not latency.

Also index prefetched relationships by owner once. queryset.blood:63–66 scans every returned relationship for every parent.

### 8. Tighten form validation and effects

**Verified. Low to medium cost.**

An `i16` field with `max: 50000` accepted `40000` through validation, then `clean()` returned `.None` with **no errors**. form.blood:244–249 replaces intrinsic bounds with configured ones. Intersect the bounds or reject incompatible attributes during derivation. Enforce the invariant that invalid forms explain why.

`clean_with` also always requires `hemorm.Db` and performs uniqueness checks, even for a pure cross-field check. Separate callback validation from database validation. Blood can forward callback failures through `fails E` (compiler reference:339–348).

Keep `Web` convenient at the view boundary. Narrow helpers such as `paginate` to their actual services.

### 9. Other verified discrepancies

All inexpensive to fix.

- Pagination:19–29 counts a sliced query, then overwrites its bounds. My `.offset(1).limit(1)` probe reported count `1` and returned `[A, B, C]`. Compose slices or reject them.
- Template docs:45 promise `reporter_id` always works. Optional foreign keys omit it (`derive.blood:188–192`). A populated optional author rendered a blank `author_id`.
- Passing a model directly as the template root silently loses its fields. Both renderers printed `title:` for a model titled `Test`. Accept `.Row` roots or require a distinct root-context trait. Correct the email example:22.
- Specimens:16,60–61 overpromise uniqueness, lengths and kinds. A five-character field produced `title 1`. The string sampler receives only name and number.
- Views:102 says all ORM failures become 500. `Refused` becomes 403. The action history requires unbuilt vitals.

## What to keep

- Typed, composable queries and explicit relationship loads. These improve on Django substantially.
- `atomic` forwarding application failures, nested savepoints, and explicit database middleware.
- Separate form input structs and successful typed output. Avoid Django's implicit model assignment.
- Ordinary Blood tests, in-memory providers, real migration tests, and the imported template compatibility suites. Add seeded slice, validation and migration invariants using Blood `docs/guide/testing.md:10–14,46–57`.
- The ordinary service/layer split. Some repetition is worthwhile. Implementations can already narrow declared failure sets, as my signature probe confirmed.

## My three changes, in order

1. **Make transaction ownership and commit outcomes reliable**, including cross-app migration checks.
2. **Preserve typed field metadata and explicit write intent** before building the admin.
3. **Define the request and error boundary** before adding JSON, Inertia or concurrent serving.

## Limits

I did not run live PostgreSQL, network load tests or the complete repository test suite. I reviewed the relevant Blood implementation and reference paths, rather than the entire compiler. I excluded security assessment and stub implementations, did not open the wiki, and left the checkout unchanged.
