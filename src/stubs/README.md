# Stubs

What [the docs](../../docs/README.md) describe and djugular doesn't have yet, with nothing behind it. The types and functions are declared so Blood can check that the docs' examples compile and fit together. Queries find nothing, and passwords aren't hashed.

After changing the README, the docs or the API, run:

```sh
blood run src/stubs/check.blood
```

It copies the real packages into `src/stubs/build/`, puts the stubs on top, and makes a package from each page's examples. Then it runs `blood check` on all of it, and tests the stubs. The top of each generated example says which page and line it came from. If a page uses a new model or view without defining it, add it to [fill_in.blood](fill_in.blood).

A stub file with the same name as a real one takes its place. Only [djugular/project.blood](djugular/project.blood) does, because the real `Settings` and `App` leave out what isn't built. As you build a part, delete its stub, and check the docs against the real thing.

The docs' own tests mostly fail when run, because the stubs do nothing.
