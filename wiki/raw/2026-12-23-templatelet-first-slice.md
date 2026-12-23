# What building templatelet's first slice found

Notes by an agent on 2026-12-23, from writing templatelet with Blood 0.0.19 on macOS and comparing it with Django 6.1.4.

## Results from Django

The agent wrote 112 templates, ran them through Django 6.1.4 in a temporary folder outside the project, and saved what Django gave: the output, or the error's message and line. 107 are in `templatelet/cases/django.json`. The context was Django's default, with `USE_I18N` and `USE_TZ` off.

On templatelet's first run, 101 of 108 matched. The misses were a missing filter argument inside `{% if %}` (twice), the wording of three errors, a float that only differs with localization off, and `{% extends %}` inside a block.

Five were left out of the file, and are tested in Blood with templatelet's own wording:

| Template | Django | templatelet |
|---|---|---|
| `{{ block.super }}` with no parent | "'BlockNode' object has no attribute 'context'. Did you use {{ block.super }} in a base template?" | Says the template doesn't extend another |
| `{% load nope %}`, and `{% load a from nope %}` | Lists every library there is | Only says `nope` isn't one |
| `{% extends %}` inside a block | Complains about the `endblock` | Says `extends` must come first |
| `{{ a\|default:gone.x }}` | The message prints the whole context | Names the variable |

Names set with `{% tag as name %}` were compared separately, in 11 templates. `{% if %}` and `{% autoescape %}` don't open a scope. `{% for x in l %}` opens one for the whole loop, so a name set in one round is there in the next. `{% for x, y in l %}` doesn't keep it.

## Blood

| Tried | Result |
|---|---|
| Cloning a struct that holds a list of function pointers | Refused: the copy counts as borrowing from the original |
| Copying one function pointer out of such a list into a result marked `from {}` | Refused, for the same reason |
| Keeping names in the parsed template, and running the filter in the layer that owns the library | Works |
| Returning what a stored function pointer returns | Refused until it's cloned |
| Calling a `priv` method from another file in its package | Refused: "no method". A `priv` function works |
| `blood run file.blood` with no package | Works, with files and processes. `main` can return a `u8` as its exit code |
| Three templates that extend each other, passed down as views | Works, with no copying |

## Speed

A loop over 20,000 rows, with an `if`, a loop counter and a filter in each, took 15 ms with `--release`, for 489 KB of output. It was run once, on the agent's machine.
