# Which Django packages people use, collected on 2026-12-23

Two Django Developers Surveys and PyPI's download counts. The pages are too large to save, so these are the answers about packages.

## Django Developers Survey 2026

[Results](https://lp.jetbrains.com/django-developer-survey-2026/), from the Django Software Foundation and PyCharm. 3,468 responses, May to July 2026.

- **"What are your favorite third-party Django packages?"** In order, with no percentages given: Django REST framework, django-allauth, Django Debug Toolbar, Django Ninja, Celery.
- **"Which tools do you use to build APIs with Django?"** 73% Django REST Framework, 17% Django Ninja, 13% custom or homegrown, 9% GraphQL, 3% other, 11% "I don't build APIs".
- **"How do you serve static files in production?"** 50% nginx or Apache directly, 32% cloud storage and CDN, 31% WhiteNoise, 6% "Platform handles it".
- **"What JavaScript framework(s) do you use?"** 38% React, 34% htmx, 23% jQuery, 17% Vue. htmx was at 5% in 2021 and 24% in the 2025 report.
- **"How do you test your Django applications?"** 45% pytest, 43% unittest, 34% pytest-django.
- **"Which cache backend do you use?"** 53% Redis, 23% database, 22% local memory.
- **"Which Django's async features do you use?"** Of those who use any: 61% WebSockets, 51% Channels.

## Django Developers Survey 2025

[Results](https://lp.jetbrains.com/django-developer-survey-2025/). 4,655 responses, November 2024 to January 2025, before Django 6.0.

- **"What are your top five favorite third-party Django packages?"** 49% djangorestframework, 27% django-debug-toolbar, 26% django-celery, 19% django-cors-headers, 18% django-filter, 18% django-allauth, 15% pytest-django. The page cuts the list off there.
- **"Which packages would you like to see integrated into Django core?"** 52% django-cors, 41% django-environ, 38% django-extensions, 28% whitenoise, 19% dj-database-url, 12% django-csp, 22% other.
- **"Which task queue libraries do you use?"** 49% Celery, 7% RQ, 6% DjangoQ, 40% none.

## Downloads from PyPI

From [Top PyPI Packages](https://hugovk.github.io/top-pypi-packages/), updated 2026-12-01, which lists the 15,000 most downloaded packages in 30 days. Downloads count automated builds, and packages that another package pulls in, so they show what gets installed and not what people chose.

| Package | Rank | Downloads, millions |
|---|---|---|
| celery | 454 | 53.8 |
| django | 462 | 52.1 |
| djangorestframework | 678 | 29.4 |
| pytest-django | 714 | 27.3 |
| factory-boy | 770 | 24.6 |
| django-cors-headers | 799 | 22.6 |
| whitenoise | 868 | 19.3 |
| django-filter | 939 | 17.1 |
| drf-spectacular | 960 | 16.5 |
| django-extensions | 1,013 | 15.0 |
| django-stubs | 1,026 | 14.8 |
| django-storages | 1,027 | 14.8 |
| django-redis | 1,093 | 13.4 |
| dj-database-url | 1,302 | 9.8 |
| django-debug-toolbar | 1,324 | 9.5 |
| django-environ | 1,374 | 8.9 |
| djangorestframework-simplejwt | 1,430 | 8.1 |
| django-celery-beat | 1,483 | 7.7 |
| django-ipware | 1,537 | 7.2 |
| channels | 1,543 | 7.1 |
| django-allauth | 1,548 | 7.1 |
| django-oauth-toolkit | 1,593 | 6.7 |
| django-otp | 1,765 | 5.5 |
| django-simple-history | 1,801 | 5.4 |
| django-ninja | 1,816 | 5.3 |
| social-auth-app-django | 1,834 | 5.2 |
| django-axes | 1,906 | 4.9 |
| django-csp | 1,953 | 4.7 |
| django-model-utils | 1,954 | 4.7 |
| django-anymail | 2,191 | 3.8 |
| django-health-check | 2,264 | 3.6 |
| django-import-export | 2,494 | 3.0 |
| django-crispy-forms | 2,794 | 2.5 |
| django-hijack | 2,815 | 2.5 |
| django-silk | 2,859 | 2.4 |
| django-ratelimit | 2,866 | 2.4 |
| django-unfold | 3,076 | 2.1 |
| model-bakery | 3,113 | 2.0 |
| django-reversion | 3,224 | 1.9 |
| django-htmx | 3,246 | 1.9 |
| django-taggit | 3,321 | 1.8 |
| django-waffle | 3,366 | 1.7 |
| django-widget-tweaks | 3,535 | 1.6 |
| django-guardian | 4,249 | 1.1 |
| django-browser-reload | 4,801 | 0.8 |
| django-tasks | 4,968 | 0.8 |
| wagtail | 5,086 | 0.7 |
| django-template-partials | 7,465 | 0.3 |

## What Django has taken in

[Django 6.0's release notes](https://docs.djangoproject.com/en/6.0/releases/6.0/) list three things that had been packages: Content Security Policy support, template partials, with "a migration guide [...] if you're updating from the django-template-partials third-party package", and background tasks. Of the last: "Django handles task creation and queuing, but does not provide a worker mechanism to run tasks."

## Licenses

From each package's page on PyPI or GitHub. **BSD:** djangorestframework, django-debug-toolbar, celery, django-celery-beat, django-filter, django-storages, dj-database-url, drf-spectacular, django-redis, django-simple-history, django-import-export, django-taggit, django-guardian, django-model-utils, django-anymail, django-waffle, channels. **MIT:** django-allauth, django-cors-headers, django-extensions, whitenoise, django-environ, django-ninja, djangorestframework-simplejwt, factory_boy, django-crispy-forms, django-htmx, django-axes, django-health-check, django-widget-tweaks, django-unfold. **Unlicense:** django-otp.

## What Blood has

In [Blood's packages](https://github.com/anomalyco/blood/tree/dev/pkg) on the same day: `redis`, `jwt` ("early pre-alpha and unaudited"), `ratelimit`, `schedule`, `csv`, `config`, `otel` and `metrics`. Its `http` package has WebSockets, can answer CORS requests, and can write an OpenAPI document from a service's routes. There's nothing for OAuth or S3.
