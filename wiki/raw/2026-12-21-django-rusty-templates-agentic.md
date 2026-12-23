# Django Rusty Templates (Agentic), at commit 1e34053

A stub for [jefftriplett/django-rusty-templates-agentic](https://github.com/jefftriplett/django-rusty-templates-agentic), read at commit `1e340531971dc12b6ff3f87f0b7f08e2d40ba64f` (2026-12-21). BSD 3-Clause, "Copyright (c) Lily Foote and other contributors". Links go to that commit.

## What it is

From [README.md](https://github.com/jefftriplett/django-rusty-templates-agentic/blob/1e340531971dc12b6ff3f87f0b7f08e2d40ba64f/README.md):

> Django Rusty Templates (Agentic) is a fork of [Lily's Django Rusty Templates library](https://github.com/LilyFirefly/django-rusty-templates), an experimental reimplementation of Django's templating language in Rust. This fork began as an agentic attempt to try out the idea, exploring compatibility, performance, and shared server/browser templates.

It says all of Django's built-in tags and all 57 built-in filters are ported, along with the `i18n`, `l10n`, `tz`, `static`, `cache` and `humanize` libraries, and that "Every template that ships with `django.contrib` and `django.forms` compiles natively".

## The core without Python

[dtl-core](https://github.com/jefftriplett/django-rusty-templates-agentic/blob/1e340531971dc12b6ff3f87f0b7f08e2d40ba64f/dtl-core/README.md) is a parser and renderer "over JSON data", with "no PyO3, JavaScript or Django dependencies". It is one file of 977 lines, on top of the 5,830-line `dtl-lexer`. The rest of the engine, 33,448 lines in `src/`, works with live Python objects. (An agent's counts.)

The [subset it supports](https://github.com/jefftriplett/django-rusty-templates-agentic/blob/1e340531971dc12b6ff3f87f0b7f08e2d40ba64f/dtl-browser/README.md#supported-subset): text, comments, variables, autoescaping, literals, `if`, `for`, `include`, `extends` and `block`, and the filters `upper`, `lower`, `length`, `default`, `default_if_none`, `join`, `escape` and `safe`. An unsupported tag or filter fails when the template is added.

## Saved cases

[parity.json](https://github.com/jefftriplett/django-rusty-templates-agentic/blob/1e340531971dc12b6ff3f87f0b7f08e2d40ba64f/dtl-browser/tests/parity.json) holds 38 cases, and [the demo's catalog](https://github.com/jefftriplett/django-rusty-templates-agentic/blob/1e340531971dc12b6ff3f87f0b7f08e2d40ba64f/dtl-browser/demo/catalog.json) is a 39th. Each has a name, a template, any other templates it loads, a JSON context and the expected text:

```json
{"name": "escaping", "source": "{{ name }}", "context": {"name": "<&>\"'"}, "expected": "&lt;&amp;&gt;&quot;&#x27;"}
```

[check_django.py](https://github.com/jefftriplett/django-rusty-templates-agentic/blob/1e340531971dc12b6ff3f87f0b7f08e2d40ba64f/dtl-browser/tests/check_django.py) renders them with Django itself, and other tests with Rust, Python, Node and a browser. An agent ran check_django.py with Django 6.1.4 on 2026-12-23: "39 cases passed".

## Django's own tests

[run_django_test_suite.py](https://github.com/jefftriplett/django-rusty-templates-agentic/blob/1e340531971dc12b6ff3f87f0b7f08e2d40ba64f/scripts/run_django_test_suite.py) runs Django's unmodified tests with this engine swapped in: `template_tests`, `template_loader`, `admin_views` and 17 suites for forms and the contrib apps. The [filter and tag audit](https://github.com/jefftriplett/django-rusty-templates-agentic/blob/1e340531971dc12b6ff3f87f0b7f08e2d40ba64f/docs/filter-tag-audit.md) reports 4,794 passing on Django 6.1. An agent didn't rerun them.

## Where matching Django is hard

The README and [the audit](https://github.com/jefftriplett/django-rusty-templates-agentic/blob/1e340531971dc12b6ff3f87f0b7f08e2d40ba64f/docs/filter-tag-audit.md#stock-filters) list the inputs still handed to Django's Python code:

- 32 of the 57 filters have some. The other 25 have none.
- `title` for some Unicode letters; `urlize` for Unicode domains and email addresses.
- `striptags`, `truncatechars_html` and `truncatewords_html` for comments and badly formed HTML.
- `floatformat` above 200 digits, and `stringformat` beyond the common formats.
- `date` and `time` for unusual values and time zones.

[The changelog](https://github.com/jefftriplett/django-rusty-templates-agentic/blob/1e340531971dc12b6ff3f87f0b7f08e2d40ba64f/CHANGELOG.md) also records a security fix they had to follow: `truncatechars_html` has to escape text that ends exactly at its limit, as Django does from 5.2.18, 6.0.11 and 6.1.4.

## Contributions

[AI_POLICY.md](https://github.com/jefftriplett/django-rusty-templates-agentic/blob/1e340531971dc12b6ff3f87f0b7f08e2d40ba64f/AI_POLICY.md): the fork "welcomes AI-assisted and agentic development", within its license, and points to the original project's policy for Lily Foote's stance.
