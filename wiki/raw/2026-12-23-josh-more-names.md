# Josh on more names

Said in the same Claude Code session as [Josh on going darker, and on intake](2026-12-23-josh-dark-and-intake.md), on 2026-12-23. The agent's replies are shortened to the parts Josh was answering.

## Josh

> okay, any other thing in the framework we could play with the naming? blood adjacent?

## The agent's first proposal

> **I'd use these:**
>
> | Name | For | Why it fits |
> |---|---|---|
> | **drip** | Background tasks: `djugular.drip.enqueue(..)` | An IV drip delivers a little at a time, in the background, which is what a queue does |
> | **vitals** | A debug toolbar: queries, timings and cache hits for each page | You check vitals while the page is alive, and the autopsy is for afterwards |
> | **specimens** | Making sample rows for tests, like factory_boy: `Incident.specimen()` | It's what a lab calls a sample |
> | **next of kin** | The `admins` setting, in the docs' wording only | They're the people who get told when something dies in production |

> **Funny, but I'd hold off:**
> - **clot**, for the cache: a clot does build up and stay put, but it's also the thing you don't want in your arteries.
> - **exsanguinate**, for `flush`: it does empty the whole database, but `flush` already works as a joke.
> - **transfusion**, for `loaddata`: it's a good fit, but people will look for `loaddata`. It could be the title of that docs section.
> - **the morgue**, for the admin: it goes with the autopsy, but the admin is the feature people will search for most.
>
> **I'd leave these plain:** auth, sessions, middleware, views, settings and anything to do with security.
>
> Releases could also be named after **blood types**, starting with O negative because anyone can take it.

## Josh

> i mean, "admin is the feature people will search for the most" as if we can't use one word and call it the admin?

## The agent's second proposal

> You're right, that was a weak reason. The docs already say "hemorm, the ORM" and "bloodline, migrations", so "**morgue**, the admin" works the same way, and anyone searching for "admin" still finds it.

> - **In code:** `djugular.morgue.ModelAdmin`, `djugular.morgue.app()` and `djugular.morgue.action("Blame raccoons", ..)`. `ModelAdmin`, `list_display` and the other options keep Django's names, so what people know still carries over.
> - **In the docs:** `docs/morgue.md`, titled "The admin", just as `intake.md` is titled "Forms".
> - **For the people using it:** still `/admin/`, and the pages keep the usual admin wording.

> That argument knocks out my "people will search for it" objection everywhere, so the only test left is whether the name describes the job. By that test **morgue**, **drip**, **vitals** and **specimens** are in. **clot** is still out, because it's what goes wrong with a cache. Auth and anything else to do with security stay plain, because nobody should have to decode a joke there.
>
> Want me to put all four in the docs? `morgue` and `drip` are renames, while `vitals` and `specimens` each need a new page.

## Josh

> yes, put all four in the docs
