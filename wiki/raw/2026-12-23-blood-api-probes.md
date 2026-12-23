# What Blood allows in djugular's API

An agent's experiments on 2026-12-23 with Blood 0.0.19 on macOS, run while drafting the README and docs. Each result comes from compiling or running a small program.

## How the docs were checked

Stub packages for templatelet, hemorm, bloodline and djugular declare every type and function the docs use, with bodies that do nothing useful. A script copied each Blood example out of the README and docs (3, 7, 11 and 4 of them), wrapped the bare snippets in a function or test, and ran `blood check`. All passed. Misspelling a method in one example made the check fail, as it should.

This shows the examples fit together and are legal Blood. It doesn't show that the real thing can be built. Three of the docs' templatelet tests and snippets fail when run, because the stubs don't render templates.

## Results

| Tried | Result |
|---|---|
| A list of function pointers | Works |
| `needs { .. }` in a function pointer's type, or storing a function that has `needs` | Refused |
| `needs` on a trait's function | Refused: "traits are strictly pure" |
| A deriver that emits a function that uses a service and can fail | Works, without the deriver declaring either. A caller that leaves out `needs` or `?` is refused |
| `@derive(templatelet.Context)` from an outside package, on nested structs, `Vec` and `Option` | Works |
| `@derive(hemorm.Model)` emitting `Post.f()`, `Post.objects()`, `Post.model()`, `post.save()` and `post.delete()`, and reading `max_length` and `on_delete` | Works. The deriver is below |
| The same deriver refusing a `ForeignKey` without `on_delete` | Works, and the error names the field |
| Filtering posts by a user's field, or a number field by text | Refused: `type_mismatch` |
| A model with a foreign key to itself | Works |
| A bundle of services in `needs` | Works |
| A transaction as a function that takes a block | Commits on success and rolls back on failure |
| A transaction as a layer, with `defer` and `errdefer` | On failure it runs the rollback, then the commit too |
| Swapping the database for a block passed to a function | No effect: the block keeps using the caller's database |
| A wrapper that catches whatever errors its block raises | Refused: a function that takes a failing block has to declare the block's failures as its own |
| An error without `http.Status` in an `http.Api` service | Refused |
| `djugular` implementing `http.Status` for hemorm's error | Refused: `orphan_impl` |
| hemorm depending on `http` without granting it permissions | Refused: "exceeds its package.blood edge: capability Clock" |
| hemorm depending on `http` with its permissions granted, and implementing `http.Status` | Works. An unhandled database error answered 500, and a missing row in `djugular.get_object_or_404` answered 404 |

## The model deriver

```blood
namespace hemorm

@budget(max_steps: 2000000)
pub fn derive_model(s: std.meta.Schema) -> std.meta.DerivePlan {
    try { model_plan(s)? } catch { std.meta.Refused { field, reason } => std.meta.DerivePlan.Refuse { field, reason } }
}

priv fn no(field: str, reason: str) -> std.meta.Refused { std.meta.Refused { field: field.clone(), reason: reason.clone() } }

/// `T` for an `Option<T>`, so a condition on a nullable field takes a plain value.
priv fn unwrapped(s: std.meta.Schema, ty: std.meta.Ty) -> std.meta.Ty {
    match s.types[ty.id] {
        .Named { def, args } => {
            let info = std.meta.def_info(s, def)
            let path = if info.generic_path != "" { info.generic_path.clone() } else { info.path.clone() }
            if path != "std.Option" { return ty }
            if args.len() == 1 { args[0] } else if info.type_args.len() == 1 { info.type_args[0] } else { ty }
        }
        _ => ty
    }
}

priv fn is_key(s: std.meta.Schema, ty: std.meta.Ty) -> bool {
    match s.types[ty.id] {
        .Named { def, .. } => {
            let info = std.meta.def_info(s, def)
            info.generic_path == "hemorm.ForeignKey" || info.path == "hemorm.ForeignKey"
        }
        _ => false
    }
}

priv fn param_sig(name: str, ty: std.meta.Ty, convention: std.meta.Convention) -> std.meta.ParamSig {
    std.meta.ParamSig { name: name.clone(), ty, convention, attrs: [], refined: .None }
}

priv fn method(name: str, params: Vec<std.meta.ParamSig>, return_type: std.meta.Ty, body: std.meta.Expr) -> std.meta.Item {
    std.meta.Item.Fn { name: name.clone(), params: params.clone(), return_type, needs: [], overflow: .Default, body }
}

priv fn model_plan(s: std.meta.Schema) -> std.meta.DerivePlan fails { std.meta.Refused } {
    let info = std.meta.def_info(s, s.target)
    let fields: Vec<std.meta.Field> = match info.shape {
        .Struct { fields, .. } => fields
        _ => fail no("", "derive hemorm.Model on a struct")
    }
    let field_ty_def = std.meta.declared_use(s, "hemorm.Field")?
    let qs_def = std.meta.declared_use(s, "hemorm.QuerySet")?
    let info_def = std.meta.declared_use(s, "hemorm.ModelInfo")?
    let field_fn = std.meta.declared_use(s, "hemorm.field")?
    let objects_fn = std.meta.declared_use(s, "hemorm.objects")?
    let field_info_fn = std.meta.declared_use(s, "hemorm.field_info")?
    let save_fn = std.meta.declared_use(s, "hemorm.save")?
    let delete_fn = std.meta.declared_use(s, "hemorm.delete")?
    let b = std.meta.builder(s)
    let me = std.meta.push_ty(mut b, std.meta.TyNode.Named { def: s.target, args: [] })
    let handles = std.meta.push_ty(mut b, std.meta.TyNode.Emitted { item: 0 })
    let handles_def = std.meta.emitted_def(0)
    let qs = std.meta.push_ty(mut b, std.meta.TyNode.Named { def: qs_def, args: [me] })
    let info_ty = std.meta.push_ty(mut b, std.meta.TyNode.Named { def: info_def, args: [] })
    let struct_fields: Vec<std.meta.StructField> = []
    let inits: Vec<std.meta.FieldInit> = []
    let infos: Vec<std.meta.Expr> = []
    let has_id = false
    for f in fields {
        if f.name == "id" { has_id = true }
        let name = f.name
        let inner = unwrapped(s, f.ty)
        if is_key(s, inner) && !std.meta.has_attr(f.attrs, "on_delete")? { fail no(name, "a ForeignKey needs `@hemorm.Model(on_delete: ..)`") }
        let ty = std.meta.push_ty(mut b, std.meta.TyNode.Named { def: field_ty_def, args: [inner] })
        let _ = ty
        let handle = std.meta.push_ty(mut b, std.meta.TyNode.Named { def: field_ty_def, args: [me, inner] })
        struct_fields.push(std.meta.StructField { name: name.clone(), ty: handle })
        inits.push(std.meta.FieldInit { name: name.clone(), value: quote { $(field_fn)::<$(me), $(inner)>($name) } })
        let options = "${std.meta.attr_int(f.attrs, "max_length", 0)?}"
        infos.push(quote { $(field_info_fn)::<$(f.ty)>($name, $options) })
    }
    if !has_id { fail no("", "a model needs `id: i64 = 0`") }
    let target = info.name
    let row = std.meta.param(mut b, 0)
    let table = std.text.lower(target)
    let id_value = std.meta.param(mut b, 1)
    let unit_ty = std.meta.push_ty(mut b, std.meta.TyNode.Unit)
    let db: Vec<std.meta.Ty> = []
    let _ = db
    let items: Vec<std.meta.Item> = [
        std.meta.Item.Struct { name: "$target.Fields", fields: struct_fields }
        method("$target.f", [], handles, quote { $handles_def { ..$inits } })
        method("$target.objects", [], qs, quote { $(objects_fn)::<$(me)>() })
        method("$target.model", [], info_ty, quote { $(info_def) { name: $target, fields: [..$infos] } })
        method("$target.save", [param_sig("row", me, .Inout)], unit_ty, quote { $(save_fn)::<$(me)>(mut $row)? })
        method("$target.delete", [param_sig("row", me, .Read)], unit_ty, quote { $(delete_fn)::<$(me)>($row)? })
        std.meta.Item.Impl { trait_def: s.trait_def, self_type: me, fns: [
            std.meta.ImplFn { name: "table", overflow: .Default, body: quote { $table } }
            std.meta.ImplFn { name: "set_id", overflow: .Default, body: quote { $row.id = $id_value } }
        ] }
    ]
    std.meta.DerivePlan.Items { types: b.types, pats: b.pats, exprs: b.exprs, items }
}
```

## The transaction as a function

```blood
namespace r2b
@derive(Eq, Show) enum Error { Bad }
service Db { fn run(sql: str) -> u64 fails { Error } }
layer Log: Db needs { std.sys.Stdio } {
  fn run(sql: str) -> u64 fails { Error } { std.sys.Stdio.eprintln(sql); 0 }
}
@inline
pub fn atomic<T>(body: || -> T from { body } fails E) -> T needs { Db } fails { Error, E } {
  let _ = Db.run("begin")?
  let done = false
  defer { if !done { let _ = (try Db.run("rollback")).ok() } }
  let out = body()?
  let _ = Db.run("commit")?
  done = true
  out
}
fn insert(n: u64) -> u64 needs { Db } fails { Error } { Db.run("insert $n")? }
fn work() -> u64 needs { Db } fails { Error } { atomic(|| { let _ = insert(1)?; insert(2)? })? }
fn bad() -> u64 needs { Db } fails { Error } { atomic(|| { let _ = insert(1)?; fail Error.Bad })? }
pub fn main() needs { std.sys.Stdio } fails { Error } {
  provide { Log } {
    let _ = work()?; let _ = (try bad()).ok()
    let n: u64 = atomic(|| { let a = insert(3)?; let _ = insert(4)?; a })?
    assert n == 0
    atomic(|| { let _ = insert(5)? })?
  }
}
```

It printed `begin, insert 1, insert 2, commit, begin, insert 1, rollback, begin, insert 3, insert 4, commit, begin, insert 5, commit`, one per line.

## The transaction as a layer

```blood
namespace r2c
@derive(Eq, Show) enum Error { Bad }
service Db { fn run(sql: str) -> u64 fails { Error } }
layer Log: Db needs { std.sys.Stdio } {
  fn run(sql: str) -> u64 fails { Error } { std.sys.Stdio.eprintln(sql); 0 }
}
fn begin() -> u64 needs { Db } fails { Error } { Db.run("begin")? }
fn commit(_x: u64) needs { Db } { let _ = (try Db.run("commit")).ok() }
fn rollback(_x: u64) needs { Db } { let _ = (try Db.run("rollback")).ok() }
layer Atomic: Db needs { Db } fails { Error } {
  let id: u64 = begin()?
  defer commit(id)
  errdefer rollback(id)
  fn run(sql: str) -> u64 fails { Error } { Db.run(sql)? }
}
fn bad() -> u64 needs { Db } fails { Error } { provide { Atomic } { let _ = Db.run("insert")?; fail Error.Bad } }
pub fn main() needs { std.sys.Stdio } fails { Error } {
  provide { Log } { let _ = (try bad()).ok() }
}
```

It printed `begin, insert, rollback, commit`, one per line.

## The script that extracts the examples

```python
"""Turn the ```blood blocks of the README and docs into packages Blood can check."""
import re, sys, pathlib, shutil
repo, out = map(pathlib.Path, sys.argv[1:3])
DEPS = '''deps: [Dep { name: "djugular", caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler, .Env, .Stdio] }, Dep { name: "templatelet" }, Dep { name: "hemorm", caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler] }, Dep { name: "bloodline" }, Dep { name: "http", source: .Blood, caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler] }]'''
CAPS = "caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler, .Env, .Stdio]"
TOP = re.compile(r"^(namespace|@derive|pub |struct |fn |layer |service |test |///)")
NEEDS = "needs { hemorm.Db, templatelet.Templates } fails { hemorm.Error, templatelet.Error, djugular.Error }"
MODELS = '''@derive(hemorm.Model)
pub struct User { id: i64 = 0, name: str }
@derive(hemorm.Model)
pub struct Post { id: i64 = 0, title: str, @hemorm.Model(on_delete: .Cascade) author: hemorm.ForeignKey<User> }
'''
def blocks(p):
    return [(p.read_text()[:m.start()].count("\n") + 2, m[1]) for m in re.finditer(r"^```blood\n(.*?)^```", p.read_text(), re.S | re.M)]
def emit(pkg, md, main=False, extra="", mig_ns=None):
    d = out / pkg; shutil.rmtree(d, ignore_errors=True); d.mkdir()
    entry = f'entry: "{pkg}.main", ' if main else ""
    (d / "package.blood").write_text(f'Package {{ name: "{pkg}", {entry}{DEPS} }}\n')
    top, migs, n = [extra] if extra else [], [], 0
    for line, code in blocks(repo / md):
        n += 1; mark = f"// {md}:{line}\n"
        code = code.replace("blog.migrations", f"{pkg}.migrations")
        if "bloodline.Migration {" in code:
            migs.append(mark + re.sub(r"^namespace.*\n", "", code)); continue
        code = re.sub(r"^namespace.*\n", "", code).lstrip("\n")
        if TOP.match(code): top.append(mark + code)
        elif re.search(r"^provide", code, re.M):
            top.append(mark + f'test "line {line}" {{\n    provide {{ std.sys.Host }} {{\n{code}}}\n}}\n' if "main" not in code else code)
        else: top.append(mark + f"fn line_{line}() {NEEDS} {{\n{code}}}\n")
    (d / "main.blood").write_text(f"namespace {pkg}\n\n" + "\n".join(top))
    names = re.findall(r"pub fn (m\d+\w*)", "".join(migs))
    (d / "migrations.blood").write_text(f"namespace {pkg}.migrations\n\n" + "\n".join(migs) + f"\npub fn all() -> Vec<bloodline.Migration> {{ [{', '.join(x + '()' for x in names)}] }}\n")
    print(md, n, "blocks")
emit("blog", "README.md", main=True)
emit("doc_templatelet", "docs/templatelet.md")
emit("doc_hemorm", "docs/hemorm.md")
emit("doc_bloodline", "docs/bloodline.md", extra=MODELS)
```
