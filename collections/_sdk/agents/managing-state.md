---
title: "Managing State"
slug: "agents-managing-state"
excerpt: "Three patterns for persisting agent state across runs."
---

`AgentState` itself is intentionally thin — it's a dataclass holding a
`data: dict[str, Any]` that the framework hands to `run()` and
collects back from it. The interesting decision is *what* you store
and *where*, and the answer depends on what your agent actually needs
to remember.

Three patterns cover the common cases. They share the same
`load_state` / `run` / `save_state` contract — only what those methods
do differs.

## Pattern 1: Stateless

The agent has no memory of prior runs. Every invocation reads the
patient's current chart fresh, makes a decision, emits effects. This
is the simplest pattern and the right starting point.

```python?partial=true
class PlanDrafter(AgentPlugin):
    """Drafts a Plan command on a new note. No state between runs."""

    def load_state(self, scope_key):
        return AgentState()

    def run(self, state, gateway, trigger_payload):
        result = self.run_tool_loop(gateway, system=SYSTEM_PROMPT, messages=messages)
        return AgentRunResult(state=state, effects=result.effects)

    def save_state(self, scope_key, state):
        return None
```

Use it when each run can stand on its own — the trigger fires, the
agent reads the chart, the agent emits effects, done.

## Pattern 2: Snapshot

The whole state lives in one record. `load_state` reads it,
`run()` mutates it in memory, `save_state` writes it back. Best for
agents whose state grows roughly linearly in time and is always read
as a unit — chat conversations being the canonical example.

The full message history (user turns + assistant turns + tool calls +
tool results) lives in a single JSON column. Reading the row and
writing it back is one round-trip each. A chat agent can keep one
conversation per patient and clinician, so one clinician's questions
never become another's context. Its handler
emits the run with `scope=RunAgentEffect.Scope.PATIENT_AND_STAFF`, and
the agent reads the patient from `self.subject` and the clinician from
`self.requester`:

```python?partial=true
from django.db.models import DO_NOTHING, ForeignKey, JSONField, UniqueConstraint

from canvas_sdk.agents import AgentPlugin, AgentRunResult, AgentState, window_messages
from canvas_sdk.v1.data import ModelExtension, Patient, Staff
from canvas_sdk.v1.data.base import CustomModel
from my_plugin.agents.chat_tools import tools as _registered_tools

SYSTEM_PROMPT = "You answer a clinician's questions about the patient's chart."


# Plugin-private proxies of the SDK models, for this plugin's foreign keys.
# See Extending SDK Models.
class PatientProxy(Patient, ModelExtension):
    pass


class StaffProxy(Staff, ModelExtension):
    pass


class Conversation(CustomModel):
    """One row per patient and clinician, holding the message history as JSON."""

    class Meta:
        constraints = [UniqueConstraint(fields=["patient", "staff"], name="conversation_patient_staff")]

    patient = ForeignKey(PatientProxy, to_field="dbid", on_delete=DO_NOTHING)
    staff = ForeignKey(StaffProxy, to_field="dbid", on_delete=DO_NOTHING)
    messages = JSONField(default=list)


class ChatAgent(AgentPlugin):
    tools = _registered_tools

    def load_state(self, scope_key):
        conversation = Conversation.objects.filter(
            patient__id=self.subject.patient_id, staff__id=self.requester.staff_id
        ).first()
        return AgentState(data={"messages": list(conversation.messages) if conversation else []})

    def run(self, state, gateway, trigger_payload):
        messages = [*state.data["messages"], {"role": "user", "content": trigger_payload["user_message"]}]
        result = self.run_tool_loop(gateway, system=SYSTEM_PROMPT, messages=messages)
        # The history plus this run's turns, trimmed so the stored row stays bounded.
        state.data["messages"] = window_messages(result.messages)
        return AgentRunResult(state=state, effects=result.effects)

    def save_state(self, scope_key, state):
        Conversation.objects.update_or_create(
            patient=PatientProxy.objects.get(id=self.subject.patient_id),
            staff=StaffProxy.objects.get(id=self.requester.staff_id),
            defaults={"messages": state.data["messages"]},
        )
```

`PatientProxy` and `StaffProxy` are plugin-private proxies of the SDK's
`Patient` and `Staff`, so the foreign keys need no namespaced
`related_name`. See
[Extending SDK Models](/sdk/custom-data-extending-sdk-models/#approach-1-via-proxy-recommended).
The unique constraint keeps one row per patient and clinician even if
two saves race, and `update_or_create` writes to that row.

The tools, the conversation the run loads, and the record it saves all
use `self.subject` and `self.requester`, so they always belong to the
same patient and clinician.

Because runs on the same scope go one at a time, `load → run → save`
can't interleave with another run that read the same baseline.

**State is saved before Canvas applies the run's effects.** The plugin
runner calls `save_state` when `run()` returns, and Canvas applies the
effects afterward, all or none: it refuses them all when one needs a
permission the requester lacks, applies none when the run lost its
scope, and takes back the ones already applied when one fails. A saved
conversation can then say a change was made that never reached the
chart. When the next run starts, check the status of the platform's
record of the previous run, and tell the model when its changes did not
apply:

```python?partial=true
from canvas_sdk.v1.data import AgentRun, AgentRunStatus

previous = (
    AgentRun.objects.filter(
        agent_id="my_plugin.agents.chat:ChatAgent",
        scope_key=scope_key,
        staff__id=self.requester.staff_id,
        finished_at__isnull=False,
        effects_returned__isnull=False,
    )
    .exclude(id=self.run_id)
    .order_by("-queued_at")
    .first()
)
if previous and previous.status != AgentRunStatus.SUCCEEDED:
    ...  # add a note to the conversation: its changes did not reach the chart
```

Filter on the requester as well as the scope when several staff members
share a scope, as a claim's does. A chat can add such a note to what
it sends the model and leave it out of the conversation it shows. A
change the previous run proposed for approval is not a failure: it
waits for the requester, and its `AgentRunProposal` records whether it
applied.

**Keep the history within one model call.** A conversation that grows
without bound eventually exceeds the model's context window, and every
call after that is refused. `run_tool_loop` sends the model only the
newest turns that fit a size budget, starting on a plain user message
so a tool result is never sent without its tool call, and always
keeping the latest question; it still returns the full history for you
to store. Store it through `window_messages` too, as above, so the
saved conversation stays bounded as well. If you call the model
yourself, `window_messages(messages)` does the same trimming.

### Example: a chat in the chart

A chat in the chart has three parts:

- a route that starts a run and answers at once;
- the agent above;
- a route the chat pane polls until the reply is saved.

The clinician's question goes to the run as `trigger_payload`, and the
reply comes back through a second model that stores each run's reply,
one row per run. The poll route looks up the reply by the run's id, so
a reply is still there when a later question has already been
answered:

```python?partial=true
from django.db.models import DO_NOTHING, ForeignKey, JSONField, TextField, UniqueConstraint

from canvas_sdk.agents import AgentPlugin, AgentRunResult, AgentState, window_messages
from canvas_sdk.v1.data import ModelExtension, Patient, Staff
from canvas_sdk.v1.data.base import CustomModel
from my_plugin.agents.chat_tools import tools as _registered_tools

SYSTEM_PROMPT = "You answer a clinician's questions about the patient's chart."


class PatientProxy(Patient, ModelExtension):
    pass


class StaffProxy(Staff, ModelExtension):
    pass


class Conversation(CustomModel):
    """One row per patient and clinician: the history."""

    class Meta:
        constraints = [UniqueConstraint(fields=["patient", "staff"], name="conversation_patient_staff")]

    patient = ForeignKey(PatientProxy, to_field="dbid", on_delete=DO_NOTHING)
    staff = ForeignKey(StaffProxy, to_field="dbid", on_delete=DO_NOTHING)
    messages = JSONField(default=list)


class ChatReply(CustomModel):
    """One row per run: the reply it wrote."""

    class Meta:
        constraints = [UniqueConstraint(fields=["run_id"], name="chat_reply_run")]

    run_id = TextField()
    reply = TextField(default="")


class ChatAgent(AgentPlugin):
    tools = _registered_tools

    def load_state(self, scope_key):
        conversation = Conversation.objects.filter(
            patient__id=self.subject.patient_id, staff__id=self.requester.staff_id
        ).first()
        return AgentState(data={"messages": list(conversation.messages) if conversation else []})

    def run(self, state, gateway, trigger_payload):
        messages = [*state.data["messages"], {"role": "user", "content": trigger_payload["user_message"]}]
        result = self.run_tool_loop(gateway, system=SYSTEM_PROMPT, messages=messages)
        state.data["messages"] = window_messages(result.messages)
        state.data["reply"] = result.text
        return AgentRunResult(state=state, effects=result.effects)

    def save_state(self, scope_key, state):
        Conversation.objects.update_or_create(
            patient=PatientProxy.objects.get(id=self.subject.patient_id),
            staff=StaffProxy.objects.get(id=self.requester.staff_id),
            defaults={"messages": state.data["messages"]},
        )
        ChatReply.objects.update_or_create(
            run_id=str(self.run_id), defaults={"reply": state.data["reply"]}
        )
```

The routes authenticate the signed-in staff member with
`StaffSessionAuthMixin`. `POST /chat/messages` checks the patient and returns the
`RunAgentEffect` with a `202 Accepted` and the run's id. Before it
queues the run, the platform checks again that the staff member can see
the patient. `GET /chat/runs/<run_id>` reads the platform's record of the
run from the signed-in staff member's own runs. Once the run has
succeeded, it returns the reply:

```python?partial=true
from http import HTTPStatus
from uuid import UUID

from canvas_sdk.effects.agent import RunAgentEffect
from canvas_sdk.effects.simple_api import JSONResponse
from canvas_sdk.handlers.simple_api import SimpleAPI, StaffSessionAuthMixin, api
from canvas_sdk.v1.data import AgentRun, AgentRunStatus, Patient
from my_plugin.agents.chat import ChatReply

PLUGIN_NAME = "my_plugin"
CHAT_AGENT = "my_plugin.agents.chat:ChatAgent"
# The statuses a run ends in; until then the chat pane keeps polling.
FINISHED = {
    AgentRunStatus.SUCCEEDED,
    AgentRunStatus.FAILED,
    AgentRunStatus.REFUSED,
    AgentRunStatus.ABANDONED,
    AgentRunStatus.GAVE_UP,
}


def error(message, status_code):
    return [JSONResponse({"error": message}, status_code=status_code)]


class ChatAPI(StaffSessionAuthMixin, SimpleAPI):
    PREFIX = "/chat"

    @api.post("/messages")
    def ask(self):
        body = self.request.json()
        if not isinstance(body, dict):
            return error("send a JSON object", HTTPStatus.BAD_REQUEST)
        patient_id = str(body.get("patient_id") or "")
        message = str(body.get("message") or "").strip()
        if not message:
            return error("send a message", HTTPStatus.BAD_REQUEST)
        if not Patient.objects.filter(id=patient_id).exists():
            return error("no such patient", HTTPStatus.NOT_FOUND)
        run = RunAgentEffect(
            agent_id=CHAT_AGENT,
            scope=RunAgentEffect.Scope.PATIENT_AND_STAFF,
            patient_id=patient_id,
            trigger_payload={"user_message": message},
        )
        return [
            JSONResponse({"run_id": str(run.run_id)}, status_code=HTTPStatus.ACCEPTED),
            run.apply(),
        ]

    @api.get("/runs/<run_id>")
    def run_status(self):
        try:
            run_id = UUID(self.request.path_params["run_id"])
        except ValueError:
            return error("run_id must be a run's id", HTTPStatus.BAD_REQUEST)
        staff_id = self.request.headers["canvas-logged-in-user-id"]
        record = AgentRun.objects.filter(
            id=run_id, plugin_name=PLUGIN_NAME, staff__id=staff_id
        ).first()
        if record is None:
            return error("no such run", HTTPStatus.NOT_FOUND)
        answer = {"status": record.status, "done": record.status in FINISHED}
        if record.status == AgentRunStatus.SUCCEEDED:
            reply = ChatReply.objects.filter(run_id=str(run_id)).first()
            answer["reply"] = reply.reply if reply else ""
        elif record.status in FINISHED:
            answer["error_kind"] = record.error_kind
        return [JSONResponse(answer)]
```

The chat pane posts the question, then polls the run until it is done.
It stops with the error when either route rejects the request. The
platform records the run once it queues it, which can be just after the
POST returns, so the pane retries a `404` a few times before it gives
up:

```javascript
async function ask(patientId, message) {
  const base = "/plugin-io/api/my_plugin/chat";
  const started = await fetch(`${base}/messages`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ patient_id: patientId, message }),
  });
  const { run_id, error } = await started.json();
  if (!started.ok) throw new Error(error);
  let notFoundRetries = 5;
  while (true) {
    await new Promise((resolve) => setTimeout(resolve, 2000));
    const response = await fetch(`${base}/runs/${run_id}`);
    const run = await response.json();
    if (response.status === 404 && notFoundRetries-- > 0) continue;
    if (!response.ok) throw new Error(run.error);
    if (run.done) return run;  // run.reply on success, run.error_kind otherwise
  }
}
```

A run that hasn't started waits its turn on the scope, so a second
question queued behind the first is answered after it. To show that the
run is working while the pane polls, open its progress channel (see
[Showing a run's progress](/sdk/agents-lifecycle/#showing-a-runs-progress)).
When a run fails, the [run troubleshooting table](/sdk/agents-auditing/#troubleshooting-failed-runs)
says what its `error_kind` means.

The snapshot pattern is also where **prompt caching** pays off most
— the system prompt, tool definitions, and the prefix of the message
history are stable turn-to-turn. See [Prompts → Prompt caching for
cost control](/sdk/agents-prompts/#prompt-caching-for-cost-control).

## Pattern 3: State in the chart

The agent's state is records in the chart itself: the protocol cards,
tasks, or banner alerts it staged on earlier runs. `load_state` reads
those records, `save_state` does nothing, and the effects `run()`
returns are the writes.

Best for agents whose state is "the recommendations we've made over
time." Each recommendation is its own record the clinician already
sees and acts on, and the agent can update each one independently on
later runs. A longitudinal care advisor can work this way
with protocol cards (see the [Quick Start](/sdk/agents-quick-start/)):

```python?partial=true
class LongitudinalCareAdvisor(AgentPlugin):
    tools = _registered_tools  # granted @clinical_reads and add_or_update_protocol_card

    def load_state(self, scope_key):
        # The cards are the state, read through the tool the model also has.
        cards = self.tools.execute(
            "find_protocol_cards", {"plugin_name": "my_plugin"}, ctx=self.tool_context()
        )
        return AgentState(data={"cards": cards})

    def run(self, state, gateway, trigger_payload):
        # ... brief the model with state.data["cards"]; it updates them by
        # card_key and stages new ones through add_or_update_protocol_card ...
        result = self.run_tool_loop(gateway, system=SYSTEM_PROMPT, messages=messages)
        return AgentRunResult(state=state, effects=result.effects)

    def save_state(self, scope_key, state):
        return None  # the effects are the writes
```

The next run on the same scope starts only after this run's effects
have been applied, so it sees the cards this run staged.

**Trade-offs**: nothing is written if the run fails, since effects are
applied only after `run()` returns successfully; the next trigger
simply tries again. The agent is limited to what the chart can hold,
so reach for Custom Data when it needs to remember facts no chart
record captures.

This pattern works especially well because the records are useful on
their own: clinicians act on the cards, task queues pick up the tasks,
and nothing about the agent's memory is hidden in a plugin table.

## Picking a pattern

| Pattern | When |
|---|---|
| Stateless | Each run can stand alone; no learning across runs. |
| Snapshot | One coherent thing grows over time (a conversation, a session). |
| State in the chart | Discrete recommendations the clinician should see and act on, updated independently across runs. |

You can mix patterns within a plugin — different agents have different
needs.

## `AgentState` mechanics

```python
from dataclasses import dataclass, field
from typing import Any


@dataclass
class AgentState:
    data: dict[str, Any] = field(default_factory=dict)
```

The dict is yours to shape. Keep it JSON-serializable if you plan to
hand-roll storage that uses `JSONField`; otherwise any structure that
your `save_state` can persist is fine.

The state is held *only* across the boundary between `load_state` and
`save_state` — it's not implicit on `self`. (Hooks like
`on_run_start` and `on_run_end` see the agent instance but should
treat instance state as ephemeral; the run might be re-instantiated
on a different worker on retry.)

## Storage options

State has to live somewhere the next run can find it. The options the
SDK supports:

- **The chart.** Protocol cards, tasks, and banner alerts your agent
  stages through its effects, read back on the next run. Pattern 3
  above uses this.
- **[Custom Data](/sdk/custom-data/) tables** (recommended for
  durable state the chart can't hold). Your plugin declares `CustomModel` subclasses in
  its manifest; rows persist across plugin reloads. Pattern 2 above
  uses this.
- **[Caching API](/sdk/caching/)** (TTL-bounded; up to 14 days). Best
  for ephemeral state that's recoverable if lost — partial
  computation results, recently-seen tokens, etc.
- **External services** (`canvas_sdk.clients`). Plugin secrets carry
  credentials; do your own I/O. Common for integrations that need
  cross-instance state. Agent state is protected health information
  (PHI): a chat history stored with an outside service sends chart
  content to that vendor. Storing state outside Canvas is a new place
  PHI goes, so it needs your security and compliance review first.

Reach for Custom Data first when the chart itself can't hold the
state. It lives in your plugin's namespace, so it's easy to reason
about retention, and runs on the same scope never interleave their
reads and writes to it.
