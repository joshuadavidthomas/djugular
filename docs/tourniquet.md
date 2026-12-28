# Feature flags

> [!WARNING]
> tourniquet isn't built yet. This page describes the plan.

tourniquet is feature flags: cut off a feature in an emergency or roll it out gradually while your site is running. Open the lake to a few counselors, see how many come back, and close it again without a deploy.

## Add a flag

Flags are an enum:

```blood
@derive(Eq, Show, hemorm.Choices)
pub enum Flag { NightSwimming, BuddySystem }

pub fn night_swim() -> http.Response needs { djugular.Web, djugular.tourniquet.Switches } fails { djugular.Error, hemorm.Error } {
    if !djugular.tourniquet.is_on(Flag.NightSwimming)? { fail djugular.Error.NotFound }
    http.Response.text(200, "Stay where the lifeguard can see you.")
}
```

Add `djugular.tourniquet.app<Flag>()` to `apps`, and provide `djugular.tourniquet.Database` in `main`. Every flag starts off.

When you're done with one, delete it from the enum. Each place that still asks about it stops compiling, so you can't leave one behind.

## Turn it on

The admin lists your flags, and each can be on for:

| | |
|---|---|
| Nobody | How it starts |
| Everybody | |
| Staff | People with `is_staff` |
| Some people | The users and groups you pick |
| A share of visitors | Say 10%. A visitor who has it keeps it, and going to 20% adds people without swapping anybody |

`blood run -- flag NightSwimming off` does the same without the admin, for when something is wrong and you're in a hurry. The next request sees the change.

> [!IMPORTANT]
> A flag isn't a permission. To keep people away from something for good, use [permissions](auth.md#permissions).

## In a template

A template can't ask, because templates never run queries. Ask in the view, and put the answer in the page's struct.

## In a test

Provide the flags that are on, and the rest are off:

```blood
test "the lake can be opened" {
    provide {
        djugular.Host
        djugular.Config(settings())
        hemorm.Memory
        templatelet.Dir("templates")
        djugular.Request.Of(djugular.testing.get("/lake/"))
        djugular.tourniquet.On(["NightSwimming"])
    } {
        assert djugular.tourniquet.is_on(Flag.NightSwimming)?
        assert !djugular.tourniquet.is_on(Flag.BuddySystem)?
    }
}
```
