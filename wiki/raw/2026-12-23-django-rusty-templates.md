# Django Rusty Templates, at commit 76a802c

A stub for [LilyFirefly/django-rusty-templates](https://github.com/LilyFirefly/django-rusty-templates), read at commit `76a802cdc18ef1a82d40287b7b46c546b5f74984` (2026-12-23). BSD 3-Clause. Links go to that commit.

## Goals

From [README.md](https://github.com/LilyFirefly/django-rusty-templates/blob/76a802cdc18ef1a82d40287b7b46c546b5f74984/README.md):

> Django Rusty Templates is an experimental reimplementation of Django's templating language in Rust.
>
> * 100% compatibility of rendered output. (But see Rendering Edge Cases below.)
> * Error reporting that is at least as useful as Django's errors.
> * Improved performance over Django's pure Python implementation.

## Rendering edge cases

> Occasionally it is possible to render internal state of the template engine. In these cases, matching Django's rendered output is often prohibitively complicated for little to no benefit.

The one case listed is `{% block foo %}{{ block }}{% endblock %}` with a `block` variable in the context: Django renders its internal block node, and this project renders the variable.

## How it's built and tested

It is a Python extension that plugs into Django as a template backend. [tests/test_django.py](https://github.com/LilyFirefly/django-rusty-templates/blob/76a802cdc18ef1a82d40287b7b46c546b5f74984/tests/test_django.py) renders the same template with both engines and compares each to the expected text. The lexer is its own crate, [dtl-lexer](https://github.com/LilyFirefly/django-rusty-templates/blob/76a802cdc18ef1a82d40287b7b46c546b5f74984/dtl-lexer), and Python-specific behavior sits in [src/python_compat.rs](https://github.com/LilyFirefly/django-rusty-templates/blob/76a802cdc18ef1a82d40287b7b46c546b5f74984/src/python_compat.rs).

## Contributions

[AI_POLICY.md](https://github.com/LilyFirefly/django-rusty-templates/blob/76a802cdc18ef1a82d40287b7b46c546b5f74984/AI_POLICY.md) restricts how LLMs may be used in contributions to that project.
