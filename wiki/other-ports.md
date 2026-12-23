# Other ports

Frameworks ported to Blood or to a similar language, and what each one chose. They're references: djugular has adopted [testing against saved results](testing-against-django.md) and [Jinja for templates](parts/templatelet.md#direction), and nothing else here.

| | hemorm's job | bloodline's job | templatelet's job |
|---|---|---|---|
| [Laravel for Rust](#laravel-for-rust-and-go) | Structs with typed columns | Forward-only, written by hand | Jinja syntax, through MiniJinja |
| [Artery](#artery) | Structs on Blood's `sql` | Forward-only, on `sql.migrate` | None: Inertia pages instead |
| [Django Rusty Templates](#django-rusty-templates) | – | – | Django's own syntax |

Neither framework finds model changes and writes the migration for you, as Django does.

## Laravel Blood

It may exist, but there's no public code. On 2026-12-22 Taylor Otwell posted a Laravel welcome page reading "Laravel Blood v0.1.0" as the "First full-stack web framework written in Blood". A post about 40 minutes earlier shows what looks like a coding agent's session, titled "BLARAVEL" and "Probing Blood handler and middleware shapes" ([posts](raw/2026-12-22-otwell-laravel-blood.md)). On 2026-12-23 there was no such repository in Laravel's GitHub organization and no page for it on laravel.com.

Josh assumes it has [Inertia](parts/inertia.md), as the other two do. That fits, but [nothing public says so](raw/2026-12-23-inertia.md#laravel-blood).

## Laravel for Rust and Go

Laravel's official Rust and Go frameworks. The notes here are on the Rust one, except for Inertia. It keeps Laravel's concepts and drops the PHP API ([notes and links](raw/2026-12-22-laravel-rust.md)).

- **Models** are structs. `Post::votes.gt(100)` is checked when it compiles, and relationships are never loaded behind your back.
- **Migrations** are functions run once, in order, with no way back.
- **Templates** use Jinja syntax rather than Blade, Laravel's own. [djugular does too](parts/templatelet.md#direction).
- **Tests** compare against results saved from PHP Laravel.
- **Inertia** is built into both, and new projects start with React ([notes](raw/2026-12-23-inertia.md#laravels-two-ports)). This is what Josh wants djugular [to do too](parts/inertia.md).

## Artery

A framework in Blood ported from AdonisJS, by Davide Carvalho, published on 2026-12-23 ([porting playbook](raw/2026-12-23-artery-porting-playbook.md), [ORM](raw/2026-12-23-artery-orm.md)). It shows that an ORM on Blood's `sql` package works. The playbook's first rule is the one djugular agreed to: idiomatic Blood, not transliterated source.

It calls itself "batteries-included" and is named after a blood vessel, so it's close to djugular's "arteries included" in both name and pitch.

It answers with [Inertia pages](raw/2026-12-23-inertia.md#artery) and has no template language. That package is the closest thing to [djugular's](parts/inertia.md#in-other-ports).

## Django Rusty Templates

Django's template language in Rust, running inside Python as a Django template backend ([notes and links](raw/2026-12-23-django-rusty-templates.md)). It aims for identical output and lists the cases where it won't match. Its [AI policy](raw/2026-12-23-django-rusty-templates.md#contributions) limits LLM use in contributions to it, so read that before sending anything upstream.

### Django Rusty Templates (Agentic)

Jeff Triplett's fork, written with agents and much further along ([notes and links](raw/2026-12-21-django-rusty-templates-agentic.md)). It says it covers every built-in tag and filter, and it runs Django's own template, admin, forms and contrib tests with its engine swapped in.

Most of it works with live Python objects, which djugular won't have. The useful part is a small separate core that takes JSON, [tested against saved cases](testing-against-django.md#who-else-does-this). templatelet started from what it covers, before [moving to Jinja](parts/templatelet.md#direction). Unlike the original, it [welcomes work done with agents](raw/2026-12-21-django-rusty-templates-agentic.md#contributions).
