# Background tasks

> [!WARNING]
> This describes tasks as they should be. None of it is built yet.

A task is work to do after the response, such as sending mail. List your tasks in an enum:

```blood
@derive(std.Json)
pub enum Task {
    Welcome { user_id: i64 }
    BuryTheRest
}
```

Queue one from a view:

```blood
fn after_sign_up(user: djugular.auth.User) needs { djugular.tasks.Queue } fails { djugular.Error } {
    djugular.tasks.enqueue(Task.Welcome { user_id: user.id })?
}
```

Then say what each one does:

```blood
pub layer CampTasks: djugular.tasks.Runner needs { hemorm.Db, djugular.mail.Mailer } {
    fn run(task: str) -> () fails { djugular.Error, hemorm.Error } {
        let next: Task = djugular.tasks.read(task)?
        match next {
            .Welcome { user_id } => {
                let user = djugular.auth.User.objects().filter { u => u.id.eq(user_id) }.get()?
                djugular.mail.send(djugular.mail.Message { to: [user.email], subject: "Welcome", body: "Lights out at nine." })?
            }
            .BuryTheRest => {
                let _ = Incident.objects().filter { i => i.status.eq(.Unexplained) }.delete()?
            }
        }
    }
}
```

Pass an id, not a row. The row may change before the task runs.

This isn't Django's `@task`, because Blood can't keep a list of functions that use the database. In return, a task you forget to handle doesn't compile.

## Run them

Provide `CampTasks` and a queue in `main`:

| Provide | What happens |
|---|---|
| `djugular.tasks.Database` | Tasks wait in your database until `blood run -- runworker` runs them |
| `djugular.tasks.Immediate` | They run right away, while you work on your site and in tests |

Queue a task inside `hemorm.atomic`, and it's queued only if the transaction is saved. A task that fails is tried again, so write each one so that running it twice does no harm.
