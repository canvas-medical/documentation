---
title: "Auditing"
slug: "agents-auditing"
excerpt: "What the platform captures automatically, and what you should capture yourself."
---

Agent runs need an audit trail for two distinct purposes — billing
and operations on one side, "what did the agent do, and why" on the
other. Those two needs have different shapes, different schemas,
different retention requirements, and different owners. The Agent
Development Kit splits the responsibility along that line.

## Platform-owned audit (skeleton)

The platform captures structural facts about every run: things that
have a stable schema, are needed for billing or abuse detection
regardless of what the agent author wrote, and have predictable
retention. You don't need to do anything to enable these — they
happen automatically for every run.

Captured today:

- **Run records**: one `AgentRun` record per run, which your plugin
  can read (see [Reading run records](#reading-run-records) below).
  It holds the agent, the triggering handler, the scope, the run's
  patient and requester, the capabilities it was granted, and the
  run's status: `queued`, `running`,
  `succeeded`, `failed`, `refused`, `abandoned`, or `gave_up`; a run
  whose worker stopped reads as `abandoned` as soon as its hold on the
  scope expires. It also holds why a run failed or was refused, when
  it was queued, started, and finished, how many times it waited for
  its scope or a free worker, how many model calls it made, how its
  last tool loop ended, and how many effects it returned, had dropped
  by its tool grant, and applied.
  The rest of the run's subject, such as its note or claim, is one
  `AgentRunSubject` row per kind, so `AgentRun.objects.filter(subjects__kind="claim", subjects__ref_id=claim_id)`
  finds the runs about a claim.
  Runs that never reach your agent are recorded too: a subject that
  fails the platform's checks, a run that gave up waiting for its
  scope, and one whose worker died.
- **Tool-call envelope**: for every tool call `run_tool_loop` makes,
  sub-agents included, the tool's name, whether it succeeded, the
  exception type when it did not, and how long it took. Arguments and
  results are left out: they carry chart content, and only you know
  what is worth keeping (see below). A change the agent proposes for
  approval is the exception: its `AgentRunProposal` keeps the tool's
  arguments and the changes the call staged for the same 90 days. An agent that calls the model
  without `run_tool_loop` gets a record without these or how its tool
  loop ended. Its model-call count still includes every call
  through `gateway.client()`.
- **LLM usage**: Canvas's inference gateway records every call in its
  usage ledger: model, token counts by cache class, and cost, against
  your organization's inference account. It retains no request or
  response bodies.
- **LLM call attribution**: the ledger also records the instance,
  plugin, agent, and `run_id` behind each call. Canvas can join a run to
  its LLM calls by that `run_id`. Canvas holds the ledger, and your
  plugin can't read it.
- **Effect audit**: each effect the agent returns is applied like any
  other plugin effect and recorded in Canvas's security audit trail.
  Those events name the clinician whose action started the run, your
  plugin, and the agent class, and carry the `run_id` as their
  correlation id, so one id joins a run's record and its chart changes.
  For a run started in a request, the events also carry what that
  request's own events would: its source address and user agent, an
  admin impersonating the clinician, and the person behind a shared
  login. Canvas keeps these on the run's record with the request's id,
  which ties the run to the request that started it. They aren't among
  the `AgentRun` fields your plugin reads.
- **Logs and errors**: the platform logs each run's start and finish,
  and unexpected exceptions go to Sentry, tagged with the agent ID.

The platform records run records and the effect audit itself, around
the run, so agent code can neither skip nor alter them. The tool-call
envelope comes from `run_tool_loop`, so an agent that calls the model
without it has none. The model-call count comes from the gateway's
client.

The skeleton is the safety net. Even if your plugin captured zero
domain audit data, the platform's records answer: how many times did
this agent run, what was the success rate, how long did it take, how
much did it cost. That's enough to investigate basic ops questions
or notice that an agent is misbehaving. It is *not* enough to answer
"why did the agent recommend X for this patient" — that's your job.

Run records are kept for 90 days. The platform stores them by day
and drops each day once all of it is older than that. A run's
subjects, tool calls, and proposals are stored and dropped with it,
including the `AgentRunProposal` that records who approved or denied a
commit or lab report, and when. If your practice needs approval
decisions kept longer, raise it in your compliance review alongside
how you keep signatures and audit logs.

### Reading run records

[`AgentRun`, `AgentRunSubject`, and `AgentRunToolCall`](/sdk/data-agent-run/)
are data models in `canvas_sdk.v1.data`. A run's record has the `run_id` its
`RunAgentEffect` generated, so a handler can return that id to a UI and
the UI can follow the run:

```python?partial=true
from canvas_sdk.effects.agent import RunAgentEffect
from canvas_sdk.v1.data import AgentRun

run = RunAgentEffect(
    agent_id="my_plugin.agents.chat:ChatAgent",
    scope=RunAgentEffect.Scope.PATIENT_AND_STAFF,
    patient_id=patient_id,
    trigger_payload={"user_message": message},
)
# Return str(run.run_id) with the 202. When the UI asks, check that run_id is a
# UUID (answer 400 if not), and look up only the logged-in staff member's runs:
record = AgentRun.objects.filter(
    id=run_id,
    plugin_name="my_plugin",
    staff__id=logged_in_staff_id,
).first()
record.status       # "queued" until the run starts, then "running", then final
record.error_kind   # for a failed run, such as "LLM_REFUSED" or "PERMISSION_DENIED"
record.tool_calls.values_list("name", "ok")
```

Inside a run, the agent has its record's id as `self.run_id`.

A change an agent [proposed for approval](/sdk/agents-lifecycle/#approve-before-write)
is an [`AgentRunProposal`](/sdk/data-agent-run/#agentrunproposal),
reachable from its run as `record.proposals`.
A plugin reads the run records and proposals of its own agents.
It records the tool and arguments that proposed it, the effect types of
the changes that apply together on approval (`effect_types`, in order),
the staff member who decides it, its `status`, when it was decided
(`decided_at`), and the requester's `reason` for a denial or the cause of
a failure.

### Troubleshooting failed runs

A run that didn't do what you expected leaves its reason on its
`AgentRun` record: its `status`, its `error_kind`, and its `error`, a
short description. Read them from the record, as above.

| `error_kind` | Cause | Retried | What to do |
|---|---|---|---|
| `LLM_NOT_CONFIGURED` | `INFERENCE_GATEWAY_URL` or `INFERENCE_GATEWAY_KEY` isn't set, or the URL isn't Canvas's inference gateway | No; the run fails before your agent is instantiated | Set both [plugin variables](/sdk/agents/#credentials), with the URL `https://inference.canvasmedical.com` |
| `LLM_UNAVAILABLE` | The gateway or Anthropic was unreachable, rate-limited (429), or returned a server error | Up to twice, 30 and then 60 seconds later; the run shows as `queued` while it waits | Nothing, if a retry succeeds. A run that still fails is `failed`; start it again later |
| `LLM_REFUSED` | The gateway refused the call. Causes include a spending limit (402), a model your organization hasn't enabled (404), a bad key (401), and a request it doesn't serve (400) | No | Read the [plugin logs](/sdk/plugin-logs/) for the gateway's message, then fix the model, key, or request |
| `PERMISSION_DENIED` | An effect the run returned is one its requester couldn't make, or [breaks a limit every run is held to](/sdk/agents-lifecycle/#effects-every-run-is-held-to) | No; none of the run's effects apply | `error` names each refused effect and why. Hide the tool from requesters who can't use it with `required_permissions`, or keep the effect on the run's patient |
| `TOO_MANY_EFFECTS` | The run returned more than 500 effects | No; none apply, and its state isn't saved | Split the work across more runs |
| `AGENT_NOT_LOADED` | The plugin runner hasn't loaded the agent: it's still starting, the plugin is disabled, or the agent was refused | While the runner starts, for up to 10 minutes; at once otherwise | Check that the plugin is enabled and the agent is listed under `components.agents` in its manifest |
| `AGENT_LOCKED` | Another run held the run's scope too long | Yes, with backoff, then once more when the hold expires; then the run is `gave_up` | Choose a narrower [scope](/sdk/agents-lifecycle/#concurrency), or shorten the runs that hold it |
| `RUNNER_BUSY` | The instance was running its share of agent runs too long | Yes, with backoff; then the run is `gave_up` | Start the run again later, or spread batch work out |
| `EXTENDED_RUNS_BUSY` | Other runs that asked for more than 10 minutes held the plugin runner's places for them too long | Yes, with backoff; then the run is `gave_up` | Lower `run_seconds` if the work allows, or start the run again later |

Some failures leave `error_kind` empty:

- **An exception in your agent's code**, or a run that ran out of time,
  is `failed` or `abandoned` with no `error_kind`. The
  [plugin logs](/sdk/plugin-logs/) carry the exception.
- **A refused run**, such as one whose subject failed a check, is
  `refused`, and `error` says which check.
- **An effect that failed to apply** fails the run with no effects
  applied, and `error` names the exception type.

An effect the run returned that no granted tool stages is dropped, not
refused: the run still succeeds. The [plugin logs](/sdk/plugin-logs/)
name each dropped effect, and the record's `effects_dropped` counts them.

A run that's retried goes from `running` back to `queued` while it
waits, so don't treat `queued` after `running` as a new run.

## Plugin-owned audit (semantic)

Why an agent did what it did — and what specifically it looked at to
decide — is content only you can reason about. Canvas doesn't know
your agent's intent; the platform can capture the structural facts
of a run but it can't tell whether the recommendation was a *good*
recommendation, or whether the agent's tool calls actually informed
the decision.

You own this layer. Typical things to capture:

- The agent's stated rationale (a natural-language explanation of
  why it did what it did).
- The specific chart facts the agent grounded its decision in
  ("recommended an A1c recheck because last value was 9.2 in March,
  no recheck since").
- Tool results that informed the decision, when they're not
  reconstructable from the patient's current chart state.
- Inputs from the clinician, for user-initiated agents.
- The model's final response text, for conversational agents.

These don't have a one-size-fits-all schema — they're agent-specific
and you should design them around the questions you expect to need
to answer.

### Recommended pattern

Keep a Custom Data table of what only your agent knows, one row per
run, keyed by `self.run_id` so it joins the platform's record. The
status, timing, and counts are already on that record, so your row
holds the meaning:

```python
from django.db.models import JSONField, TextField

from canvas_sdk.v1.data.base import CustomModel


class AdvisorDecision(CustomModel):
    """Why one run of the advisor did what it did. Plugin-owned semantic audit."""

    run_id = TextField()
    rationale = TextField(blank=True, default="")
    grounding_facts = JSONField(default=dict)
```

Write it from `run()`, where the reasoning is, or from a lifecycle hook
(see [Lifecycle](/sdk/agents-lifecycle/#optional-hooks)):

```python?partial=true
def on_run_end(self, result):
    AdvisorDecision.objects.create(
        run_id=self.run_id,
        rationale=self._rationale,
        grounding_facts=self._grounding_facts,
    )
```

Lifecycle hook failures are caught and logged by the platform — a
broken audit path can't crash the underlying run.

## Retention of your own audit data

Default retention for Custom Data tables is "as long as the plugin
is installed." For audit tables, that default is wrong — clinical
data accumulates indefinitely, your storage bill follows, and
de-identification and deletion requests become expensive to honor
on data you didn't need to keep.

Plan your own retention. Two pragmatic approaches:

1. **Compact aggressively.** Store enough to answer "what happened
   on this run" for, say, 30 days; compact older runs into per-day
   aggregates (count, error rate, average duration, p95 cost) and
   drop the originals.
2. **Project, then prune.** For "what did the agent decide for this
   patient" queries, the answer often lives in *clinical state*
   (a Task, a recommendation, a draft command) not in the audit
   log itself. Audit-log rows are scaffolding; once their
   information is reflected in chart state, the audit row can be
   dropped without losing the decision.

The shape that's almost always wrong: retaining everything forever
because nobody decided otherwise.

## Evals and replay

To evaluate prompt changes against historical runs, you need the
agent's `trigger_payload`, the patient's chart state at run time (which
Canvas already retains), and either the prompt + tool definitions
the agent used or — better — a deterministic pin on the agent class
+ tool registry so you can rebuild them.

The audit-log row + chart state usually gets you there.

## Splitting platform vs plugin in practice

A useful test: if you removed your agent and replaced it with a
different agent at the same trigger, which audit data would still
be useful?

- Cost, token counts, run durations, error rates, scope contention
  — useful regardless of the agent. **Platform-owned.**
- "The agent saw an A1c of 9.2 and proposed a recheck in 3 months"
  — only meaningful in the context of this specific agent and its
  decision logic. **Plugin-owned.**

Your audit row can leave out what the run record already holds and
join it on `run_id` instead. Keep a structural fact in your row when
you need it beyond the run record's 90 days, or alongside the
reasoning it explains.
