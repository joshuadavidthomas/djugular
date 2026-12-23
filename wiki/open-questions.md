# Open questions

Everything unanswered across the project, and every contradiction, by area, with the pages it touches. Strike an item off by deleting it in the commit that answers it.

## The port

- **What else is in:** which parts of Django beyond the three named ones, and what they're called. → [What djugular is](what-djugular-is.md#open)
- **Which Django:** the version to follow. Proposed: 6.1.4 now, 6.2 LTS in April 2027. → [What djugular is](what-djugular-is.md#open)
- **Why Blood:** what made it the choice. → [What djugular is](what-djugular-is.md#open)
- **Django's license:** where its notice goes. Needed before the first saved test case. → [What djugular is](what-djugular-is.md#open), [Testing against Django](testing-against-django.md#open)
- **What follows templatelet:** hemorm, or enough HTTP to serve a page. → [Roadmap](roadmap.md#open)
- **Which Blood version to pin,** and how often to move. → [Blood](blood.md#open)

## templatelet

- **Calling methods:** whether `{{ user.get_full_name }}` works, and how. → [templatelet](parts/templatelet.md#open)
- **When templates compile:** while running, or also into the program. → [templatelet](parts/templatelet.md#open)
- **Python-only filters:** match `stringformat` and `pprint`, or leave them out. → [templatelet](parts/templatelet.md#open)

## hemorm

- **On Blood's `sql` package or not.** → [hemorm](parts/hemorm.md#open)
- **Lookup style:** typed columns, or closer to `title__contains`. → [hemorm](parts/hemorm.md#open)
- **Lazy relations:** an error, or a query. → [hemorm](parts/hemorm.md#open)

## bloodline

- **Reversing:** both ways, or only forward. → [bloodline](parts/bloodline.md#open)
- **What a migration file is:** Blood, SQL or data. → [bloodline](parts/bloodline.md#open)
- **Listing the models:** by hand, or by a tool. → [bloodline](parts/bloodline.md#open)
