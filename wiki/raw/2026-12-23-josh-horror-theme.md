# Josh on the horror theme

Said in the same Claude Code session as [Josh on getting results from Django](2026-12-23-josh-django-results.md), on 2026-12-23. The agent's replies are shortened to the parts Josh was answering.

## Josh, on the docs

> before then i want to take a pass on the public docs and the names planned and the examples. blood lang and the creators and projects really lean into the horror aspect of the name of the language (WRITTEN IN *BLOOD*, how could you not).. i want to play with that.. instead of the Polls tutorial, something else. all the docs needs to have that bent, within reason. first look at the blood-lang.org website and the repo, see how far they push it.

## What the agent found

- **[blood-lang.org](https://blood-lang.org):** black and red, a dripping logo and ink-splatter highlights. The text is straight.
- **[The Blood repository](https://github.com/anomalyco/blood):** no jokes found. Its [naming guide](https://github.com/anomalyco/blood/blob/dev/docs/lexicon.md) says "Blood's domain vocabulary is open. Its operation vocabulary is closed."
- **Its makers' other projects:** [thorn](https://github.com/anomalyco/thorn) and [casket](https://github.com/anomalyco/casket). They joke in posts on X: "blood for the blood god", "agents crave blood".
- **Other people's projects:** [batatui](https://github.com/orhun/batatui), whose demo is about Dracula, [awesome-blood](https://github.com/Ucok23/awesome-blood) with a "donor screening guide", and [bloodline](https://github.com/evalexpr/bloodline), which replays Git history and shares a name with djugular's migrations.

## The agent's first proposal

Vampire comedy, not gore, with a listings site for lairs as the tutorial. It also proposed:

> - **Jokes go in** the examples, sample data, page intros and the tutorial.
> - **They stay out of** function names, settings, error messages, warnings and security advice.
> - **Each sentence still has to work** for someone who misses the joke.

> - **Keep `hemorm`, `templatelet` and `bloodline`.**
> - **Rename `forms` to `intake`,** as in a hospital intake form. It's the only other separate package.
> - **Leave `djugular.admin`, `auth`, `tasks` and the rest plain,** because people will search for those words.
> - **Call the debug error page "the autopsy".**

## Josh

> i don't want it vampire themed

## The agent's second proposal

It suggested a site for deals with the devil, and two others:

> - **A summer camp from a slasher film:** counselors log incidents, and campers go from "here" to "missing". It's the funniest, but also the closest to gore.
> - **A register of hauntings:** people report ghosts and others add sightings.

## Josh

> summer camp
>
> intake could be good, but i mean hospital forms make sense too? could workshop this too
>
> love debug -> autopsy
