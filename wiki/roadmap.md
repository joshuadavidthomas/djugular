# Roadmap

What to build next. Update it in the same commit as the code.

## Now: templatelet

Josh agreed to start here ([source](sources/2026-12-23-josh-port-shape.md)). The steps are an agent's proposal:

- [ ] Settle where [Django's license](what-djugular-is.md#open) goes. The next steps copy templates out of Django's tests.
- [ ] Install Blood, pin its version, and set up the project so `blood test` runs.
- [ ] Write the script that [saves results from Django](testing-against-django.md#proposed-setup).
- [ ] Lexer and parser: text, `{{ }}`, `{% %}`, `{# #}`, and syntax errors with a line number.
- [ ] The [value type](parts/templatelet.md#what-blood-changes), variable lookups, autoescaping and the first few filters.
- [ ] `if`, `for`, `with` and `comment`.
- [ ] `include`, `extends` and `block`, with a file loader.
- [ ] The remaining built-in tags and filters. `url`, `csrf_token` and `csp_nonce_attr` wait for the parts of djugular they need.

## Later

hemorm and bloodline, in an order Josh hasn't set. bloodline compares models, so it needs at least hemorm's model definitions.

## Open

- **What follows templatelet:** hemorm, or enough HTTP to serve a page?
