---
title: "CronTask"
slug: "handlers-crontask"
excerpt: "Canvas SDK CronTasks offer scheduled code execution."
---

You can write a handler that subclasses `CronTask` to execute code on a
schedule. You might use this to automate reporting on task performance (every
hour, send the number of tasks created during the previous hour, and the
number of tasks completed during the previous hour), to send birthday wishes
to your patients (at 7am every morning, find patients born on this day and
send them an email wishing them a happy birthday), or to send customized
appointment reminders (every hour, find appointments that start on this hour
the following day and send the patients of those appointments a message that
says "Dr. X is looking forward to seeing you at (location) at (time)").

## Example

This example `CronTask` shows an extremely basic example that just logs the
time. You can see the critical pieces here:
- Subclass `CronTask`
- Set your `SCHEDULE` with a cron string
- Implement an `execute` method with the code you want to schedule to run,
  returning a list containing any effects you want to return, or an empty list
  if you do not wish to return any effects.

```python
from canvas_sdk.handlers.cron_task import CronTask
from canvas_sdk.effects import Effect

from logger import log


class LogTheTime(CronTask):
    # A cron string.
    #           ┌───────────── minute (0 - 59)
    #           │ ┌───────────── hour (0 - 23)
    #           │ │ ┌───────────── day of the month (1 - 31)
    #           │ │ │ ┌───────────── month (1 - 12)
    #           │ │ │ │ ┌───────────── day of the week (0 - 6) (Sunday to Saturday)
    #           │ │ │ │ │
    #           │ │ │ │ │
    #           │ │ │ │ │
    SCHEDULE = "* * * * *"  # Run every minute, which is the most frequently something can run.

    def execute(self) -> list[Effect]:
        # The current timestamp can be found as an iso8601 string in
        # `self.target`
        log.info(f"The current time is {self.target}")

        # We don't need to return any effects
        return []
```

### Output
Here's what this scheduled task would output in the logs:

`INFO 2024-07-18 18:47:00,000 The current time is 2024-07-18T18:47:00.000000+00:00`

## Overlapping and duplicate runs

Canvas sends one [CRON](/sdk/events/#other-events) event at the start of
every minute, with that minute as its `target`. Each `CronTask` runs
`execute()` when the minute matches its `SCHEDULE`. A run that takes a long
time behaves like this:

- **The same minute doesn't run twice at once.** If Canvas dispatches a minute
  again while that minute's run is still in progress, it skips the second run.
- **A failed run isn't retried.** Canvas doesn't run a minute again after its
  run fails or is cut off. The next matching minute runs as scheduled.
- **Runs for different minutes can overlap.** Canvas doesn't wait for one run
  to finish before it starts the next. If `execute()` takes longer than the
  time between its scheduled runs, the next run can start while the previous
  one is still going.
- **Effects are applied after every handler for the minute returns.** Canvas
  applies the effects of a minute's run once every `CronTask` that responds to
  the event has returned. A handler that raises an exception loses only its own
  effects. A run that ends before every handler returns, for example at the
  12-hour time limit on a run, applies none of its effects.

Write `execute()` so that an overlapping or repeated run does no harm:

- Check current state before you return effects, and skip work that an earlier
  run already did.
- Keep your own lock or marker, such as a flag in an
  [AttributeHub](/sdk/custom-data-attribute-hubs/) or a row in a
  [CustomModel](/sdk/custom-data-custom-models/). Skip the run while another
  run holds it. The
  [run lock](/guides/using-attribute-hubs-for-plugin-state/#run-lock) in
  Using AttributeHubs for Plugin State shows this pattern.

A shorter `execute()` is also less likely to overlap the next run.
[Keep your handler fast](/sdk/handlers-basehandler/#keep-your-handler-fast)
explains how to move slow work off the synchronous path.

<br/>
<br/>
<br/>
