# Cases

Templates, what goes into them, and what Django renders. `blood test` checks that templatelet does the same.

- `parity.json` and `catalog.json` are from [Django Rusty Templates (Agentic)](https://github.com/jefftriplett/django-rusty-templates-agentic/tree/1e340531971dc12b6ff3f87f0b7f08e2d40ba64f/dtl-browser), unchanged and under [its license](LICENSE).
- `suite.json` was recorded from Django 6.1.4's own template tests, so it's under [Django's license](../../../LICENSE-django). Each case has the `test` it came from. The count of cases that need a tag or filter templatelet doesn't have yet is in [suite_tests.blood](../suite_tests.blood), and goes down as they're built.
- `django.json` was written for templatelet, and its results come from Django 6.1.4. A case has the output it `expected`, the syntax `error`, or the name of the `missing` template.

In `suite.json`, a value that JSON has no type for is an object with one key: `{"$safe": "<b>"}` for safe text, and `{"$date": …}`, `{"$datetime": …}` or `{"$time": …}` in ISO format. `autoescape` and `string_if_invalid` are only there when they aren't the default.
