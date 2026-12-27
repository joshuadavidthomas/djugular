# Background tasks

drip is background tasks. A task is work to do after the response, such as making a report or asking another site for something, and drip gets through them a little at a time. For a single message there's [`send_later`](email.md), which needs none of this.

List your tasks in an enum:

```blood
@derive(std.Json)
pub enum Task {
    Welcome { user_id: i64 }
    BuryTheRest
}
```

Queue one from a view:

```blood
fn after_sign_up(user: djugular.auth.User) needs { djugular.drip.Queue } fails { djugular.Error } {
    djugular.drip.enqueue(Task.Welcome { user_id: user.id })?
}
```

Then say what each one does:

```blood
pub layer CampTasks: djugular.drip.Runner needs { hemorm.Db, djugular.mail.Mailer } {
    fn run(task: str) -> () fails { djugular.Error, djugular.mail.Error, hemorm.Error } {
        let next: Task = djugular.drip.read(task)?
        match next {
            .Welcome { user_id } => {
                let user = djugular.auth.User.objects().filter { u => u.id.eq(user_id) }.get()?
                djugular.mail.send(.{ to: [user.email], subject: "Welcome", body: "Lights out at nine." })?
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

Add `djugular.drip.app()` to `settings.apps` (and run `migrate`), then provide `CampTasks` and a queue in `main`:

| Provide | What happens |
|---|---|
| `djugular.drip.Database` | Tasks wait in your database until `blood run -- runworker` runs them (`--once` drains due jobs and exits; `--queue NAME` filters to one queue) |
| `djugular.drip.Immediate` | They run right away, while you work on your site and in tests |

Queue a task inside `hemorm.atomic`, and it's queued only if the transaction is saved. Use `djugular.drip.enqueue_in(task, delay_secs)` to schedule a one-off delayed task. A task that fails is tried again with exponential backoff (up to 5 tries, then marked `failed` and reported, with a "Retry failed jobs" action in [the admin](morgue.md)), so write each one so that running it twice does no harm.

## Run one on a schedule

Give your app a list of tasks and when to queue them:

```blood
pub fn app() -> djugular.App {
    djugular.App {
        name: "camp"
        models: [Incident.model()]
        schedule: [djugular.drip.cron("head_count", "0 21 * * *", Task.BuryTheRest)]
    }
}
```

That's nine every night, in the `time_zone` from your settings. The times are written as cron does: minute, hour, day, month, weekday.

`runworker` queues them. You can run several workers, and each task is still queued once. If none was running at nine, the task is queued once when one starts, however many nights it missed. The admin shows when each last ran, and has a button to run it now.
