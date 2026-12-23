# What replaces inheritance: tests on Blood 0.0.19

An agent's tests from 2026-12-23, after [Josh asked](2026-12-23-josh-inheritance.md) about mixins and dependency injection.

## Traits, derives and structs

| Tried | Result |
|---|---|
| A trait method with a default body, and a type that replaces it | Works |
| A trait method with `needs` | Refused: "traits are strictly pure" |
| A trait that extends another, `trait Stamped: Model` | Doesn't parse |
| A struct that takes in another's fields, `struct Incident { title: str, ..Stamps }` | Doesn't parse |
| Calling a nested struct's method on the outer one, `i.touch()` for `i.stamps.touch()` | Refused |
| A derive that reads the fields of a nested struct and adds them to the model's columns | Works |
| A generic service, `service Saves<M>` | Doesn't parse |
| A service per model, with layers that wrap each other | Works, but a derive has no way to write a service, and every caller has to need it |

A derive can write functions, layers, types, impls and constants (`std.meta.Item`). It can't add a field to the struct it's on, so a model writes its own `id`.

## A layer around the database

A small ORM on Blood's `sql` package and SQLite, where one service has one function, `run(query)`. A query is data: a table, conditions, and whether it selects, counts, inserts, updates or deletes. `query.only(..)` adds a condition for one model, everywhere the query uses it. Eleven tests pass, and removing either half of `only` makes them fail.

| Question | Answer |
|---|---|
| Does one layer cover `all`, `get`, `count`, `update` and `delete`? | Yes |
| Can an `or` get around it? | No |
| Can it use who's asking? | Yes, from inside the request |
| Can somebody change a hidden row by its id? | No, nothing changes |
| Is a hidden row found through another model, with `has`? | No |
| Can a delete become an update? | Yes |
| Can it see the rows an update is about to change? | Yes, by running the same conditions as a select first |
| Does its own query call itself? | No, it goes to the layer inside |
| Does an insert get narrowed? | **No.** The layer has to look at the new row and refuse it |
| Does SQL written by hand go through it? | **No** |
| Does it know about a rollback? | **No.** Mail sent from a layer was sent even though the transaction failed |
| Can the layer be outside the request, and still know who's asking? | **No.** It keeps the answer from where it was provided |

Blood's own `sql` has layers that wrap its database service in the same way: `ReadOnly`, `QueryBudget`, `SlowLog` and `InTx`.

In djugular's stubs, `djugular.Request.Of` needs the database, for the session. A rule that needs the request can't go in the same `provide`: Blood refuses it as a `provider_cycle`. A `provide` inside the first one works, and the user is then looked up without going through the rule.

Not tested: joins and `select_related`, PostgreSQL, how much time a layer adds, and rules on top of real sessions.

## The code

`orm.blood`:

```blood
namespace orm

pub enum Error { Missing, Db { reason: str } }

/// A condition. `Has` looks across a foreign key.
pub enum Cond {
    Cmp { col: str, op: str, val: sql.Val }
    Null { col: str }
    Any { of: Vec<Cond> }
    Not { of: Vec<Cond> }
    Has { col: str, table: str, of: Vec<Cond> }
}
pub enum Kind { Select, Count, Delete, Update { col: str, val: sql.Val }, Insert { cols: Vec<str>, vals: Vec<sql.Val> } }
pub struct Query { pub table: str, pub kind: Kind = Kind.Select, pub wheres: Vec<Cond> = [], pub everything: bool = false }
pub struct Out { pub rows: Vec<sql.Record>, pub n: i64 }

pub trait Model { fn table() -> str
  fn from_row(r: sql.Record) -> Self }
pub struct Field<M> { pub col: str }
pub struct Q<M> { pub c: Cond }
pub fn Field.eq<M>(f: Field<M>, v: i64) -> Q<M> { Q { c: Cond.Cmp { col: f.col.clone(), op: "=", val: sql.int(v) } } }
pub fn Field.is_null<M>(f: Field<M>) -> Q<M> { Q { c: Cond.Null { col: f.col.clone() } } }
pub fn Field.has<M, T: Model>(f: Field<M>, q: Q<T>) -> Q<M> { Q { c: Cond.Has { col: f.col.clone(), table: Model.table<T>(), of: [q.c.clone()] } } }
pub fn Q.or<M>(a: Q<M>, b: Q<M>) -> Q<M> { Q { c: Cond.Any { of: [a.c.clone(), b.c.clone()] } } }

/// Every query goes through this one function.
pub service Db { fn run(query: Query) -> Out fails { Error } }

pub struct Set<M> { pub q: Query }
pub fn objects<M: Model>() -> Set<M> { Set { q: Query { table: Model.table<M>() } } }
pub fn Set.filter<M>(move s: Set<M>, by: Q<M>) -> Set<M> { s.q.wheres.push(by.c.clone()); s }
pub fn Set.everything<M>(move s: Set<M>) -> Set<M> { s.q.everything = true; s }
pub fn Set.all<M: Model>(s: Set<M>) -> Vec<M> needs { Db } fails { Error } { [Model.from_row<M>(r) for r in Db.run(s.q)?.rows] }
pub fn Set.get<M: Model>(s: Set<M>) -> M needs { Db } fails { Error } { let out = Db.run(s.q)?; if out.rows.len() == 0 { fail Error.Missing }; Model.from_row<M>(out.rows[0]) }
pub fn Set.count<M>(s: Set<M>) -> i64 needs { Db } fails { Error } { let q = s.q.clone(); q.kind = Kind.Count; Db.run(q)?.rows[0].vals[0].as_i64() ?? 0 }
pub fn Set.update<M>(s: Set<M>, f: Field<M>, v: i64) -> i64 needs { Db } fails { Error } { let q = s.q.clone(); q.kind = Kind.Update { col: f.col.clone(), val: sql.int(v) }; Db.run(q)?.n }
pub fn Set.delete<M>(s: Set<M>) -> i64 needs { Db } fails { Error } { let q = s.q.clone(); q.kind = Kind.Delete; Db.run(q)?.n }
pub fn insert<M: Model>(cols: Vec<str>, vals: Vec<sql.Val>) needs { Db } fails { Error } { let _ = Db.run(Query { table: Model.table<M>(), kind: Kind.Insert { cols: cols.clone(), vals: vals.clone() } })? }

/// Narrows every use of `M` in a query, inside `has` too.
pub fn Query.only<M: Model>(mut q: Query, by: Q<M>) {
    let table = Model.table<M>()
    q.wheres = [narrow(w, table, by.c) for w in q.wheres]
    if q.table == table && !(q.kind is .Insert { .. }) { q.wheres.push(by.c.clone()) }
}
fn narrow(c: Cond, table: str, by: Cond) -> Cond {
    match c {
        .Any { of } => .Any { of: [narrow(x, table, by) for x in of] }
        .Not { of } => .Not { of: [narrow(x, table, by) for x in of] }
        .Has { col, table: t, of } => {
            let inside = [narrow(x, table, by) for x in of]
            if t == table { inside.push(by.clone()) }
            .Has { col: col.clone(), table: t.clone(), of: inside }
        }
        _ => c.clone()
    }
}

fn put(c: Cond, mut out: str, mut vals: Vec<sql.Val>) {
    match c {
        .Cmp { col, op, val } => { out.push("$col $op ?"); vals.push(val.clone()) }
        .Null { col } => out.push("$col IS NULL")
        .Any { of } => list(of, " OR ", mut out, mut vals)
        .Not { of } => { out.push("NOT "); list(of, " AND ", mut out, mut vals) }
        .Has { col, table, of } => { out.push("$col IN (SELECT id FROM $table WHERE "); list(of, " AND ", mut out, mut vals); out.push(")") }
    }
}
fn list(of: Vec<Cond>, by: str, mut out: str, mut vals: Vec<sql.Val>) {
    out.push("(")
    for i in 0..of.len() { if i > 0 { out.push(by) }; put(of[i], mut out, mut vals) }
    out.push(")")
}

pub layer OnSql: Db needs { sql.Db } {
    fn run(query: Query) -> Out fails { Error } {
        let vals: Vec<sql.Val> = []
        let text = match query.kind {
            .Select => "SELECT * FROM ${query.table}"
            .Count => "SELECT count(*) FROM ${query.table}"
            .Delete => "DELETE FROM ${query.table}"
            .Update { col, val } => { vals.push(val.clone()); "UPDATE ${query.table} SET $col = ?" }
            .Insert { cols, vals: vs } => { for v in vs { vals.push(v.clone()) }; "INSERT INTO ${query.table}(${std.text.join(cols, ",")}) VALUES(${std.text.join(["?" for _c in cols], ",")})" }
        }
        if query.wheres.len() > 0 { text.push(" WHERE "); list(query.wheres, " AND ", mut text, mut vals) }
        let kind = if query.kind is .Select | .Count { sql.BatchKind.Query } else { sql.BatchKind.Exec }
        match try { sql.Db.run(.Auto, kind, text, vals, 0)? } catch { e => fail Error.Db { reason: "$e in $text" } } {
            .Rows(rows) => Out { rows: rows.items.clone(), n: 0 }
            .Exec(n) => Out { rows: [], n }
        }
    }
}
```

`app.blood`:

```blood
namespace app

pub struct User { id: i64, camp: i64 }
impl orm.Model for User { fn table() -> str { "users" } fn from_row(r: sql.Record) -> Self { User { id: r.vals[0].as_i64() ?? 0, camp: r.vals[1].as_i64() ?? 0 } } }
pub fn User.camp_() -> orm.Field<User> { orm.Field { col: "camp" } }
pub fn User.id_() -> orm.Field<User> { orm.Field { col: "id" } }
pub struct Incident { id: i64, reporter: i64, screams: i64 }
impl orm.Model for Incident { fn table() -> str { "incidents" } fn from_row(r: sql.Record) -> Self { Incident { id: r.vals[0].as_i64() ?? 0, reporter: r.vals[1].as_i64() ?? 0, screams: r.vals[2].as_i64() ?? 0 } } }
pub fn Incident.f(col: str) -> orm.Field<Incident> { orm.Field { col: col.clone() } }

/// Deleted incidents aren't there, and deleting one only marks it.
pub layer Buried(): orm.Db needs { orm.Db } {
    fn run(query: orm.Query) -> orm.Out fails { orm.Error } {
        if query.everything { return orm.Db.run(query)? }
        let q = query.clone()
        q.only(Incident.f("deleted").is_null())
        if q.table == "incidents" && q.kind is .Delete { q.kind = orm.Kind.Update { col: "deleted", val: sql.int(1) } }
        orm.Db.run(q)?
    }
}
/// Who's asking.
pub service Asking { fn camp() -> i64 }
pub layer From(camp: i64): Asking { fn camp() -> i64 { camp } }
/// Everybody sees their own camp's rows.
pub layer OwnCamp(): orm.Db needs { orm.Db, Asking } {
    fn run(query: orm.Query) -> orm.Out fails { orm.Error } {
        let q = query.clone()
        q.only(User.camp_().eq(Asking.camp()))
        q.only(Incident.f("reporter").has(User.camp_().eq(Asking.camp())))
        orm.Db.run(q)?
    }
}

pub fn fill() needs { sql.Db } fails { sql.Error } {
    sql.exec_script("CREATE TABLE users(id INTEGER PRIMARY KEY, camp INTEGER); CREATE TABLE incidents(id INTEGER PRIMARY KEY, reporter INTEGER, screams INTEGER, deleted INTEGER); INSERT INTO users VALUES(1,1),(2,2); INSERT INTO incidents VALUES(1,1,5,NULL),(2,1,6,1),(3,2,7,NULL),(4,2,8,1);")?
}
fn ids(xs: Vec<Incident>) -> str { std.text.join(["${x.id}" for x in xs], ",") }
/// A view. It only knows it needs a database.
pub fn all() -> str needs { orm.Db } fails { orm.Error } { ids(orm.objects<Incident>().all()?) }

test "reads, counts, updates and deletes are all narrowed" {
    provide { std.sys.Clock.Live, sql.sqlite.Memory, orm.OnSql, Buried() } {
        fill()?
        assert all()? == "1,3"
        assert orm.objects<Incident>().count()? == 2
        assert orm.objects<Incident>().update(Incident.f("screams"), 9)? == 2
        assert (try orm.objects<Incident>().filter(Incident.f("id").eq(2)).get()).ok() is .None
        assert ids(orm.objects<Incident>().everything().all()?) == "1,2,3,4"
        assert orm.objects<Incident>().filter(Incident.f("id").eq(1)).delete()? == 1
        assert all()? == "3"
        assert orm.objects<Incident>().everything().count()? == 4
    }
}
test "or can't get around it" {
    provide { std.sys.Clock.Live, sql.sqlite.Memory, orm.OnSql, Buried() } {
        fill()?
        assert ids(orm.objects<Incident>().filter(Incident.f("id").eq(2).or(Incident.f("id").eq(3))).all()?) == "3"
    }
}
test "a layer inside a request knows who's asking" {
    provide { std.sys.Clock.Live, sql.sqlite.Memory, orm.OnSql, Buried() } {
        fill()?
        provide { From(1), OwnCamp() } { assert all()? == "1"; assert orm.objects<User>().count()? == 1 }
        provide { From(2), OwnCamp() } {
            assert all()? == "3"
            // Another camp's row can't be changed, even by id.
            assert orm.objects<Incident>().filter(Incident.f("id").eq(1)).update(Incident.f("screams"), 0)? == 0
            // `everything` only gets past the layer that lets it.
            assert ids(orm.objects<Incident>().everything().all()?) == "3,4"
        }
        assert all()? == "1,3"
    }
}
test "narrowed inside has" {
    provide { std.sys.Clock.Live, sql.sqlite.Memory, orm.OnSql, From(2), OwnCamp() } {
        fill()?
        // Asking about incidents by a user in camp 1 finds nothing from camp 2.
        assert ids(orm.objects<Incident>().filter(Incident.f("reporter").has(User.id_().eq(1))).all()?) == ""
        assert ids(orm.objects<Incident>().filter(Incident.f("reporter").has(User.id_().eq(2))).all()?) == "3,4"
    }
}
test "inserts and raw SQL are not narrowed" {
    provide { std.sys.Clock.Live, sql.sqlite.Memory, orm.OnSql, From(2), OwnCamp() } {
        fill()?
        orm.insert<Incident>(["id", "reporter", "screams"], [sql.int(9), sql.int(1), sql.int(1)])?
        assert ids(orm.objects<Incident>().all()?) == "3,4"
        assert sql.query_as<Count>("SELECT count(*) AS n FROM incidents", [])?[0].n == 5
    }
}
@derive(sql.Row) pub struct Count { pub n: i64 }
/// Hides users only, so `has` is the only way an incident can be affected.
pub layer OwnUsers(): orm.Db needs { orm.Db, Asking } {
    fn run(query: orm.Query) -> orm.Out fails { orm.Error } {
        let q = query.clone()
        q.only(User.camp_().eq(Asking.camp()))
        orm.Db.run(q)?
    }
}
test "a hidden user can't be found through an incident" {
    provide { std.sys.Clock.Live, sql.sqlite.Memory, orm.OnSql, From(2), OwnUsers() } {
        fill()?
        assert all()? == "1,2,3,4"
        assert ids(orm.objects<Incident>().filter(Incident.f("reporter").has(User.id_().eq(1))).all()?) == ""
        assert ids(orm.objects<Incident>().filter(Incident.f("reporter").has(User.id_().eq(2))).all()?) == "3,4"
    }
}
```

`more.blood`:

```blood
namespace more

/// Mail that was sent.
pub service Post { fn send(text: str); fn sent() -> u64 }
pub layer Box: Post {
    let n: std.sync.Shared<std.sync.Mutex<Vec<str>>> = std.sync.Shared.new_mutex<Vec<str>>([])
    fn send(text: str) { std.sync.Shared.with_mutex(n, { mut xs => xs.push(text.clone()) }) }
    fn sent() -> u64 { std.sync.Shared.with_mutex(n, { xs => xs.len() }) }
}
/// Mails about each new incident.
pub layer Alarm(): orm.Db needs { orm.Db, Post } {
    fn run(query: orm.Query) -> orm.Out fails { orm.Error } {
        let out = orm.Db.run(query)?
        if query.table == "incidents" && query.kind is .Insert { .. } { Post.send("new") }
        out
    }
}
/// Refuses a row for somebody else's camp, and writes down every change with what was there before.
pub layer Guard(): orm.Db needs { orm.Db, app.Asking } {
    fn run(query: orm.Query) -> orm.Out fails { orm.Error } {
        if query.table == "incidents" && query.kind is .Insert { cols, vals } {
            for i in 0..cols.len() {
                if cols[i] != "reporter" { continue }
                let known = orm.objects<app.User>().filter(app.User.id_().eq(vals[i].as_i64() ?? 0)).filter(app.User.camp_().eq(app.Asking.camp())).count()?
                if known == 0 { fail orm.Error.Db { reason: "not your camp" } }
            }
        }
        orm.Db.run(query)?
    }
}
pub layer History(): orm.Db needs { orm.Db, Post } {
    fn run(query: orm.Query) -> orm.Out fails { orm.Error } {
        if query.table == "incidents" && query.kind is .Update { .. } | .Delete {
            let before = query.clone()
            before.kind = orm.Kind.Select
            for r in orm.Db.run(before)?.rows { Post.send("was ${r.vals[2].as_i64() ?? 0}") }
        }
        orm.Db.run(query)?
    }
}
fn add(id: i64, reporter: i64) needs { orm.Db } fails { orm.Error } { orm.insert<app.Incident>(["id", "reporter", "screams"], [sql.int(id), sql.int(reporter), sql.int(1)])? }

test "a layer that mails doesn't know about a rollback" {
    provide { std.sys.Clock.Live, sql.sqlite.Memory, Box } {
        app.fill()?
        let r = try sql.tx_write(|mut tx: sql.Tx| -> i64 {
            provide { sql.InTx(tx.id()), orm.OnSql, Alarm() } { add(9, 1) ?? fail sql.Error.Usage }
            fail sql.Error.Usage
        })
        assert r.ok() is .None
        provide { orm.OnSql } { assert orm.objects<app.Incident>().count()? == 4 }
        assert Post.sent() == 1
    }
}
test "a layer can refuse an insert" {
    provide { std.sys.Clock.Live, sql.sqlite.Memory, orm.OnSql, app.From(2), Guard() } {
        app.fill()?
        assert (try add(9, 1)).ok() is .None
        add(10, 2)?
        assert orm.objects<app.Incident>().count()? == 5
    }
}
test "a layer can see the rows an update is about to change" {
    provide { std.sys.Clock.Live, sql.sqlite.Memory, Box, orm.OnSql, History() } {
        app.fill()?
        assert orm.objects<app.Incident>().update(app.Incident.f("screams"), 0)? == 4
        assert Post.sent() == 4
    }
}
test "a layer outside the request keeps the outside answer" {
    provide { std.sys.Clock.Live, sql.sqlite.Memory, orm.OnSql, app.From(1), app.OwnCamp() } {
        app.fill()?
        provide { app.From(2) } { assert app.all()? == "1,2" }
    }
}
test "order decides what a layer sees" {
    provide { std.sys.Clock.Live, sql.sqlite.Memory, Box, orm.OnSql, app.Buried(), History() } {
        app.fill()?
        // The delete is still a delete here, and only the rows that aren't buried are reported.
        assert orm.objects<app.Incident>().delete()? == 2
        assert Post.sent() == 2
    }
    provide { std.sys.Clock.Live, sql.sqlite.Memory, Box, orm.OnSql, History(), app.Buried() } {
        app.fill()?
        assert orm.objects<app.Incident>().delete()? == 2
        assert Post.sent() == 2
    }
}
```
