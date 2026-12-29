# Cases

What Django 6.1.4 does with forms. `blood test src/djugular.intake` compares intake with them.

- **`html.json`** is the HTML of one form with every kind of field: blank, filled in already, sent right, sent wrong, sent empty, and with errors of its own. The form is `Waiver` in [intake_tests.blood](../intake_tests.blood). Spaces between tags aren't compared.
- **`checks.json`** is what Django says about 224 emails, addresses, slugs and numbers, and what it makes of the ones it accepts. The values come from Django's own validator tests, with some added.

intake differs on five of the values, and [the test](../intake_tests.blood) says why.

The HTML and the wording are Django's, under [its license](../../../LICENSE-django). The project has no Python in it, so to make more cases, run Django somewhere else and save what it prints.
