# Stubs

The API in [the docs](../../docs/README.md), with nothing behind it. Every type and function the docs use is declared here, except [templatelet's](../templatelet), which is real, so Blood can check that the examples compile and fit together. Queries find nothing, and passwords aren't hashed.

After changing the README or docs, run:

```sh
blood run src/stubs/check.blood
```

It copies each example into a package in `src/stubs/build/` and runs `blood check`. The top of each generated example says which page and line it came from. If a page uses a new model or view without defining it, add it to [fill_in.blood](fill_in.blood).

`blood test` tests the stubs themselves. The docs' own tests mostly fail when run, because the stubs do nothing.

The stubs were written for Blood 0.0.19. As each real package is built, delete its stub and check the docs against the real one.
