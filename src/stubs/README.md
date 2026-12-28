# Doc example checker (`src/stubs/`)

Checks that every Blood example in the README and `docs/` compiles against the real djugular packages:

```sh
blood run src/stubs/check.blood
```

It copies the real packages (`templatelet`, `hemorm`, `intake`, `bloodline`, `djugular`) into `src/stubs/build/`, wraps each page's code blocks (filling in shared Camp Redwater sample models from [fill_in.blood](fill_in.blood)), runs `blood check` on all of them, and runs the helper tests in `src/stubs/tests/`.

All framework parts are now built against the real packages; `src/stubs/djugular/djugular.blood` only holds the tiny `djugular.ask` doc-example helper.
