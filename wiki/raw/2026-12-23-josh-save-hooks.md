# Josh on before_save and after_save

Said in a Claude Code session on 2026-12-23, once hemorm was built.

## Josh

> before_save, after_save -- let's think about this

The agent tested what Blood allows. A trait's function can fail, but Blood refuses one that needs a service: "traits are strictly pure — use a `service` and `layer` for capability-bearing operations". It proposed that `before_save` stays on the model and can refuse a row, that there's no `after_save`, and that a layer can read the rows a query added or changed, with `answer.created()` and `answer.saved()`. It asked whether that split felt right.

> yes, that split feels right, docs first then the code
