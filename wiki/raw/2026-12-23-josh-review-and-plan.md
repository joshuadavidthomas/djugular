# Josh on the review, Blood's `sql` package and the plan

Said in a Claude Code session on 2026-12-23, after users and sessions were built.

## The review

> yes, move main and push, then let’s take a moment to take stock of planned api and whether we’re using Blood correctly. Maybe an outside review of the docs and planned API from gpt 6.3 astra high, fable 5.2 high, and gemini neon high. I ask because i showed astra in another chat and it said this:

What followed was Astra's reaction to Blood's website. The part about djugular:

> Actually, looking at its metaprogramming and service abstractions, I can see why you’d want to experiment with implementing Django’s ergonomics in it. There’s a genuinely interesting engineering exercise hiding underneath all the arterial spray.

And when the agent had the briefs ready:

> yes, push both commits and start the review

## The `sql` package

The agent reported that all three reviewers wanted Blood's `sql` package underneath hemorm. Earlier it had told Josh that hemorm could build on it, then used Blood's lower-level clients, and wrote that in the wiki without telling Josh.

> I’m sorry? Were we not... Doing that????????

## SQLite too

The agent then proposed moving PostgreSQL to `sql`, and keeping SQLite on the lower-level client with a pool of its own.

> Why can’t we move SQLite to it? Why would we pool against it? What about all the tricks from adam hill
>
> https://dev.to/adamghill/the-definitive-guide-to-using-django-with-sqlite-in-production-2e9b
>
> https://github.com/adamghill/dj-lite

## The double-check

The agent answered that SQLite could move after all, and that it had been wrong twice.

> please dear sweet baby jesus, get someone to double check your work. 6.3 astra and gemini neon, both high. damn. "i was wrong twice" does not give me confidence.

## The plan

Both checkers said yes, with changes. The agent proposed:

1. Upgrade to Blood 0.0.21.
2. Fix the bugs, each with a test. PostgreSQL's lost data gets fixed in step 3.
3. Move both databases to `sql`, still answering one request at a time.
4. Handle each request in one place.
5. Answer several requests at once, Neon's way.
6. Make fields keep their types.
7. Mail, then the admin.

"For steps 3 to 6, I'd show you the docs before writing code."

> Go for it, all of that
