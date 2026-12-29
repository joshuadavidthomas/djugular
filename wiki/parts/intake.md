# intake

Forms: Django's `forms` and `ModelForm`, plus format-agnostic schemas (`intake.Schema`) for [APIs](../../docs/api.md#formats).

## In the framework today

Built, including [`djugular.intake.Schema`](../../docs/api.md#formats) (JSON, MessagePack, CBOR, NDJSON, query coercion, single-pass multi-error validation, and `SchemaSpec` IR); only uploads remain unbuilt. It's in [src/djugular.intake/](../../src/djugular.intake).

- **Its HTML and its judgement are checked against Django 6.1.4,** with [saved cases](../testing-against-django.md#in-the-framework-today): one form in six states, and 224 values. It differs on five values, for a port that doesn't exist, a number that's too big, and what only Python reads as a number.
- **A date and time gets the browser's picker,** `datetime-local`, where Django has a plain text box. That's an agent's choice.
- **`clean` doesn't touch the database,** so `unique` fields have `clean_unique` and `clean_with`. Django's `ModelForm` does it all in one call. `row` says which row is being changed, or every row would clash with itself.
- **The `unique` check looks past layers that hide rows,** because the database will too.
- **An error for a name that isn't a field** is shown at the top of the form, so a typing mistake can't lose it.

## What Blood changes

An agent's proposals, from [two models' advice](../sources/2026-12-23-model-advice.md):

- **Its own derive.** Blood's form parsing [answers 400](../raw/2026-12-23-advice-astra.md#3-forms-and-validation) before a view runs, so a form couldn't be shown again with its errors. `intake.Form` reads the raw values instead.
- **`clean` gives the struct or nothing.** Django lets you read `cleaned_data` without calling `is_valid`; here you can't.
- **A form for a model is a separate struct.** `.model(Incident.model())` fills in labels and limits from fields with the same names. Fields are written twice, but a new field on the model is never open to the public by accident, and the names are checked when it compiles.
- **Checks that use the database** go in a block passed to `clean_with`, because a trait's function can't use a service.

## Open

- **A name in the form that isn't in the model:** nothing connects the two structs until the program runs. Should `check` report it?
- **Many-to-many fields:** a form can't pick several rows, because the docs have no widget for it. Django has `ModelMultipleChoiceField`.
- **Formsets:** the admin needs rows of forms for its inlines, and the docs don't offer them to anyone else.
