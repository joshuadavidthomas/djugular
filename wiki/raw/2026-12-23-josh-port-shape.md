# Josh on the shape of the port

Said in the same Claude Code session as [Josh on porting Django to Blood](2026-12-23-josh-porting-django.md), on 2026-12-23. After the wiki asked how close the port should be, Josh asked the agent to look at Laravel Blood:

> look up Laravel Blood, see how they ported Laravel to Blood

While the agent was looking, Josh sent this, which is about someone else's post rather than djugular:

> **Taylor Otwell** (Laravel's creator) teased what he called the ["first full-stack web framework written in Blood"](https://x.com/taylorotwell/status/2135507398039106009) yesterday, retweeted by `@blood_lang`.

## The agent's proposal

> **My recommendation:** keep Django's design, give it an API that suits Blood, and test it against saved results from real Django. Start with templatelet, because Django's template language doesn't depend on Python syntax much, so it can stay very close to the original.
>
> Does that match what you want? If so, I'll record it in the wiki as your decision, with this research as a source.

## Josh

> yes, record it in the wiki, make sure we have all the sources and pages we need, references, etc
