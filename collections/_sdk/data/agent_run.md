---
title: "AgentRun"
slug: "data-agent-run"
excerpt: "Canvas SDK AgentRun"
hidden: false
---

## Introduction

The `AgentRun` model is the platform's record of one [agent](/sdk/agents/) run, from the moment its `RunAgentEffect` is checked to the moment the run ends. A plugin reads the records of its own agents. Use them to follow a run you started, such as a chat reply a UI is waiting on, and to find out why a run failed. Each record's `id` is the `run_id` of the `RunAgentEffect` that started the run. Inside the run, the agent has it as `self.run_id`.

Three models hang off each run:

- `AgentRunSubject`: one row for each part of the run's subject other than its patient, such as its note or claim.
- `AgentRunToolCall`: one row for each tool call the run's tool loop made, with no arguments or results.
- `AgentRunProposal`: one row for each change the agent [proposed for approval](/sdk/agents-lifecycle/#approve-before-write).

The records hold no chart content. Canvas keeps them for 90 days, then drops each run with its subjects, tool calls, and proposals. See [Auditing](/sdk/agents-auditing/) for what the platform records and what to record yourself.

## Basic usage

To get a run by its id, use the `get` method on the `AgentRun` model manager:

```python
from canvas_sdk.v1.data import AgentRun

run = AgentRun.objects.get(id="0f8c2a6e-4b1d-4c3e-9a7f-2d5e6b8c1a90")
```

## Filtering

Runs can be filtered by any attribute that exists on the model.

### A staff member's runs of one agent

```python
from canvas_sdk.v1.data import AgentRun, Staff

staff = Staff.objects.get(id="4150cd20de8a470aa570a852859ac87e")

runs = AgentRun.objects.filter(
    plugin_name="my_plugin",
    agent_id="my_plugin.agents.chat:ChatAgent",
    staff=staff,
).order_by("-queued_at")
```

### Runs about a claim

The run's patient is on the run itself. Every other part of its subject is an `AgentRunSubject`:

```python
from canvas_sdk.v1.data import AgentRun

claim_runs = AgentRun.objects.filter(
    subjects__kind="claim", subjects__ref_id="5a9f3c1e-7b2d-4e8a-b6c4-1d0e9f8a7b6c"
)
```

### Failed runs and their tool calls

```python
from canvas_sdk.v1.data import AgentRun, AgentRunStatus

for run in AgentRun.objects.filter(plugin_name="my_plugin", status=AgentRunStatus.FAILED):
    failed_calls = run.tool_calls.filter(ok=False).values_list("name", "error_type")
```

### A run's pending proposals

```python
from canvas_sdk.v1.data import AgentRunProposal, AgentRunProposalStatus

pending = AgentRunProposal.objects.filter(
    run__id="0f8c2a6e-4b1d-4c3e-9a7f-2d5e6b8c1a90",
    status=AgentRunProposalStatus.PENDING,
)
```

## Attributes

### AgentRun

| Field Name | Type | Description |
|---|---|---|
| id | UUID | The `run_id` of the `RunAgentEffect` that started the run |
| plugin_name | String | The plugin the agent belongs to |
| agent_id | String | The agent's class path, such as `my_plugin.agents.chat:ChatAgent` |
| handler_name | String | The handler that returned the `RunAgentEffect` |
| scope | String | The effect's `scope`, such as `patient_and_staff` |
| scope_key | String | The key the platform derived from the scope, which `load_state` receives |
| patient | [Patient](/sdk/data-patient/#patient) | The run's patient, or the claim's patient for a run about a claim; empty for a run about no patient |
| staff | [Staff](/sdk/data-staff/#staff) | The staff member the run acted for; empty for a run a patient or Canvas Bot started |
| capabilities | Array of strings | The [capabilities](/sdk/agents-lifecycle/#capabilities) the platform granted the run, such as `revenue` |
| status | [AgentRunStatus](#agentrunstatus) | Where the run stands |
| error_kind | String | Why a run failed, such as `LLM_REFUSED`; see [Troubleshooting failed runs](/sdk/agents-auditing/#troubleshooting-failed-runs) |
| error | String | A short description of why the run failed or was refused |
| queued_at | DateTime | When the run was queued |
| started_at | DateTime | When the run last started; empty until it does |
| finished_at | DateTime | When the run ended; empty until it does |
| attempts | Integer | How many times the run waited because another run held its scope or the plugin runner was busy |
| model_calls | Integer | How many model calls the run made |
| stop_reason | String | How the run's last tool loop ended: `end_turn`, `max_turns`, `call_limit`, or `unexpected` |
| effects_returned | Integer | How many effects the agent returned |
| effects_dropped | Integer | How many of them the tool grant dropped |
| effects_applied | Integer | How many the platform applied |

### AgentRunSubject

| Field Name | Type | Description |
|---|---|---|
| run | [AgentRun](#agentrun) | The run; a run's rows are `run.subjects` |
| kind | String | The part of the subject: `note`, `claim`, or `document` |
| ref_id | String | The `id` of the record it names, as the `RunAgentEffect` carried it |

### AgentRunToolCall

| Field Name | Type | Description |
|---|---|---|
| run | [AgentRun](#agentrun) | The run; a run's rows are `run.tool_calls` |
| seq | Integer | The call's place in the run, from 0 |
| name | String | The tool's name |
| ok | Boolean | Whether the call succeeded |
| error_type | String | The exception type when the call failed |
| duration_ms | Integer | How long the call took, in milliseconds |

### AgentRunProposal

| Field Name | Type | Description |
|---|---|---|
| id | UUID | The proposal's id, which [DecideAgentProposal](/sdk/agents-lifecycle/#approve-before-write) takes |
| run | [AgentRun](#agentrun) | The run that proposed it; a run's rows are `run.proposals` |
| plugin_name | String | The plugin the agent belongs to |
| agent_id | String | The agent's class path |
| tool | String | The tool the model called |
| arguments | JSON | The arguments the model passed, for a plugin's approval card |
| effect_types | JSON | The effect types of the changes that apply together on approval, in order |
| staff | [Staff](/sdk/data-staff/#staff) | The staff member the run acted for, the only one who may decide |
| patient | [Patient](/sdk/data-patient/#patient) | The run's patient |
| status | [AgentRunProposalStatus](#agentrunproposalstatus) | Where the proposal stands |
| created_at | DateTime | When the proposal was held |
| expires_at | DateTime | When a pending proposal expires, one hour after it was held |
| decided_at | DateTime | When the requester approved or denied it; empty until then |
| reason | String | The requester's reason for a denial, or why an approved change failed to apply |

## Enumeration types

### AgentRunStatus

| Value | Label | Meaning |
|---|---|---|
| `queued` | Queued | Waiting to start, or waiting again before a retry |
| `running` | Running | Holding its scope and running |
| `succeeded` | Succeeded | Finished, with its effects applied |
| `failed` | Failed | Ended without applying its effects; `error_kind` and `error` say why |
| `refused` | Refused | Never queued, because the `RunAgentEffect` failed the platform's checks |
| `abandoned` | Abandoned | Ran out of time, lost its scope, or its worker stopped |
| `gave_up` | Gave up | Waited too long for its scope or a free plugin runner |

### AgentRunProposalStatus

| Value | Label | Meaning |
|---|---|---|
| `pending` | Pending | Waiting for the requester to decide |
| `approved` | Approved | Approved, with its changes applied |
| `denied` | Denied | Denied by the requester |
| `failed` | Failed | Approved, but its changes could not apply |
| `expired` | Expired | Not decided within an hour |
