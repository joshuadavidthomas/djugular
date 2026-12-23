# How much of Django's template suite is plain data

An agent's measurement, run on 2026-12-23 with Django 6.1.4 on Python 3.13. It ran Django's own `template_tests` with a wrapper around `Engine.render_to_string` that noted each distinct template name and context, and whether every value in the context was plain data: `None`, booleans, numbers, strings, lists, tuples, and dicts with string keys.

## Result

| Context | Rendered | Raised an error | Total |
|---|---|---|---|
| Plain data | 700 | 76 | 776 |
| Holds other Python objects | 165 | 9 | 174 |
| Total | 865 | 85 | 950 |

The commonest other objects were `datetime` (70 contexts), then the tests' own helper classes such as `SomeClass` (20), `SafeClass` and `UnsafeClass` (12 each), and `date`, `time` and `QueryDict` (7 or 8 each).

## Limits

- Templates are told apart by name, so two tests that reuse a name with the same context count once.
- Only `Engine.render_to_string` is counted. Tests that call a filter function or build a `Template` directly aren't.
- Plain data only describes the input. A test may still check something Python-specific, such as an exception's type.

## Script

Run as `uv run --no-project --python 3.13 --with "django==6.1.4" --with jinja2 --with numpy --with tblib --with pytz python run_capture.py <django checkout>/tests out.json`.

```python
"""Run Django's template_tests, recording every Engine.render_to_string call."""
import json, sys, os, collections
tests = sys.argv[1]; out = sys.argv[2]
sys.path.insert(0, tests); os.chdir(tests)
from django.template.engine import Engine
from django.utils.safestring import SafeData
rows = {}; kinds = collections.Counter(); bad = collections.Counter()
orig = Engine.render_to_string
def plain(v):
    if v is None or type(v) in (bool, int, float, str): return True
    if isinstance(v, SafeData): return "safe"
    if type(v) in (list, tuple): return all(plain(x) for x in v)
    if type(v) is dict: return all(type(k) is str and plain(x) for k, x in v.items())
    return False
def why(v, acc):
    if plain(v): return
    if type(v) in (list, tuple):
        for x in v: why(x, acc)
    elif type(v) is dict:
        for k, x in v.items(): why(x, acc)
        if any(type(k) is not str for k in v): acc.add("non-str dict key")
    else: acc.add(type(v).__module__.split(".")[0] + "." + type(v).__name__)
def patched(self, template_name, context=None):
    ctx = context if context is not None else {}
    d = ctx.flatten() if hasattr(ctx, "flatten") else ctx
    ok = isinstance(d, dict) and all(plain(v) for v in d.values())
    test = os.environ.get("PYTEST_CURRENT_TEST", "")
    libs = bool(self.libraries)
    try:
        r = orig(self, template_name, context); res = ("ok", str(r))
        return r
    except Exception as e:
        res = ("error", type(e).__name__); raise
    finally:
        key = (str(template_name), repr(d)[:300], self.string_if_invalid, self.debug)
        if (template_name if isinstance(template_name, str) else str(template_name), repr(d)[:300]) not in rows:
            rows[(str(template_name), repr(d)[:300])] = (ok, res[0], libs)
            if not ok and isinstance(d, dict):
                acc = set()
                for v in d.values(): why(v, acc)
                for a in acc: bad[a] += 1
Engine.render_to_string = patched
import runtests
sys.argv = ["runtests.py", "template_tests", "--parallel=1", "-v0"]
import atexit
def done():
    c = collections.Counter((("plain" if k else "python objects"), r) for k, r, l in rows.values())
    json.dump({"distinct_calls": len(rows), "by": {f"{a} / {b}": n for (a, b), n in c.items()}, "object_types": bad.most_common(25)}, open(out, "w"), indent=1)
atexit.register(done)
import runpy
runpy.run_path(os.path.join(tests, "runtests.py"), run_name="__main__")
```
