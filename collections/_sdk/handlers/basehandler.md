---
title: "Base Handler"
slug: "handlers-basehandler"
excerpt: "Respond to system events with a list of effects."
hidden: false
---

The `BaseHandler` is the simplest of all handlers. Specify which events you
are interested in, then provide the code to execute when one of those events
is emitted. All the [handlers](/sdk/handlers/) inherit from `BaseHandler`, and
many of yours will too.

{% include compute-availability-warning.html %}

## Handling Events With `BaseHandler`

To create a class that responds to one or more events, inherit from
`BaseHandler`, set the `RESPONDS_TO` constant, and implement the `compute()`
method.

```python
from canvas_sdk.events import EventType
from canvas_sdk.handlers.base import BaseHandler

class MyEventHandler(BaseHandler):

    RESPONDS_TO = EventType.Name(EventType.TASK_CREATED)

    def compute(self):
        # Your code goes here!
        return []
```

You can respond to one event, or several. To respond to multiple events, set
`RESPONDS_TO` to a list of [event types](/sdk/events/).

```python?partial=true
# Respond when tasks are created:
RESPONDS_TO = EventType.Name(EventType.TASK_CREATED)

# Respond when tasks are created OR updated:
RESPONDS_TO = [
    EventType.Name(EventType.TASK_CREATED),
    EventType.Name(EventType.TASK_UPDATED),
]
```

The `compute()` method must return a list of [Effects](/sdk/effects/). That list can be empty,
of course. You have access to event information with `self.event`,
`self.target`, and`self.context`, as well as configuration information for
your plugin with `self.secrets` and for the running instance with `self.environment`. You can use
our [Data Module](/sdk/data/) to retrieve additional information at runtime.

## Keep your handler fast

Your handler's entry point, `compute()` here or `handle()` for an
[Action Button](/sdk/handlers-action-buttons/), runs synchronously on a bounded
pool of plugin workers. Each container that runs your Canvas instance has its own
pool: every web container that answers requests, and the worker container that
runs background tasks. An instance with two web containers has two web pools.
See [Worker pool capacity](#worker-pool-capacity) for the pool size. Whatever
you do inside it occupies one of those workers until it returns. Fast handlers free their worker
in milliseconds; slow handlers hold it, and a handler that blocks on a slow or
unavailable external dependency holds it for a long time. When enough handlers
are blocked at once, the pool is exhausted and the instance can no longer
respond to requests — providers experience this as the entire application
becoming inaccessible, not just your plugin.

This matters most when your handler responds to a high-frequency event (for
example, a note-state-change or task event that fires throughout the day) and
does work that can hang:

- **Calls to external HTTP APIs**, including LLM providers. These are the most
  common cause of instance-wide slowdowns, because a single provider-side
  outage turns every one of your handler invocations into a multi-second (or
  multi-minute) hang at the same time.
- **Long timeouts combined with retries.** A 300&nbsp;second timeout retried a
  few times can pin one worker for over ten minutes per event.
- **Inefficient database queries.** Unbounded result sets, N+1 query patterns,
  and missing `select_related`/`prefetch_related` turn a fast-looking handler
  into a slow one as a patient's or instance's data grows. Filter and paginate
  with the [Data Module](/sdk/data/), fetch only the fields you need, and follow
  foreign keys with `select_related`/`prefetch_related` instead of looping.
- **Heavy synchronous computation** that doesn't yield.

### Worker pool capacity

Plan load tests and traffic around these values. They are current defaults,
and Canvas can change them for an instance, so treat them as a starting point
rather than a guarantee:

- **Pool size.** Each pool has 9 threads by default. Agent runs can use up to
  4 of them at once, so at least 5 are always available to your other handlers.
  When no agents are running, handlers can use all 9.
- **Requests beyond the pool size wait.** When every worker in a pool is busy,
  the next request waits in line for a free worker. The plugin runner doesn't
  reject it. Agent runs are the exception: when 4 are already running, Canvas
  turns a new one away and tries it again later. The run fails if the pool stays
  full of agent runs for too long.
- **Synchronous SimpleAPI requests share the pool.** A
  [SimpleAPI](/sdk/handlers-simple-api/) request runs on the pool of the web
  container that received it, alongside your event handlers. A request sent
  with the `Prefer: respond-async` header, described in
  [Asynchronous requests](/sdk/handlers-simple-api-http/#asynchronous-requests),
  runs on the worker container instead. So do effects you chain with
  [`.set_async()`](/sdk/effects/#async-execution).
- **No handler execution timeout.** Canvas doesn't stop a handler that runs
  long. A synchronous request is limited only by your instance's web request
  timeout, 120 seconds by default.
- **Outbound HTTP calls.** Each request made with the SDK
  [`Http`](/sdk/utils/#making-requests-with-http) helper times out after at most
  30 seconds.

### Move slow work off the synchronous path

The platform can run effects asynchronously so they don't block the event that
produced them:

- Chain [`.set_async()`](/sdk/effects/#async-execution) on any effect to have
  the platform run it as a deferred task, with optional delay and retries. This
  is the right tool for **fire-and-forget side effects** (kick off a webhook,
  schedule a downstream write).
- Use the [`HttpRequestEffect`](/sdk/effect-http-request/) to have the platform
  make an HTTP call on your behalf — chained with `.set_async()` so the
  platform's async runner manages the delay, retries, and backoff instead of
  your handler blocking on the network.

Note that `set_async()` defers *effects*, not `compute()` itself — `compute()`
always runs synchronously. A raw blocking call made *inside* `compute()` (for
example, a `requests.post(...)` directly to a third-party API) still pins the
worker, regardless of whether the effects you return are async. If your handler
needs to "call an external service, read the result, then decide what to do,"
decompose it: a thin synchronous handler that emits an async effect to a
[SimpleAPI](/sdk/handlers-simple-api/) callback route, and let that route do the
slow work off the event path and apply its effects when it finishes.

If you genuinely cannot move the work off the synchronous path, at minimum cut
the reach of a failure: use a short timeout, limit retries, and gate the handler
so it only runs for the cases that truly need it.

<br/>
<br/>
<br/>
