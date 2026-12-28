# Josh: deployment and what's next (v2 horizon)

Remarks from a design conversation on 2026-12-28 after finishing the README's v1 feature list (`djugular.feeds`, security middleware, `bloodline` migration locking, and extra `hemorm` column types).

## Josh

- "do we have deployment captured as an idea?"
- "simple deploy would be good, eric's a mensch plus i've contributed to it (directly and indirectly as inpsiration for his plugin pivot)"
- "beyond that, we need to consider all the different targets we could have.. e.g. django doesn't do well on cloudflare style serverless platforms, but maybe we could close that gap.. in addition to the typical VPS/Fly.io things"
- "yes.. and i think deployment moves to the top of the list for me, as something that's a huge gap and pain for django (generally goes away if you have experience, but even then, can be a pain)"
