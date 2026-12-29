# Doc example checker (`tools/doctest/`)

Checks that every Blood example in the README and `docs/` compiles against the real djugular packages:

```sh
blood run tools/doctest/check.blood
```

It copies the real packages (`djugular.templatelet`, `djugular.hemorm`, `djugular.intake`, `djugular.env`, `djugular.bloodline`, `djugular`, `djugular.storage`, `djugular.files`, `djugular.morgue`, `djugular.feeds`, `djugular.specimens`, `djugular.lambda`, `djugular.edge`, `djugular.deploy`, `djugular.bloodbank`, `djugular.tourniquet`, `djugular.coroner`, `djugular.vitals`, `djugular.drip`, `djugular.cache`, `djugular.ribosome`, `djugular.api`, `djugular.vite`, `djugular.inertia`, `djugular.pulse`, `djugular.capillary`, `djugular.auth`, `djugular.auth.social`, `djugular.auth.mfa`) into `tools/doctest/build/`, wraps each page's code blocks (filling in shared Camp Redwater sample models from [fill_in.blood](fill_in.blood)), runs `blood check` on all of them, and runs the helper tests in `tools/doctest/tests/`.

All framework parts are now built against the real packages; `tools/doctest/djugular/djugular.blood` only holds the tiny `djugular.ask` doc-example helper.
