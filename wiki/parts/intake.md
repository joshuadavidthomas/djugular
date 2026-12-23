# intake

Forms: Django's `forms` and `ModelForm`. In the draft for [JSON APIs](../../docs/api.md#check-what-comes-in), also the checking of JSON.

## In the framework today

Nothing is built yet. [docs/intake.md](../../docs/intake.md) drafts the API.

## What Blood changes

An agent's proposals, from [two models' advice](../sources/2026-12-23-model-advice.md):

- **Its own derive.** Blood's form parsing [answers 400](../raw/2026-12-23-advice-astra.md#3-forms-and-validation) before a view runs, so a form couldn't be shown again with its errors. `intake.Form` reads the raw values instead.
- **`clean` gives the struct or nothing.** Django lets you read `cleaned_data` without calling `is_valid`; here you can't.
- **A form for a model is a separate struct.** `.model(Incident.model())` fills in labels and limits from fields with the same names. Fields are written twice, but a new field on the model is never open to the public by accident, and the names are checked when it compiles.
- **Checks that use the database** go in a block passed to `clean_with`, because a trait's function can't use a service.

## Open

- **Sharing its checks with JSON APIs:** lengths, ranges and kinds of text are the same for both. Proposed: [both in intake](../packages.md#serialization-and-checking), with a derive for each.
- **A name in the form that isn't in the model:** nothing connects the two structs until the program runs. Should `check` report it?
- **Formsets:** the admin needs rows of forms for its inlines, and the docs don't offer them to anyone else.
