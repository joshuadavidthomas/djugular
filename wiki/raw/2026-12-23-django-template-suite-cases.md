# Recording Django's template tests, and how templatelet does on them

An agent ran Django 6.1.4's own `template_tests` on Python 3.13 on 2026-12-23, saved the renders that use only plain data, and ran templatelet on them. The earlier [measurement](2026-12-23-django-template-suite-measurement.md) only counted.

## What was saved

| Step | Cases |
|---|---|
| Different renders with plain data | 2,186 |
| Not the same in a second run, because they use the current time or a random value | −94 |
| Use `now`, `lorem`, `debug` or `random` | −38 |
| The same case again with another `string_if_invalid`, and the same result | −770 |
| Use `{% url %}`, which needs the test project's URLs | −35 |
| Load a library that Django's tests broke on purpose | −2 |
| Millions of characters long | −2 |
| Compares a date with today | −1 |
| **Saved** | **1,244** |

Of those, 1,142 have output, 93 a syntax error and 9 a missing template. There are more than in the measurement because calls to a filter's function are saved too, as `{{ value|filter:arg }}`.

Not recorded at all, by number of renders: 325 with other settings (another language, time zone or number format), 195 that load a library written for the test, and the rest because a value isn't plain data or Python raised an error of its own. Six need two templates with one name, which a case can't hold.

The recorder calls some functions a second time, so two of Django's 1,563 tests, which count calls, fail while it runs.

## How templatelet did

| Result | Cases |
|---|---|
| Same as Django | 393 |
| Uses something that isn't built | 850 |
| Different on purpose | 1 |

The first run found three mistakes, fixed since:

- `{% if foo = bar %}` said the `=` was unused. Django reads every word before it looks at their order, so it says it can't parse `=`.
- `{% include x %}` with nothing in `x` looked for a template called `None`.
- `{% include x %}` with `./card.html` in `x` didn't look next to the template it's in.

The one that differs is `{{ block.super }}` in a template that doesn't extend another. Django's message is about a Python object without an attribute: `'BlockNode' object has no attribute 'context'. Did you use {{ block.super }} in a base template?`

## What the 850 need first

A case counts once, under the first thing it's missing.

| Missing | Cases |
|---|---|
| `i18n` library | 109 |
| `floatformat` | 102 |
| `urlize`, `urlizetrunc` | 86 |
| `partialdef`, `partial` | 46 |
| `cycle` | 27 |
| `pluralize` | 26 |
| `dictsort`, `dictsortreversed` | 21 |
| `ifchanged` | 20 |
| `widthratio` | 20 |
| `cut` | 19 |
| `filesizeformat` | 18 |
| `cache` library | 18 |
| `center` | 17 |
| `linebreaks`, `linebreaksbr` | 17 |
| `firstof` | 15 |
| `date` | 14 |
| `force_escape` | 14 |
| `unordered_list` | 13 |
| `wordwrap` | 13 |

Each of the others has 11 or fewer. `stringformat` has 9, which the docs say templatelet leaves out.

## Scripts

`record.py` runs twice, as `uv run --no-project --python 3.13 --with "django==6.1.4" --with jinja2 --with numpy --with tblib --with pytz python -B record.py <django checkout>/tests a.json`, and again for `b.json`. Then `merge.py` and `final.py` run in the same folder.

`record.py`:

```python
"""Run Django's template_tests and save each render whose values are plain data as a JSON case."""
import atexit, collections, copy, datetime, functools, json, math, os, re, runpy, sys, zoneinfo
tests, out = sys.argv[1], sys.argv[2]
sys.path.insert(0, tests); os.chdir(tests)
from django.conf import settings
from django.template import base, context as dcontext, defaultfilters
from django.template.engine import Engine
from django.template.exceptions import TemplateDoesNotExist, TemplateSyntaxError
from django.template.loaders import cached, filesystem, locmem
from django.utils import timezone, translation
from django.utils.safestring import SafeString

cases, skipped = {}, collections.Counter()
busy = False
loaded = {}
clash = []

class Unplain(Exception): pass

def enc(v):
    if v is None or type(v) in (bool, str): return v
    if type(v) is int:
        if abs(v) >= 2**63: raise Unplain("big int")
        return v
    if type(v) is float:
        if not math.isfinite(v): raise Unplain("nan or inf")
        return v
    if type(v) is SafeString: return {"$safe": str(v)}
    if type(v) in (list, tuple): return [enc(x) for x in v]
    if type(v) is dict:
        if any(type(k) not in (str, SafeString) for k in v): raise Unplain("dict keys")
        return {str(k): enc(x) for k, x in v.items()}
    if type(v) is datetime.datetime: return {"$datetime": v.isoformat()}
    if type(v) is datetime.date: return {"$date": v.isoformat()}
    if type(v) is datetime.time: return {"$time": v.isoformat()}
    raise Unplain(type(v).__name__)

for L in (locmem.Loader, filesystem.Loader):
    def wrap(orig):
        def get_contents(self, origin):
            s = orig(self, origin); n = str(origin.template_name)
            if n in loaded and loaded[n] != (s, str(origin.name)): clash.append(n)
            loaded[n] = (s, str(origin.name)); return s
        return get_contents
    L.get_contents = wrap(L.get_contents)

def test_id():
    f = sys._getframe(1)
    while f:
        s = f.f_locals.get("self")
        if hasattr(s, "_testMethodName") and hasattr(s, "id"):
            return s.id().removeprefix("template_tests.")
        f = f.f_back

def usual_settings():
    return (translation.get_language() in ("en", "en-us") and not settings.USE_THOUSAND_SEPARATOR
            and settings.USE_I18N and str(timezone.get_current_timezone()) == settings.TIME_ZONE)


def record(kind, name, source, engine, ctx, run):
    """Render again with a clean, debugging engine, and save what comes out."""
    global busy
    test = test_id()
    if test is None: skipped["not in a test"] += 1; return
    try:
        autoescape = getattr(ctx, "autoescape", True)
        flat = ctx.flatten() if hasattr(ctx, "flatten") else dict(ctx or {})
        for k in ("True", "False", "None"): flat.pop(k, None)
        data = enc(flat)
    except Unplain as e: skipped[f"value: {e}"] += 1; return
    except Exception as e: skipped[f"context: {type(e).__name__}"] += 1; return
    if not usual_settings(): skipped["other settings"] += 1; return
    try: fixed = copy.deepcopy(flat)
    except Exception: skipped["can't copy"] += 1; return
    loaded.clear(); clash.clear()
    again = Engine(loaders=[l for l in uncached(engine.loaders)], dirs=engine.dirs, libraries=engine.libraries, debug=True,
                   string_if_invalid=engine.string_if_invalid, autoescape=engine.autoescape, builtins=[b for b in engine.builtins if b not in Engine.default_builtins])
    case = {"test": test, "name": name}
    try:
        t = again.from_string(source) if kind == "string" else again.get_template(name)
        r = t.render(dcontext.Context(fixed, autoescape=autoescape and engine.autoescape))
        case["expected"] = str(r)
    except TemplateDoesNotExist as e: case["missing"] = str(e.args[0] if e.args else e)
    except TemplateSyntaxError as e:
        d = getattr(e, "template_debug", None) or {}
        case["error"] = {"template": d.get("name"), "line": d.get("line"), "message": str(e)}
    except Exception as e: skipped[f"raises {type(e).__name__}"] += 1; return
    if clash: skipped['two templates with one name'] += 1; return
    files = {k: v[0] for k, v in loaded.items()}
    if kind == "string": files[name] = source
    if "error" in case:
        origins = {v[1]: k for k, v in loaded.items()}
        where = case["error"]["template"]
        case["error"]["message"] = re.sub(r"^Template: [^,]*, ", "", case["error"]["message"])
        case["error"]["template"] = origins.get(where, name if where in (None, "<unknown source>") else where)
    if name not in files: 
        if "missing" not in case: skipped["no source"] += 1; return
        files[name] = None
    libs = set()
    for s in files.values():
        for m in re.findall(r"{%\s*load\s+(.*?)\s*%}", s or ""): libs.update((m.split(" from ")[1] if " from " in m else m).split())
    if any(not str(engine.libraries.get(l, 'django.')).startswith('django.') for l in libs): skipped["test's own library"] += 1; return
    case["source"] = files.pop(name)
    if case["source"] is None: skipped["no source"] += 1; return
    if files: case["templates"] = dict(sorted(files.items()))
    case["context"] = data
    if not (autoescape and engine.autoescape): case["autoescape"] = False
    if engine.string_if_invalid: case["string_if_invalid"] = engine.string_if_invalid
    key = json.dumps([case.get(k) for k in ("name", "source", "templates", "context", "autoescape", "string_if_invalid")], sort_keys=True)
    cases.setdefault(key, case)

def uncached(loaders):
    for l in loaders:
        if isinstance(l, (tuple, list)) and l[0].endswith("cached.Loader"): yield from uncached(l[1])
        else: yield l

def guarded(kind, name, source, engine, ctx):
    global busy
    if busy: return
    busy = True
    try: record(kind, name, source, engine, ctx, None)
    finally: busy = False

rts = Engine.render_to_string
def render_to_string(self, template_name, context=None):
    if not busy:
        if isinstance(template_name, (list, tuple)): skipped["list of names"] += 1
        else: guarded("name", str(template_name), None, self, context)
    global depth
    depth += 1
    try: return rts(self, template_name, context)
    finally: depth -= 1
depth = 0
Engine.render_to_string = render_to_string

trender = base.Template.render
def template_render(self, context):
    caller = sys._getframe(1).f_globals.get("__name__", "")
    if not busy and not depth and caller.startswith("template_tests"):
        named = self.origin.loader is not None
        guarded("name" if named else "string", self.origin.template_name if named else self.name or "main", self.source, self.engine, context)
    return trender(self, context)
base.Template.render = template_render

def spy(name, f):
    @functools.wraps(f)
    def call(*args, **kwargs):
        if not busy and sys._getframe(1).f_globals.get("__name__", "").startswith("template_tests.filter_tests") and 1 <= len(args) <= 2 and set(kwargs) <= {"autoescape"}:
            ctx = {"value": args[0]}
            source = "{{ value|%s }}" % name
            if len(args) == 2: ctx["arg"] = args[1]; source = "{{ value|%s:arg }}" % name
            guarded("string", "main", source, Engine(), dcontext.Context(ctx, autoescape=kwargs.get("autoescape", True)))
        return f(*args, **kwargs)
    return call
for name, f in list(defaultfilters.register.filters.items()):
    for attr, v in list(vars(defaultfilters).items()):
        if v is f: setattr(defaultfilters, attr, spy(name, f))

def done():
    rows = sorted(cases.values(), key=lambda c: (c["test"], c["name"], c.get("string_if_invalid", ""), json.dumps(c, sort_keys=True)))
    with open(out, "w") as f: json.dump({"cases": rows, "skipped": skipped.most_common()}, f, ensure_ascii=False)
atexit.register(done)
sys.argv = ["runtests.py", "template_tests", "--parallel=1", "-v0"]
runpy.run_path(os.path.join(tests, "runtests.py"), run_name="__main__")
```

`merge.py`:

```python
import json,re,sys,collections
a,b=({json.dumps({k:v for k,v in c.items() if k not in('test','expected','error','missing')},sort_keys=True):c for c in json.load(open(x+'.json'))['cases']} for x in 'ab')
res=lambda c:json.dumps([c.get('expected'),c.get('error'),c.get('missing')])
stats=collections.Counter(); keep=[]
base={json.dumps({k:v for k,v in c.items() if k not in('test','expected','error','missing')},sort_keys=True):res(c) for c in a.values() if 'string_if_invalid' not in c}
for k,c in a.items():
    if k not in b: stats['not in both runs']+=1; continue
    if res(b[k])!=res(c): stats['different result']+=1; print('differs',c['test'],c['source'][:80]); continue
    src=c['source']+''.join(c.get('templates',{}).values())
    if re.search(r'{%\s*(now|lorem|debug)\b|\|random\b',src): stats['depends on when or chance']+=1; continue
    if 'string_if_invalid' in c:
        kk=json.dumps({x:v for x,v in c.items() if x not in('test','expected','error','missing','string_if_invalid')},sort_keys=True)
        if base.get(kk)==res(c): stats['same with string_if_invalid']+=1; continue
    keep.append(c)
print(stats,len(keep)); json.dump(keep,open('keep.json','w'),ensure_ascii=False)
```

`final.py`:

```python
import json,re,collections
keep=json.load(open('keep.json')); out=[]; n=collections.Counter()
for c in keep:
    s=json.dumps(c,ensure_ascii=False); src=c['source']+''.join(c.get('templates',{}).values())
    if '/private' in s: n['folder path']+=1; print(c['test'],c.get('error'),c.get('expected','')[:80]); continue
    if len(s)>8000: n['big']+=1; print(len(s),c['test'],c['source'][:60]); continue
    if re.search(r'{%\s*url\b',src): n['url']+=1; continue
    if re.search(r'\|time(since|until)(?!:)',src) and c['context'].get('value',1) is not None: n['compares with now']+=1; print(c['test']); continue
    if 'broken_tag' in src: n['broken library']+=1; continue
    o={k:c[k] for k in ('test','name','source','templates','context','autoescape','string_if_invalid','expected','error','missing') if k in c}
    out.append(o)
lines=[json.dumps(o,ensure_ascii=False) for o in out]
t='[\n'+',\n'.join(lines)+'\n]\n'
assert json.loads(t)==out
open('suite.json','w').write(t); print(n,len(out),len(t))
print(collections.Counter('expected' if 'expected' in c else 'error' if 'error' in c else 'missing' for c in out))
```
