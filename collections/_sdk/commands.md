---
title: "Commands"
---

The commands module lets you create and update commands within a specific note in Canvas. Commands are the building blocks of many end-user workflows in Canvas, including nearly all clinical workflows for documentation, like HPIs and questionnaires, as well as orders like prescriptions, labs, and referrals. Each Command class can be instantiated in your plugin and used to build a new command instance within a specific note or update an existing instance. The commands are then displayed in real time within the end user's workflow.

Common objectives that can be met by using Command classes include dynamic note templates, clinical decision support, order set composition, care gap closure, and care coordination automation.

Commands are written from an event handler by default. To let something outside Canvas write them —
a patient-facing form, a device, an internal tool — expose them over HTTP with
[`CommandAPI`](/sdk/handlers-simple-api-commands/), which reads a request body onto any command on
this page, validates it, and emits the effects. The
[Writing Commands Over HTTP](/guides/writing-commands-over-http/) guide walks through building one.

{% include alert.html type="info" content="New to command fields? Fields that are autocompletes, dropdowns, or enums in the Canvas UI take a raw code, id, or enum value in the SDK — you have to look the value up first. See <a href='/guides/populating-command-fields/'>Populating Command Fields</a> for where each value comes from." %}

<!-- source: discussion #1470 -->
Note content such as HPI, Review of Systems, Physical Exam, Assessment, and Plan is populated programmatically through this commands module. A common pattern for external integrations is to expose a [SimpleAPI](/sdk/handlers-simple-api-http/) endpoint that uses the [Create Note](/sdk/effect-notes/#create-note) effect to create the note and then originates commands into it. See the [charting API examples](/sdk/example-charting_api_examples/) plugin for a worked example.

To write commands from an outside system over HTTP, use [`CommandAPI`](/sdk/handlers-simple-api-commands/), which turns a command into an endpoint and validates each request against the command.

To go beyond the built-in commands, by adding fields, showing your own content, or adding commands of your own, see [Customizing Commands Beyond the Built-ins](/guides/customizing-commands/).

<!-- source: discussion #1375 -->
"Commands" is an umbrella term for all the structured data within a patient's note. Questionnaire is one specific command type. When a questionnaire is built, its use case in charting can be set to Physical Exam, Structured Assessment, Review of Systems, or Questionnaire; these all share the same underlying database structure but appear in the note as their own distinct command. The `.originate()` method works on all command types.

<!-- source: discussion #1396 -->
You can use the SDK to auto-populate questionnaire commands (and other commands) in response to an event rather than building many separate per-situation automations. Listen for an appropriate [event](/sdk/events/) — such as a note state change, another command being committed, or metadata being added — and originate the commands you need. You can also insert commands when an [action button](/sdk/handlers-action-buttons/) is clicked if a manual trigger is preferred.

## Common Attributes

### Parameters

All commands share the following init kwarg parameters:

| Name           | Type     | Required                               | Description                                                             |
|:---------------|:---------|:---------------------------------------|:------------------------------------------------------------------------|
| `note_uuid`    | _string_ | `true` if creating a new command       | The id of the [Note](/sdk/data-note/#note) in which to insert the command. |
| `command_uuid` | _string_ | `true` if updating an existing command | The id of the [Command](/sdk/data-command/#command). On `originate` you can pass your own value to set it the first time; when updating, it references an existing command. |

All parameters can be set upon initialization, and also updated on the class instance.

Field values are read leniently, so a value does not have to arrive already in the field's own type: a number can be given as `"3"`, a date as `"2026-08-04"`, and an enum as its value (`"mild"`) rather than the member. This matters most when the values come from somewhere that only has strings, such as a JSON request body.

The **Required to** column (depending on the command's terminal action) in each command's parameter table below indicates whether a field must be set in order for the server to accept that terminal action. It does **not** mean the field is required to instantiate the class or to call `.originate()` or `.edit()`. You can create a command with every other field empty and the command appears in the note as fresh command, mirroring how a clinician picks a command from the menu in the UI and leaves it unfilled until they're ready to finalize it.

<!-- source: discussion #1693 -->
The only field required to **originate** any command is `note_uuid`. Skip `.commit()` and the command persists in the note in its empty/staged state until the user (or a later plugin call) fills it in and commits it:

```python?partial=true
from canvas_sdk.commands import PrescribeCommand

# inside a handler's compute(), on an event whose context carries the note
p = PrescribeCommand()
p.note_uuid = self.event.context["note"]["uuid"]
return [p.originate()]
```

The same pattern works with any command class — `PlanCommand(note_uuid=...)`, `AssessCommand(note_uuid=...)`, `MedicalHistoryCommand(note_uuid=...)`, etc.

### Methods

**Not every command supports every method.** `originate` is the only one they all have; `edit`,
`delete`, `commit`, `enter_in_error`, `review`, `send`, `delegate` and `sign` each depend on the
command. The [command type table](/sdk/effects/#commands) lists the actions each command accepts —
check it before relying on one. `upsert_metadata` works on any command, and `set_custom_html` works
on any staged command except [ApproveRefill](#approverefill) and [DenyRefill](#denyrefill).
[Custom commands](/sdk/commands-custom-command/) are committed when originated, so it doesn't apply
to them.

To call these over HTTP rather than from a handler, see
[`CommandAPI`](/sdk/handlers-simple-api-commands/#methods).

#### originate

Returns an Effect that originates a new command in the note body.

**Parameters:**

| Name | Type | Required | Default | Description |
|---|---|---|---|---|
| `commit` | `bool` | No | `False` | When `True`, the command is automatically committed after origination. This is a simpler alternative to returning separate `originate()` and `commit()` effects. **Note:** This only applies to command types that support the COMMIT action. Commands that do not support committing (Reason For Visit, Prescribe, Refill, Adjust Prescription, Refer, and Order commands) will ignore this parameter. [ApproveRefill](#approverefill) and [DenyRefill](#denyrefill) don't support `commit=True`. See the [command type table](/sdk/effects/#commands) for which commands support COMMIT. |
| `line_number` | `int` | No | `-1` | The line number in the note where the command should be inserted. By default the command will insert at the bottom of the note. |

An originated command goes in its command type's own note section, such as Plan for a [Plan command](#plan). An administrator can choose which note sections each command type can be added to. When those choices leave out the command type's own section, the command goes in the first allowed section in this order: Subjective, Objective, Assessment, Procedures, Plan, History, Internal. Commands from [Batch Originate Commands](/sdk/effect-batch-originate/) are placed the same way.

**See also:** For efficiently inserting multiple commands at once, see [Batch Originate Commands](/sdk/effect-batch-originate/).

**Examples**:

```python
from canvas_sdk.commands import PlanCommand

def compute():
    new_plan = PlanCommand(note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47', narrative='new')
    new_plan.narrative = 'newer'

    return [new_plan.originate()]
```

To originate and commit in a single effect:

```python
from canvas_sdk.commands import AssessCommand

def compute():
    assess_command = AssessCommand(
        note_uuid='550e8400-e29b-41d4-a716-446655440000',
        icd10_code='E11.9'
    )

    return [assess_command.originate(commit=True)]
```

#### edit

Returns an Effect that edits an existing command with the values set on the command class instance.

**Behavior and Considerations:**
- **Partial Edits:** If you update only some fields of the command, any fields not explicitly modified will retain their existing values.
- **No Changes:** Calling `edit()` without making any changes will result in a no-op; the command remains unchanged.
- **Invalid Values:** If you attempt to set an invalid value, you should receive a validation error.

**Example**:

```python
from canvas_sdk.commands import PlanCommand

def compute():
    existing_plan = PlanCommand(command_uuid='2b9d1f0a-4c3e-4b5a-9d8c-7e6f5a4b3c2d', narrative='something new')

    return [existing_plan.edit()]
```

#### delete

Returns an Effect that deletes an existing, non-committed command from the note body.

**Example**:

```python
from canvas_sdk.commands import PlanCommand

def compute():
    existing_plan = PlanCommand(command_uuid='2b9d1f0a-4c3e-4b5a-9d8c-7e6f5a4b3c2d')

    return [existing_plan.delete()]
```

<!-- source: discussion #531 -->
To delete the command that triggered your handler, instantiate the matching command class with `command_uuid=self.target` and return its `delete()` effect — for example, `PlanCommand(command_uuid=self.target).delete()` from a handler responding to `PLAN_COMMAND__POST_ORIGINATE`. If you instead want to mark a committed command as entered in error, use [`enter_in_error`](#enter_in_error). Note that `delete()` only removes non-committed (staged) commands.

#### commit

Returns an Effect that commits an existing, non-committed command to the note body.

To block a command from committing and surface a message to the user — for example, enforcing your own business rules before a command is entered — return a [Command Validation effect](/sdk/effect-command-validation/) from a handler on the command's validation event.

**Example**:

```python
from canvas_sdk.commands import PlanCommand

def compute():
    existing_plan = PlanCommand(command_uuid='2b9d1f0a-4c3e-4b5a-9d8c-7e6f5a4b3c2d')

    return [existing_plan.commit()]
```

#### review

Returns an Effect that sets a command in review.

**Limited availability** The `review()` method can only be called on [Prescribe](#prescribe) commands objects. Other command types do not support this operation.

**Example**:

```python
from canvas_sdk.commands import PrescribeCommand

def compute():
    existing_prescribe = PrescribeCommand(command_uuid='e32b85d9-ccb7-4e4f-a0e5-8783ed2d9528')

    return [existing_prescribe.review()]
```

#### send

Returns an Effect that sends a signed command.

**Limited availability** The `send()` method can only be called on [LabOrder](#laborder), [Prescribe](#prescribe), [Refill](#refill) and [AdjustPrescription](#adjustprescription) command objects. Other command types do not support this operation. The three prescribing commands share one set of [electronic prescribing validations](#prescribe).

**Parameters:**

| Name | Type | Required | Default | Description |
|---|---|---|---|---|
| `practice_location_override` | `str \| UUID` | No | `None` | [Prescribe](#prescribe) only. The `id` of a [PracticeLocation](/sdk/data-practicelocation/#practicelocation) whose address is used as the prescriber address on the outgoing prescription, overriding the prescriber's primary location. See [Prescribe](#prescribe) for behavior and limitations. |

**Example**:

```python
from canvas_sdk.commands import PrescribeCommand

def compute():
    existing_prescribe = PrescribeCommand(command_uuid='e32b85d9-ccb7-4e4f-a0e5-8783ed2d9528')

    return [existing_prescribe.send()]
```

To send the prescription using a specific practice location's address (see [Prescribe](#prescribe)):

```python
from canvas_sdk.commands import PrescribeCommand

def compute():
    existing_prescribe = PrescribeCommand(command_uuid='e32b85d9-ccb7-4e4f-a0e5-8783ed2d9528')

    return [existing_prescribe.send(practice_location_override='a1b2c3d4-e5f6-7890-abcd-ef1234567890')]
```

#### enter_in_error

Returns an effect that enter-in-errors an existing, committed command in the note body. The command referenced by `command_uuid` must already be committed; returning this effect transitions it to entered-in-error status.

**Example**:

```python
from canvas_sdk.commands import PlanCommand

def compute():
    existing_plan = PlanCommand(command_uuid='2b9d1f0a-4c3e-4b5a-9d8c-7e6f5a4b3c2d')

    return [existing_plan.enter_in_error()]
```

#### delegate

Returns an Effect that delegates an existing, staged command by creating a task.

**Limited availability** The `delegate()` method can only be called on [ImagingOrder](#imagingorder) and [Refer](#refer) command objects. Other command types do not support this operation.

**Example**:

```python
from canvas_sdk.commands import ReferCommand

def compute():
    existing_refer = ReferCommand(command_uuid='e32b85d9-ccb7-4e4f-a0e5-8783ed2d9528')

    return [existing_refer.delegate()]
```

#### sign

Returns an Effect that signs an existing, staged command, transitioning it to a committed state.

**Limited availability** The `sign()` method can only be called on [ImagingOrder](#imagingorder), [OrderDme](#orderdme), and [Refer](#refer) command objects. Other command types do not support this operation.

**Example**:

```python
from canvas_sdk.commands import ImagingOrderCommand

def compute():
    existing_imaging_order = ImagingOrderCommand(command_uuid='e32b85d9-ccb7-4e4f-a0e5-8783ed2d9528')

    return [existing_imaging_order.sign()]
```

#### upsert_metadata

Returns a [CommandMetadata effect](/sdk/effect-command-metadata/) that creates or updates a metadata key-value pair on a command. If metadata with the given key already exists on the command, its value will be updated. Otherwise, a new metadata record will be created.

The `command_uuid` field must be set on the command object before calling `upsert_metadata`.

To make this metadata **visible and editable as fields on the command in the note** — rather than only stored behind the scenes — use the [Command Metadata Create Form effect](/sdk/command-metadata-create-form-effect/), which renders additional fields on the command whose values are saved as command metadata.

| Parameter | Type     | Description                                      |
|-----------|----------|--------------------------------------------------|
| `key`     | _string_ | The metadata key (max 256 characters).           |
| `value`   | _string_ | The metadata value.                              |

**Example**:

```python
from canvas_sdk.commands import PlanCommand

def compute():
    existing_plan = PlanCommand(command_uuid='2b9d1f0a-4c3e-4b5a-9d8c-7e6f5a4b3c2d')

    return [existing_plan.upsert_metadata(key="priority", value="high")]
```

#### set_custom_html

Returns an effect that sets or clears custom HTML content on a command. The HTML is stored on the command and rendered alongside it in the note. In the [revamped note](/product-updates/note-revamp/), a collapsed command shows the HTML on its own line below the command's summary, so the provider sees it without opening the command. An open command shows the HTML under its title.

The `command_uuid` field must be set on the command object before calling `set_custom_html`. The command must be in a staged (not committed) state. Calling this method on a committed command raises a validation error.

`set_custom_html` isn't available on [ApproveRefill](#approverefill) or [DenyRefill](#denyrefill) commands. Calling it on one raises a `ValueError`, because the provider sends the refill response from the command.

While a revamped note is grouped into sections, its History section shows some commands as rows of a table instead of as cards. A row shows only the command's table columns, not its custom HTML. The HTML shows again when the provider views the whole note. These commands show as rows when their note section is History:

- [AddCondition](#addcondition)
- [MedicalHistory](#medicalhistory)
- [Remove Past Medical History](#remove-past-medical-history)
- [SurgicalHistory](#surgicalhistory)
- [FamilyHistory](#familyhistory)
- [Allergy](#allergy)
- [RemoveAllergy](#removeallergy)
- [MedicationStatement](#medicationstatement)

| Parameter     | Type              | Description                                                      |
|---------------|-------------------|------------------------------------------------------------------|
| `custom_html` | _string_ or _None_ | The HTML content to set on the command, or `None` to clear it.  |

**Example**:

```python
from canvas_sdk.commands import PlanCommand

def compute():
    existing_plan = PlanCommand(command_uuid='2b9d1f0a-4c3e-4b5a-9d8c-7e6f5a4b3c2d')

    return [existing_plan.set_custom_html("<div class='highlight'>Important note</div>")]
```

To clear existing custom HTML from a command:

```python
from canvas_sdk.commands import PlanCommand

def compute():
    existing_plan = PlanCommand(command_uuid='2b9d1f0a-4c3e-4b5a-9d8c-7e6f5a4b3c2d')

    return [existing_plan.set_custom_html(None)]
```

## Originating and Committing Together

The simplest way to originate and commit a command in a single plugin action is to pass `commit=True` to the `originate()` method:

```python
from canvas_sdk.commands import AssessCommand

def compute():
    assess_command = AssessCommand(
        note_uuid='550e8400-e29b-41d4-a716-446655440000',
        icd10_code='E11.9'
    )

    return [assess_command.originate(commit=True)]
```

This handles the origination and commit in a single effect, without needing to manage a `command_uuid` yourself.

### Chaining Methods with a User-set UUID

If you need more control over the process — for example, to edit a command between origination and commit — you can chain separate effects by setting the `command_uuid` manually. This chaining is necessary because a handler returns all of its effects at once, so it cannot read back an id that Canvas assigns during origination.

```python
from uuid import uuid4
from canvas_sdk.commands import AssessCommand

def compute():
    note_uuid = '550e8400-e29b-41d4-a716-446655440000'

    assess_command = AssessCommand(
        note_uuid=note_uuid,
        icd10_code='E11.9'
    )

    # To chain command effects, you must know what the command's id
    # is. To accomplish that, we set the id ourselves rather than
    # allow the database to assign one.
    assess_command.command_uuid = str(uuid4())

    # Now we can both originate and commit in a single operation
    return [assess_command.originate(), assess_command.commit()]
```

This pattern ensures that both the originate and commit operations use the same `command_uuid`, allowing them to be chained together reliably in a single plugin execution.

Command-specific details for each command class can be found below.

## Command Actions

All commands support user-triggered actions through the Canvas UI. These actions appear as buttons or menu items that users can click to perform operations on a command.

Commands have two types of actions:

- **Generic actions** — available on all commands (listed below).
- **Command-specific actions** — vary by command type and are documented in each command's section below.

| Action | Description |
|--------|-------------|
| `print` | Generates a printable version of the command for documentation or external sharing. |
| `audit_history` | Displays the complete audit trail for the command, showing all modifications, state changes, and user interactions over time. |
| `carry_forward` | Populates the command with the last known data for this command type and patient, letting users quickly recreate a similar command from a previous entry. |

<!-- source: discussion #1046 -->
How a printed note orders its commands depends on the note's format. A note in the older format, or any note on an instance outside the [revamped note beta program](/product-updates/note-revamp/), groups its commands by section in SOAP order, and this sorting can't be turned off. Within each section, commands print in a fixed order by command type, not in the order they were entered.

A note in the revamped format prints the sections it shows on screen, History, Exam, and Assessment & Plan, in the note's SOAP or APSO order. Within each section, commands print in the order the provider arranged them in the note. Each Assess command prints with the commands [linked to it](/sdk/data-assessment/#commands-linked-to-an-assessment) indented below it. The Internal section isn't printed, and free text prints under a Notes heading after the sections. Faxed notes and the patient's entire-record print use the same layout.

In either layout, a command prints under the section it was added to, which can differ from its command type's own section when an administrator allows the command in other sections. A note in the older format is the exception: its commands print under their command type's section.

To control the print layout yourself, build a plugin that adds an [action button](/sdk/handlers-action-buttons/) with a custom print template. The [patient-visit-summary](https://github.com/medical-software-foundation/canvas/tree/main/extensions/patient-visit-summary) extension does this: staff choose and reorder the sections of a note, preview the result, and print it or save it as a PDF.

{% include alert.html type="info" content="The send action is the only command action available through the SDK, and only LabOrder, Prescribe, Refill and Adjust Prescription commands support it." %}

### Customizing Action Availability

You can programmatically control which actions appear on a command — and in what order — by responding to that command's `AVAILABLE_ACTIONS` event. Common uses:

- **Hide actions** based on user permissions, role, or command state.
- **Reorder actions** to prioritize commonly used operations.
- **Conditionally show actions** depending on workflow or business logic.

**How it works:**

1. When Canvas renders a command, it fires that command's `<COMMAND>_COMMAND__AVAILABLE_ACTIONS` event (e.g. `PLAN_COMMAND__AVAILABLE_ACTIONS`).
2. Your handler receives the default action list in `self.context["actions"]` and the acting user in `self.context["user"]`.
3. Return a single `COMMAND_AVAILABLE_ACTIONS_RESULTS` effect whose payload is the action list you want rendered. The returned list **replaces** the default set, so include every action the user should see — returning the original list unchanged is a no-op.

**Example** — hide the `print` action for a specific user:

```python
import json
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.effects import Effect, EffectType
from canvas_sdk.events import EventType
from canvas_sdk.v1.data import Staff

class Handler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.PLAN_COMMAND__AVAILABLE_ACTIONS)

    def compute(self) -> list[Effect]:
        actions = self.context["actions"]
        user_id = self.context["user"]["staff"]

        try:
            staff = Staff.objects.get(id=user_id)
            # Hide the print action for this user; everyone else keeps the full set
            if staff.first_name == "Larry":
                filtered_actions = [a for a in actions if a["name"] != "print"]
            else:
                filtered_actions = actions
        except Staff.DoesNotExist:
            filtered_actions = actions

        return [
            Effect(
                type=EffectType.COMMAND_AVAILABLE_ACTIONS_RESULTS,
                payload=json.dumps(filtered_actions),
            )
        ]
```

## Command Validation

Beyond the built-in validation each command performs on its own fields, you can add your **own** validation rules to a command and surface error messages to the user directly in the Canvas UI. A handler responds to a command's validation event (for example, `PLAN_COMMAND__POST_VALIDATION`) and returns a [Command Validation effect](/sdk/effect-command-validation/) containing one or more error messages. This is useful for enforcing organization-specific business rules — such as requiring a field, restricting certain combinations, or blocking a command until an external condition is met — before the command can be committed.

See the [Command Validation effect](/sdk/effect-command-validation/) documentation for the full API and examples.

## Choosing Between Similar Commands

Some commands write to the same part of the chart and differ only in intent. The tables below cover
the cases where more than one command could plausibly apply.

### Recording a condition

Which command fits depends on whether the condition is active now, whether you are assessing it,
and whether it is surgical.

| Command | Use it when |
|:--------|:------------|
| [Assess](#assess) with `icd10_code` | The condition is active and you are assessing it, whether it is new or already on the chart. It reuses the patient's charted condition with that code, and records a new one only when the patient has none, so it never adds a duplicate. Use this for new work. Set `show_in_problem_list=False` for a diagnosis that belongs only to this visit. |
| [MedicalHistory](#medicalhistory) | You are backfilling a condition the patient had in the past that is not active now. |
| [AddCondition](#addcondition) | The condition was diagnosed previously and is still active, you are not assessing it, and the patient's chart doesn't have its code yet. For a code already on the chart, use Assess. |
| [SurgicalHistory](#surgicalhistory) | You are recording a past surgical procedure. |
| [Diagnose](#diagnose) | Deprecated. Use Assess with `icd10_code` instead. Diagnose still records a new active condition you are assessing for the first time, until its retirement in a future release. |

Each of these writes a [Condition](/sdk/data-condition/#condition) when it records a new one. They
differ in what they set on it, which is what decides where it shows up and which commands can act
on it later:

| Command | `clinical_status` | `surgical` | Opens an assessment |
|:--------|:------------------|:-----------|:--------------------|
| [Assess](#assess) with `icd10_code` | `active` | `false` | Yes |
| [MedicalHistory](#medicalhistory) | `resolved` | `false` | No |
| [AddCondition](#addcondition) | `active` | `false` | No |
| [SurgicalHistory](#surgicalhistory) | `resolved` | `true` | No |
| [Diagnose](#diagnose) | `active` | `false` | Yes |

Surgical history is coded in SNOMED rather than ICD-10, and the `surgical` flag is what separates it
from past medical history: [Remove Past Medical History](#remove-past-medical-history) rejects a
surgical entry, and [AddCondition](#addcondition) ignores one when checking whether a condition is
already on the list.

### Updating or removing a condition

Four more commands act on a condition that is already on the chart.

| Command | Use it when |
|:--------|:------------|
| [Assess](#assess) | You are recording an assessment against a condition on the chart, named by `condition_id` or `icd10_code`. Assessing a resolved condition makes it active again. |
| [UpdateDiagnosis](#updatediagnosis) | The diagnosis was wrong or has been refined, and you want the new code to carry the original's history. If the patient already has the new code charted, that condition is assessed instead, so no duplicate is added. |
| [Resolve Condition](#resolve-condition) | An active condition is no longer relevant to track. It must be committed, not entered in error, and not already resolved. |
| [Remove Past Medical History](#remove-past-medical-history) | A past medical history entry does not belong on the chart at all. It must have no committed assessment against it. Resolve Condition will not take it, because the entry is already resolved. |

The last two are easy to confuse. Resolve Condition closes a condition that was genuinely present
and leaves it on the record as resolved. Remove Past Medical History withdraws an entry that should
not have been recorded, taking it off the conditions list entirely.

### Recording a medication

Six commands touch a patient's medication list. Three of them produce a prescription that can be
sent to a pharmacy with [`send()`](#send), and three only change what the chart says.

| Command | Use it when | Produces a prescription |
|:--------|:------------|:------------------------|
| [Prescribe](#prescribe) | You are prescribing a medication the patient is not already on. | Yes |
| [Refill](#refill) | You are renewing a medication the patient is already on. The `fdb_code` must match one of that patient's active medications. | Yes |
| [AdjustPrescription](#adjustprescription) | You are replacing a prescribed medication with a different one, given as `new_fdb_code`. A different strength or formulation is a different FDB code, so it goes here too. | Yes |
| [ChangeMedication](#changemedication) | You are changing the `sig` on an active medication without issuing a new prescription. | No |
| [StopMedication](#stopmedication) | The patient is stopping a medication, and you want the reason on the chart. | No |
| [MedicationStatement](#medicationstatement) | You are recording a medication the patient reports taking, without prescribing it. | No |

Canceling a prescription that has already gone to a pharmacy is a Cancel Prescription command in
the note. There is no SDK command class for it, so a plugin cannot originate one, though the
resulting records are readable through the
[CancelPrescription](/sdk/data-cancel-prescription/) data module.

To answer a refill request a pharmacy sent, use [ApproveRefill](#approverefill) or
[DenyRefill](#denyrefill). A plugin starts the response in a note, and the provider sends it to the
pharmacy from the command.

## Linked item URNs

Imaging Order, Refer, Task, and the review commands take `linked_items_urns`, the records to link to the command, such as a note or a report. These are the same items staff pick in the command's **Linked items** field.

Canvas identifies a linked record by a URN: the base64 encoding of `<model>:<content type dbid>:<record dbid>`, where `<model>` and `<content type dbid>` come from the record's [ContentType](/sdk/data-content-type/). Resolve the content type at runtime from its stable `app_label` and `model`, never a hardcoded `dbid`, which differs between instances:

```python
import base64

from canvas_sdk.v1.data import ContentType, Note


def linked_item_urn(record, app_label: str, model: str) -> str:
    """Build the URN Canvas uses to link a record to a command."""
    content_type = ContentType.objects.get(app_label=app_label, model=model)
    token = f"{content_type.model}:{content_type.dbid}:{record.dbid}"
    return base64.b64encode(token.encode("ascii")).decode("ascii")


note = Note.objects.get(id="d2194110-5c9a-4842-8733-ef09ea5ead11")
note_urn = linked_item_urn(note, app_label="api", model="note")
```

## Commands

The sections below document each command class. See [Common Attributes](#common-attributes) for the parameters and methods shared by all commands.

### AddCondition

Records a coded (ICD-10) condition on the patient's Conditions list with clinical status active, in
the note's History section, without opening an assessment for it. Reach for it when the condition was
diagnosed previously and is still active. See
[Recording a condition](#recording-a-condition) for how it compares to Assess and MedicalHistory.

AddCondition records a condition only when the patient's chart doesn't already have its ICD-10 code.
For a code that's already on the chart, active or resolved, use [Assess](#assess) with `icd10_code`,
which reuses that condition and makes a resolved one active again. Codes match regardless of dots
and case, so `M54.50` and `M5450` name the same condition, and surgical history entries aren't
checked. A staged AddCondition with a charted code shows
`This condition is already on the patient's chart. Use Assess to update it, including reactivating a resolved condition.`,
and committing it records nothing. When a plugin commits one, with `commit()` or by passing
`commit=True` to `originate()`, the command stays staged in the note and the plugin gets no error.

The command's **Category Type** field is required and defaults to Problem List Item, so the condition
is recorded as a problem list item unless a clinician sets it to Health Concern. Clinicians can also
pick an optional **Category Domain**, or clear it to record no domain.

Plugins can read the choices in the command's data as `category_type`, which is `problem-list-item`
or `health-concern`, and `category_domain`, which is `sdoh`, `functional-status`,
`disability-status`, or `cognitive-status`, and is empty when no domain is set.

{% include alert.html type="info" content="<code>AddConditionCommand</code> doesn't have parameters for the category type or domain yet, so a plugin's AddCondition records a problem list item with no domain. A future release will add parameters that let plugins set both." %}

**Command-specific parameters**:

| Name                        | Type     | Required to commit | Description                                                |
|:----------------------------|:---------|:---------|:-----------------------------------------------------------|
| `icd10_code`                | _string_ | `true`   | ICD-10 code of the condition to record. Search with the [ICD-10 condition endpoint](/sdk/utils/#get-icdcondition--icd-10-conditions). |
| `background`                | _string_ | `false`  | Background information about the condition.                |
| `approximate_date_of_onset` | _[ApproximateDate](#approximatedate)_ | `false`  | The approximate date the condition began. Send a year or a month when that's all you know. |
| `comments`                  | _string_ | `false`  | Additional comments (max length: 1000 characters).         |

**Example**:

```python?partial=true
from canvas_sdk.commands import AddConditionCommand
from datetime import date

add_condition = AddConditionCommand(
    note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
    icd10_code='N183',
    background='Diagnosed at outside nephrology practice.',
    approximate_date_of_onset=date(2023, 4, 1),
    comments='Stable on last three panels.'
)
```

{% include alert.html type="info" content="Once the condition this command recorded carries an assessment, the command can no longer be entered in error, because reverting it would take the condition out from under that assessment. This holds for plugins as well as for the note: an <code>ENTER_IN_ERROR</code> effect against such a command is rejected with <em>Command could not be entered in error due to command-specific business logic</em>. Resolve the condition instead." %}

---

### AdjustPrescription

Replaces a prescribed medication with a different one, and can send the new prescription to a pharmacy. See [Recording a medication](#recording-a-medication) for how it compares to the other medication commands.

**Command-specific parameters**:

| Name           | Type     | Required to review / send | Description                          |
|:---------------|:---------|:---------|:-------------------------------------|
| `new_fdb_code` | _string_ | `true`   | The [FDB code](/sdk/utils/#fdb_code) of the new medication. |

Check the [Prescribe](#prescribe) command for the other parameters used in the Adjust Prescription command. Its `fdb_code`, the medication being replaced, takes an [FDB code](/sdk/utils/#fdb_code) string, not a [Coding](#coding). Adjust Prescription supports [`send()`](#send) under the same [electronic prescribing validations](#prescribe).

```python
from canvas_sdk.commands import AdjustPrescriptionCommand, PrescribeCommand
from canvas_sdk.commands.constants import ClinicalQuantity

AdjustPrescriptionCommand(
    fdb_code="172480",
    new_fdb_code="216092",
    icd10_codes=["R51"],
    sig="Take one tablet daily after meals",
    days_supply=30,
    quantity_to_dispense=30,
    type_to_dispense=ClinicalQuantity(
        representative_ndc="12843016128",
        ncpdp_quantity_qualifier_code="C48542"
    ),
    refills=3,
    substitutions=PrescribeCommand.Substitutions.ALLOWED,
    pharmacy="pharmacy_ncpdp_id",
    prescriber_id="a7c2e9d1-3b4f-4a6c-8e0d-5f1a2b3c4d5e",
    supervising_provider_id="c3d4e5f6-7a8b-4c9d-0e1f-2a3b4c5d6e7f",
    note_to_pharmacist="Please verify patient's insurance before processing."
)
```

---

### Allergy

**Command-specific parameters**:

| Name               | Type            | Required to commit | Description                                                                      |
|:-------------------|:----------------|:---------|:---------------------------------------------------------------------------------|
| `allergy`          | _[Allergen](#allergy-allergen)_      | `false`  | Represents the allergen. See details in the [Allergen](#allergy-allergen) type below. Search allergens with the [ontologies allergen search](/sdk/utils/#get-fdballergy--full-text-search).                 |
| `severity`         | _[Severity](#allergy-severity) enum_ | `false`  | The severity of the allergic reaction. Must be one of [`AllergyCommand.Severity`](#allergy-severity). |
| `narrative`        | _string_        | `false`  | A narrative or free-text description of the allergy (max length: 512 characters). |
| `approximate_date` | _[ApproximateDate](#approximatedate)_ | `false`  | The approximate date the allergy was identified. Send a year or a month when that's all you know. |

**Enums and Types**:

<a id="allergy-allergen"></a>

**`Allergen`**

| Attribute      | Type                | Description                                            |
|:---------------|:--------------------|:-------------------------------------------------------|
| `concept_id`   | _integer_           | The identifier for the allergen concept.               |
| `concept_type` | _[AllergenType](#allergy-allergentype) enum_ | The type of allergen. See [`AllergenType`](#allergy-allergentype) values below. |



<a id="allergy-allergentype"></a>

| AllergenType     | Value | Description                        |
|:-----------------|:------|:-----------------------------------|
| `ALLERGEN_GROUP` | `1`   | Represents a group of allergens.   |
| `MEDICATION`     | `2`   | Represents a medication allergen.  |
| `INGREDIENT`     | `6`   | Represents an ingredient allergen. |


<a id="allergy-severity"></a>

| Severity   | Value        | Description                    |
|:-----------|:-------------|:-------------------------------|
| `MILD`     | `"mild"`     | Indicates a mild reaction.     |
| `MODERATE` | `"moderate"` | Indicates a moderate reaction. |
| `SEVERE`   | `"severe"`   | Indicates a severe reaction.   |

**Example**:

```python
from canvas_sdk.commands.commands.allergy import AllergyCommand, AllergenType, Allergen
from datetime import date

allergy = AllergyCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    allergy=Allergen(concept_id=12345, concept_type=AllergenType.MEDICATION),
    severity=AllergyCommand.Severity.SEVERE,
    narrative="Severe rash and difficulty breathing after penicillin.",
    approximate_date=date(2023, 6, 15)
)
```

---

### ApproveRefill

Approves a pharmacy's refill request. A plugin starts the Approve Refill command in a note and can
edit or delete it, and the provider sends the approval to the pharmacy from the command. To decline a
request instead, use [DenyRefill](#denyrefill).

The command takes its medication, quantity, sig, and pharmacy from the
[RefillRequest](/sdk/data-refill-request/#refillrequest). The plugin names the request and can add a
note to the pharmacist.

Approve Refill supports `originate`, `edit`, and `delete`. It has no `send` method. Don't call `commit`,
`enter_in_error`, `set_custom_html`, or `originate(commit=True)` on it, because the provider sends the
approval from the command. It can't be used as a [protocol card](/sdk/effect-protocol-cards/) recommendation.

**Command-specific parameters**:

| Name                 | Type     | Required | Description |
|:---------------------|:---------|:---------|:------------|
| `refill_request_id`  | _string_ | `true`   | The id of the [RefillRequest](/sdk/data-refill-request/#refillrequest) to answer. Required to originate, and can't be changed with `edit`. To answer a different request, delete the command and originate a new one. |
| `note_to_pharmacist` | _string_ | `false`  | A note sent to the pharmacy with the response. Up to 70 printable ASCII characters, on a single line. |

**Example**:

```python
from canvas_sdk.commands import ApproveRefillCommand

approve_refill = ApproveRefillCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    refill_request_id="6b4f1f62-8a8a-4b49-b3a4-0d1c3b2a9e10",
    note_to_pharmacist="OK to fill. Patient seen last month.",
)

effects = [approve_refill.originate()]
```

---

### Assess

Records an assessment of a patient's condition. Name the condition in one of two ways:

- `icd10_code` (recommended) assesses a condition by its ICD-10 code, whether or not it's already on the chart, so there's no need to look up a condition id first. If the patient already has a charted condition with that code, the assessment uses it, preferring an active condition over a resolved one. Committing the command makes a resolved condition active again. Codes match regardless of dots and case, so `M54.50` and `M5450` name the same condition. If the patient has no charted condition with that code, committing the command records a new one, on the problem list unless `show_in_problem_list` is `False`.
- `condition_id` assesses a specific condition already on the patient's chart.

Set one or the other, not both. You can originate an Assess with neither, for example to leave an empty command for the user to complete, but committing it needs a condition. See [Recording a condition](#recording-a-condition) and [Updating or removing a condition](#updating-or-removing-a-condition) for how it compares to the other condition commands.

{% include alert.html type="info" content="If your plugin relies on <a href='/sdk/events/#assess_command__condition_selected'><code>ASSESS_COMMAND__CONDITION_SELECTED</code></a> or <a href='/sdk/events/#assess_command__icd10_code_selected'><code>ASSESS_COMMAND__ICD10_CODE_SELECTED</code></a>, set the condition with <code>edit()</code>. These events fire when an existing Assess command's condition changes, so originating an Assess with <code>condition_id</code> or <code>icd10_code</code> already set sends neither. To trigger them, originate the command without a condition, then <code>edit()</code> it to set one. An <code>edit()</code> with <code>icd10_code</code> sends <code>ASSESS_COMMAND__ICD10_CODE_SELECTED</code> even when the patient already has that condition charted." %}

**Problem list or encounter diagnosis**

Set `show_in_problem_list` to choose whether the condition belongs on the patient's problem list or only to this visit:

- `True`: the condition becomes a problem list item, whether it was an encounter diagnosis or a health concern.
- `False`: the condition becomes an encounter diagnosis, such as a sore throat that doesn't need tracking.
- Unset or `None`: an encounter diagnosis stays one, and any other condition goes on the problem list.

The choice is saved as the condition's category, which the [FHIR Condition](/api/condition/) resource returns as `problem-list-item` or `encounter-diagnosis`. A commit that changes the category or domain sends [`CONDITION_UPDATED`](/sdk/events/#condition_updated).

An encounter diagnosis is still one assessed condition, not a copy:

- Plan commands and billing in the note can use it.
- The chart's Conditions list shows it alongside problem list items.
- Clinicians can pick it in Update Diagnosis or Resolve Condition, or as a Prescribe indication, and an [UpdateDiagnosis](#updatediagnosis) command can name it by code.

**Category domain**

A problem list item can have a domain, such as `sdoh`. An encounter diagnosis has none.

- Clinicians choose the domain in the Assess command's **Category Domain** field, which is filled in from the condition and can be set only while **Show in problem list** is on.
- Plugins set the domain with `category_domain`, a [`CategoryDomain`](#categorydomain) value. Send it with `show_in_problem_list` set to `True` or left unset, since an encounter diagnosis has no domain. Sending both `category_domain` and `show_in_problem_list=False` on the same command object raises a validation error when the effect is built.
- If you leave `category_domain` unset or pass `None`, committing with `show_in_problem_list` set to `True` or unset keeps the condition's current domain, and committing with `False` removes it. `CategoryDomain` has no empty value, so a plugin can't remove a domain while the condition stays on the problem list.
- Plugins can read the chosen domain as `category_domain` in the command's data: `sdoh`, `functional-status`, `disability-status`, `cognitive-status`, or an empty string for none.

**Entering an Assess in error**

You can always enter a committed Assess in error, even when other assessments use the condition it recorded.

- **A condition the Assess recorded** is entered in error too, so withdrawing the assessment doesn't leave a diagnosis on the chart that no one made. It stays on the chart while another committed assessment that isn't entered in error still uses it.
- **A condition the Assess didn't record**, such as one already on the chart or one recorded by a Diagnose or AddCondition command, stays on the chart.
- **Category and domain** the Assess changed go back to what the condition had before that commit, including a health concern category or a domain the commit removed. The condition keeps its current category and domain instead when another Assess of the condition was committed after this one and isn't entered in error, whether or not it changed them, or when something else has changed them since.

**Command-specific parameters**:

| Name                        | Type          | Required to commit | Description                                                                |
|:----------------------------|:--------------|:---------|:---------------------------------------------------------------------------|
| `condition_id`              | _string_      | `true`, unless `icd10_code` is set | The id of the [Condition](/sdk/data-condition/#condition) being assessed. Must be a condition already recorded on that patient's chart. Can't be combined with `icd10_code`. |
| `icd10_code`                | _string_      | `true`, unless `condition_id` is set | ICD-10 code of the condition being assessed. Search with the [ICD-10 condition endpoint](/sdk/utils/#get-icdcondition--icd-10-conditions). Can't be combined with `condition_id`. |
| `approximate_date_of_onset` | _[ApproximateDate](#approximatedate)_ | `false`  | The approximate date the condition began, or only its year or month. Committing the command saves it as the condition's onset date, replacing any date already recorded. If you leave it unset, the condition's onset date doesn't change. |
| `show_in_problem_list`      | _boolean_     | `false`  | Whether committing the command puts the condition on the problem list (`True`) or records it as an encounter diagnosis for this visit only (`False`). If you leave it unset or pass `None`, an encounter diagnosis stays one, and any other condition goes on the problem list, including a health concern and a new condition. |
| `category_domain`           | _[CategoryDomain](#categorydomain)_ | `false` | The domain of the problem list item, such as `CategoryDomain.SDOH`. Can't be combined with `show_in_problem_list=False`. If you leave it unset or pass `None`, the condition keeps its current domain, unless `show_in_problem_list` is `False`. |
| `background`                | _string_      | `false`  | Background information about the diagnosis.                                |
| `status`                    | _Status enum_ | `false`  | The current status of the diagnosis. Must be one of [`AssessCommand.Status`](#assess-status). |
| `narrative`                 | _string_      | `false`  | The narrative for the current assessment (max 2048 characters; values exceeding the limit raise a validation error instead of being truncated). |

<a id="assess-status"></a>

| `Status`       | Value            | Description                     |
|:---------------|:-----------------|:--------------------------------|
| `IMPROVED`     | `"improved"`     | The condition has improved.     |
| `STABLE`       | `"stable"`       | The condition is stable.        |
| `DETERIORATED` | `"deteriorated"` | The condition has deteriorated. |

**Examples**:

Assess a condition by ICD-10 code, whether or not the patient has it charted:

```python
from datetime import date
from canvas_sdk.commands import AssessCommand

assess = AssessCommand(
    note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
    icd10_code='M54.50',
    approximate_date_of_onset=date(2012, 1, 1),
    background='lifted heavy box',
    narrative='unable to sleep lately'
)
```

Record a visit-only diagnosis as an encounter diagnosis:

```python
from canvas_sdk.commands import AssessCommand

assess = AssessCommand(
    note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
    icd10_code='J02.9',
    show_in_problem_list=False,
    narrative='sore throat for two days'
)
```

Assess a specific condition already on the chart by its id:

```python
from canvas_sdk.commands import AssessCommand

assess = AssessCommand(
    note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
    condition_id='a1c2e3d4-5b6f-4a7c-8e9d-0f1a2b3c4d5e',
    background='started in 2012',
    status=AssessCommand.Status.STABLE,
    narrative='experiencing more pain lately'
)
```

**Validation**:

Passing both `condition_id` and `icd10_code` fails validation when you `originate` or `edit` the command, with the error `Name the condition with either condition_id or icd10_code, not both`. This applies even when one of them is `None`, because the empty value would clear the other. Leave out the argument you aren't using.

Canvas checks `icd10_code` against the ICD-10 terminology when it applies the effect. A code that matches no ICD-10 condition fails with the error `ICD-10 code <code> not found`, and the command is neither created nor updated.

`condition_id` must belong to the same patient as the note or command it is written to: the patient comes from `note_uuid` when you `originate` the command, and from the existing command when you `edit` one. A condition on another patient's chart — or an id that matches no condition at all — fails validation, and the command is neither created nor updated. This check is deferred when the target note (on `originate`) or command (on `edit`) is not yet persisted — for example, when a plugin creates the note and originates `AssessCommand`s against that same `note_uuid` in a single handler response. In that case the note's or command's patient cannot be resolved yet, so `condition_id` passes this validation. The patient-ownership check then runs later, once the command is applied and the note exists.

Committing the command checks `condition_id` again. If the condition was entered in error after it was picked, or isn't on the patient's chart, the commit fails with the error `The condition picked in this Assess was entered in error or is not on this patient's chart. Pick the condition again.`

Committing the command also checks the condition's ICD-10 codes against the note's date of service. An ICD-10 code is retired when the ICD-10 terminology stops using it, and Canvas records the last day each code is valid. A code can be assessed through that day. If one of the codes was retired before the date of service, the commit fails with an error that gives the last valid day and what to assess instead:

- An `icd10_code` that matches no charted condition records no new condition. The commit fails with `This ICD-10 code was valid through <MM/DD/YYYY>. Use the code that replaced it instead.` Set `icd10_code` to the replacement code.
- An active charted condition fails with `This condition's ICD-10 code was valid through <MM/DD/YYYY>. Use Change Diagnosis to recode it before assessing it.` Recode it first with an [UpdateDiagnosis](#updatediagnosis) command, which Canvas shows as Change Diagnosis.
- A charted condition that isn't active, such as a resolved one, fails with `This condition's ICD-10 code was valid through <MM/DD/YYYY>. Assess the code that replaced it instead, which adds it as a new condition.` UpdateDiagnosis recodes only active conditions, so set `icd10_code` to the replacement code instead.

How the check applies:

- The date of service is the note's date in the installation's time zone, the day the note and its claim show. An evening visit keeps its own date even when it's already the next day in UTC.
- The check applies whether `condition_id` or `icd10_code` names the condition, and whether a clinician or a plugin commits the command.
- When a condition has several ICD-10 codes, the earliest retirement date among them applies.
- A [StructuredAssessment](#structuredassessment) commit runs the same check on the ICD-10 codes in its responses.

---

### ChangeMedication

Changes the sig on an active medication without issuing a new prescription. See [Recording a medication](#recording-a-medication) for how it compares to the other medication commands.

**Command-specific parameters**:

| Name            | Type     | Required to commit | Description                                                        |
|:----------------|:---------|:---------|:-------------------------------------------------------------------|
| `medication_id` | _string_ | `true`   | The id of the [Medication](/sdk/data-medication/#medication) being changed. Must be an active medication on that patient's chart. |
| `sig`           | _string_ | `false`  | Administration details of the medication.                          |
| `assessment_id` | _string_ | `false`  | The id (a UUID) of the [Assessment](/sdk/data-assessment/#assessment) that an Assess command in the same note records as its [anchor object](/sdk/data-command/#the-anchor-object). Any other id is rejected on `originate` and `edit`, including an id from another note, the Assessment a Diagnose command creates, and the Assessment of an Assess command entered in error. The link clears automatically if that Assessment is deleted or entered in error, or if [a move puts the two in different notes](/sdk/data-assessment/#commands-linked-to-an-assessment). |

**Example**:

```python
from canvas_sdk.commands.commands.change_medication import ChangeMedicationCommand

change_medication = ChangeMedicationCommand(
    note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
    medication_id='f0a1b2c3-d4e5-4f6a-8b9c-0d1e2f3a4b5c',
    sig='two pills taken orally'
)
```

**Validation**:

`medication_id` must belong to the same patient as the note or command it is written to: the patient comes from `note_uuid` when you `originate` the command, and from the existing command when you `edit` one. The medication must also be active. A medication on another patient's chart, an id that matches no medication, or an inactive medication fails validation, and the command is neither created nor updated. This check is deferred when the target note (on `originate`) or command (on `edit`) is not yet persisted — for example, when a plugin creates the note and originates the command in the same batch of handler effects. In that case the command's patient cannot be resolved yet, so `medication_id` passes this validation; the check then runs once the command is applied.

A malformed `medication_id` fails at command construction, before any patient lookup, while a well-formed UUID passed as a string is accepted.

---

### ChartSectionReview

Records that a section of the patient's chart was reviewed during a visit. Originating the command snapshots the patient's active records in that section onto the note, along with the rendered text of those records as they read at the time of review — the same thing that happens when a user clicks **Review** on a chart section in the Canvas UI. Use it to attest to a review your plugin has already performed, such as reconciling medications from an external source.

The command is always committed on origination, so there is no staged state to fill in and no need to pass `commit=True`.

Read the resulting snapshot back with the [ChartSectionReview](/sdk/data-chart-section-review/#chartsectionreview) data model.

{% include alert.html type="info" content="This command supports <code>originate()</code> only since it is a read only command." %}

**Command-specific parameters**:

| Name      | Type                                        | Required to commit | Description                                                                                                                          |
|:----------|:--------------------------------------------|:-------------------|:-------------------------------------------------------------------------------------------------------------------------------------|
| `section` | _[ChartSectionReviewCommand.Sections](#chartsectionreviewcommandsections) enum_ | `true` | The chart section being reviewed. Required when instantiating the command. Must be one of [`ChartSectionReviewCommand.Sections`](#chartsectionreviewcommandsections). |

**Example**:

```python
from canvas_sdk.commands import ChartSectionReviewCommand

def compute():
    medication_review = ChartSectionReviewCommand(
        note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
        section=ChartSectionReviewCommand.Sections.MEDICATIONS,
    )

    return [medication_review.originate()]
```

#### ChartSectionReviewCommand.Sections

| Member             | Value              | Chart section    |
|:-------------------|:-------------------|:-----------------|
| `CONDITIONS`       | `conditions`       | Conditions       |
| `SURGICAL_HISTORY` | `surgical_history` | Surgical History |
| `MEDICATIONS`      | `medications`      | Medications      |
| `FAMILY_HISTORY`   | `family_histories` | Family Histories |
| `ALLERGIES`        | `allergies`        | Allergies        |
| `IMMUNIZATIONS`    | `immunizations`    | Immunizations    |

{% include alert.html type="warning" content="The member name for family history differs between the command and the data model: the command uses <code>ChartSectionReviewCommand.Sections.FAMILY_HISTORY</code>, while the data model uses <code>ChartSectionReviewSection.FAMILY_HISTORIES</code>. Both carry the same value, <code>family_histories</code>." %}

---

### CloseGoal

**Command-specific parameters**:

| Name                 | Type                     | Required to commit | Description                                                                               |
|:---------------------|:-------------------------|:---------|:------------------------------------------------------------------------------------------|
| `goal_id`            | _int_                    | `true`   | The `dbid` of the [Goal](/sdk/data-goal/#goal) being closed. Must be a goal on that patient's chart.                                     |
| `achievement_status` | _[AchievementStatus](#goal-achievementstatus) enum_ | `false`  | The final achievement status of the goal. Must be one of [`GoalCommand.AchievementStatus`](#goal-achievementstatus). |
| `progress`           | _string_                 | `false`  | A narrative about the patient's progress toward the goal.                                 |
| `assessment_id`      | _string_                 | `false`  | The id (a UUID) of the [Assessment](/sdk/data-assessment/#assessment) that an Assess command in the same note records as its [anchor object](/sdk/data-command/#the-anchor-object). Any other id is rejected on `originate` and `edit`, including an id from another note, the Assessment a Diagnose command creates, and the Assessment of an Assess command entered in error. The link clears automatically if that Assessment is deleted or entered in error, or if [a move puts the two in different notes](/sdk/data-assessment/#commands-linked-to-an-assessment). |

**Example**:

```python
from canvas_sdk.commands import CloseGoalCommand, GoalCommand

close_goal = CloseGoalCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    goal_id=12345,
    achievement_status=GoalCommand.AchievementStatus.ACHIEVED,
    progress="Patient has achieved the target weight goal of 150 lbs."
)
```

---

### DenyRefill

Denies a pharmacy's refill request with an NCPDP reason code. Like [ApproveRefill](#approverefill),
a plugin starts the Deny Refill command in a note and can edit or delete it, and the provider sends
the denial to the pharmacy from the command. The command takes its medication, quantity, sig, and
pharmacy from the [RefillRequest](/sdk/data-refill-request/#refillrequest).

Deny Refill supports `originate`, `edit`, and `delete`. It has no `send` method. Don't call `commit`,
`enter_in_error`, `set_custom_html`, or `originate(commit=True)` on it, because the provider sends the
denial from the command. It can't be used as a [protocol card](/sdk/effect-protocol-cards/) recommendation.

**Command-specific parameters**:

| Name                 | Type     | Required | Description |
|:---------------------|:---------|:---------|:------------|
| `refill_request_id`  | _string_ | `true`   | The id of the [RefillRequest](/sdk/data-refill-request/#refillrequest) to answer. Required to originate, and can't be changed with `edit`. To answer a different request, delete the command and originate a new one. |
| `reason_code`        | _[Reason](#denyrefill-reason) enum_ | `false` | The reason for the denial. Must be one of [`DenyRefillCommand.Reason`](#denyrefill-reason). |
| `note_to_pharmacist` | _string_ | `false`  | A note sent to the pharmacy with the response. Up to 70 printable ASCII characters, on a single line. |

**Enums and Types**:

<a id="denyrefill-reason"></a>

| Reason                                  | Value  | Description |
|:----------------------------------------|:-------|:------------|
| `PATIENT_UNKNOWN_TO_PRESCRIBER`         | `"AA"` | Patient unknown to the prescriber |
| `PATIENT_NEVER_UNDER_PROVIDER_CARE`     | `"AB"` | Patient never under provider care |
| `PATIENT_NO_LONGER_UNDER_PROVIDER_CARE` | `"AC"` | Patient no longer under provider care |
| `REFILL_TOO_SOON`                       | `"AD"` | Refill too soon |
| `MEDICATION_NEVER_PRESCRIBED`           | `"AE"` | Medication never prescribed for patient |
| `PATIENT_SHOULD_CONTACT_PROVIDER`       | `"AF"` | Patient should contact provider |
| `REFILL_NOT_APPROPRIATE`                | `"AG"` | Refill not appropriate |
| `PATIENT_PICKED_UP_PRESCRIPTION`        | `"AH"` | Patient has picked up prescription |
| `PATIENT_PICKED_UP_PARTIAL_FILL`        | `"AJ"` | Patient has picked up partial fill of prescription |
| `NOT_PICKED_UP_RETURNED_TO_STOCK`       | `"AK"` | Patient has not picked up prescription, drug returned to stock |
| `PATIENT_NEEDS_APPOINTMENT`             | `"AM"` | Patient needs appointment |
| `PRESCRIBER_NOT_AT_PRACTICE`            | `"AN"` | Prescriber not associated with this practice or location |
| `NO_PRIOR_AUTHORIZATION_ATTEMPT`        | `"AO"` | No attempt will be made to obtain prior authorization |
| `RESPONDED_BY_OTHER_MEANS`              | `"AP"` | Request already responded to by other means, such as phone or fax |

**Example**:

```python
from canvas_sdk.commands import DenyRefillCommand

deny_refill = DenyRefillCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    refill_request_id="6b4f1f62-8a8a-4b49-b3a4-0d1c3b2a9e10",
    reason_code=DenyRefillCommand.Reason.PATIENT_NEEDS_APPOINTMENT,
    note_to_pharmacist="Patient must schedule a visit first.",
)

effects = [deny_refill.originate()]
```

---

### Diagnose

{% include alert.html type="warning" content="<code>DiagnoseCommand</code> is deprecated, and the Diagnose command is planned for retirement in a future release. Use <a href='#assess'>AssessCommand</a> with <code>icd10_code</code> instead: it records a new condition the same way, and reuses the patient's charted condition instead of adding a duplicate. Existing plugins that use <code>DiagnoseCommand</code> keep working for now, and Canvas Support can record their Diagnose commands as Assess while you move off Diagnose (see <b>Recording Diagnose as Assess</b> below). See <a href='/product-updates/important-dates/'>Important Dates</a>." %}

Records an active condition and assesses it for the first time. See
[Recording a condition](#recording-a-condition) for how it compares to Assess, MedicalHistory and
AddCondition.

**Recording Diagnose as Assess**:

As part of the rollout retiring the Diagnose command, Canvas records a `DiagnoseCommand` a plugin
originates as an Assess, as described below. Existing plugins keep working without code changes, and
a code the patient already has reuses the charted condition instead of adding a second one. To use
this behavior now, ahead of the rollout,
[contact Canvas Support](https://canvas-medical.help.usepylon.com/). The Assess command must also be
enabled on the instance and turned on in the instance's command settings. While an administrator
has Assess turned off there, Canvas saves a `DiagnoseCommand` as a Diagnose.

With it on, Canvas saves each `DiagnoseCommand` a plugin originates, alone, in a batch,
or from a protocol card, as an Assess:

- The Assess uses the patient's charted condition with that ICD-10 code, and records a new
  condition only when the patient has none.
- `today_assessment` becomes the Assess `narrative`. The other parameters keep their names.
- An ICD-10 code Canvas doesn't recognize still creates the command, with no condition set, as it
  does on Diagnose. Editing a saved command to such a code raises an error instead.
- Your handlers receive Assess events for the command, and SDK queries return it with
  `schema_key="assess"`.
- A [protocol card](/sdk/effect-protocol-cards/#recommendation) recommendation for a
  `DiagnoseCommand` inserts an Assess with the ICD-10 code filled in. A button labeled `diagnose`
  in any letter case, such as the default label from `recommend()`, reads **Assess**. Any other
  button label stays as written.

Calling `edit()`, `commit()`, `delete()`, `enter_in_error()`, or `upsert_metadata()` on the
`DiagnoseCommand` still works, because Canvas follows the type each command was saved as. Commands
already in a note keep working when the setting is turned on or off.

The setting also changes what clinicians see in a note. When Assess is turned on in the instance's
command settings, Diagnose leaves the note's command menu, even if Diagnose is turned on there too.
A saved automation that adds a Diagnose adds an Assess instead.

**Command-specific parameters**:

| Name                        | Type       | Required to commit | Description                                                |
|:----------------------------|:-----------|:---------|:-----------------------------------------------------------|
| `icd10_code`                | _string_   | `true`   | ICD-10 code of the condition being diagnosed. Search with the [ICD-10 condition endpoint](/sdk/utils/#get-icdcondition--icd-10-conditions).              |
| `background`                | _string_   | `false`  | Background information about the diagnosis.                |
| `approximate_date_of_onset` | _[ApproximateDate](#approximatedate)_ | `false`  | The approximate date the condition began. Send a year or a month when that's all you know. |
| `today_assessment`          | _string_   | `false`  | The narrative for the initial assessment of the condition (max length: 2048 characters). |

**Example**:

```python
from canvas_sdk.commands import DiagnoseCommand
from datetime import datetime

diagnose = DiagnoseCommand(
    note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
    icd10_code='M54.50',
    background='lifted heavy box',
    approximate_date_of_onset=datetime(2012, 1, 1),
    today_assessment='unable to sleep lately'
)
```

---

### FamilyHistory

**Command-specific parameters**:

| Name             | Type                 | Required to commit | Description                                           |
|:-----------------|:---------------------|:---------|:------------------------------------------------------|
| `family_history` | _string_ or _[Coding](#coding)_ | `true`   | A description of the family history being documented. Search with the [family-history endpoint](/sdk/utils/#get-snomedfamily-history--family-history-conditions). |
| `relative`       | _string_             | `false`  | A description of the relative (e.g., mother, uncle). Search with the [family-relation endpoint](/sdk/utils/#get-snomedfamily-relation--family-relationships).  |
| `note`           | _string_             | `false`  | Additional notes or context about the family history (max length: 512 characters). |

**Coding Support**:

The `family_history` parameter accepts either:
- **String**: Searches for matching family history conditions and selects the first result.
- **Coding object**: Allows structured or unstructured coding
  - Supported systems: `SNOMED`, `UNSTRUCTURED`
  - Required fields: `system`, `code`
  - Optional field: `display`

The `relative` parameter also searches and selects the first result when a string is provided. Results list the shortest matching term first, so `"Sister"` selects Sister rather than Half-sister. Pass the full relationship term (for example, `"Paternal Grandfather"` or `"Maternal Grandfather"`) rather than a partial word.

**Example**:

```python
from canvas_sdk.commands import FamilyHistoryCommand
from canvas_sdk.commands.constants import CodeSystems, Coding


# Using a string (searches and takes the first result — may be ambiguous)
family_history = FamilyHistoryCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    family_history="Diabetes Type 2",
    relative="Mother",
    note="Diagnosed at age 45"
)

# Using a SNOMED code
family_history_snomed = FamilyHistoryCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    family_history=Coding(
        system=CodeSystems.SNOMED,
        code="44054006",
        display="Diabetes Type 2"
    ),
    relative="Mother",
    note="Diagnosed at age 45"
)

# Using unstructured (free text)
family_history_unstructured = FamilyHistoryCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    family_history=Coding(
        system=CodeSystems.UNSTRUCTURED,
        code="Family history of heart disease"
    ),
    relative="Father"
)
```
---

### FollowUp

**Command-specific parameters**:

| Name             | Type                     | Required to commit        | Description                                                                                                                                                                                                                |
|:-----------------|:-------------------------|:--------------------------|:---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `structured`     | _boolean_                | `false`                   | Whether the RFV is structured or not. Defaults to False.                                                                                                                                                                   |
| `requested_date` | _[ApproximateDate](#approximatedate)_ | `false`                   | The desired follow-up date. Send a year or a month when no specific day is wanted.                                                                                                                                                                                              |
| `note_type_id`   | _UUID (str)_             | `false`                   | The desired type of appointment. See [NoteType](/sdk/data-note/#notetype).                                                                                                                                                                                           |
| `coding`         | _[Coding](#coding)_ or _UUID (str)_ | `true` if structured=True | The coding for the structured RFV. Either a full [Coding](#coding) object (with `code`, `system`, `display`) or a UUID string referencing a verified coding record. If a [Coding](#coding) is provided, it is validated against existing [ReasonForVisitSettingCoding](/sdk/data-reason-for-visit/#reasonforvisitsettingcoding) records |
| `comment`        | _string_                 | `false`                   | Additional commentary on the RFV.                                                                                                                                                                                          |
| `assessment_id`  | _string_                 | `false`                   | The id (a UUID) of the [Assessment](/sdk/data-assessment/#assessment) that an Assess command in the same note records as its [anchor object](/sdk/data-command/#the-anchor-object). Any other id is rejected on `originate` and `edit`, including an id from another note, the Assessment a Diagnose command creates, and the Assessment of an Assess command entered in error. The link clears automatically if that Assessment is deleted or entered in error, or if [a move puts the two in different notes](/sdk/data-assessment/#commands-linked-to-an-assessment). |

**Example**:

```python
from canvas_sdk.commands import FollowUpCommand
from datetime import date

structured = FollowUpCommand(
  note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
  structured=True,
  requested_date=date(2025, 3, 2),
  note_type_id="d1e2f3a4-b5c6-4d7e-8f9a-0b1c2d3e4f5a",
  coding={'code': '49727002', 'system': 'http://snomed.info/sct', 'display': 'Cough'},
  comment='also wants to discuss treatment options'
)

# Example with a UUID string referencing a Coding record
structured2 = FollowUpCommand(
  note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
  structured=True,
  requested_date=date(2025, 3, 2),
  note_type_id="d1e2f3a4-b5c6-4d7e-8f9a-0b1c2d3e4f5a",
  coding="e2b1e1e3-3f52-4a0a-bb3a-123456789abc",  # Must correspond to an existing coding record
  comment="Discuss treatment options"
)

unstructured = FollowUpCommand(
  note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
  requested_date=date(2025, 3, 2),
  note_type_id="d1e2f3a4-b5c6-4d7e-8f9a-0b1c2d3e4f5a",
  comment='also wants to discuss treatment options'
)

```

---

### Goal

**Command-specific parameters**:

| Name                 | Type                     | Required to commit | Description                                               |
|:---------------------|:-------------------------|:---------|:----------------------------------------------------------|
| `goal_statement`     | _string_                 | `true`   | Description of the goal.                                  |
| `start_date`         | _datetime_               | `false`  | The date the goal begins.                                 |
| `due_date`           | _datetime_               | `false`  | The date the goal is due.                                 |
| `achievement_status` | _[AchievementStatus](#goal-achievementstatus) enum_ | `false`  | The current achievement status of the goal.               |
| `priority`           | _[Priority](#goal-priority) enum_          | `false`  | The priority of the goal.                                 |
| `progress`           | _string_                 | `false`  | A narrative about the patient's progress toward the goal. |
| `assessment_id`      | _string_                 | `false`  | The id (a UUID) of the [Assessment](/sdk/data-assessment/#assessment) that an Assess command in the same note records as its [anchor object](/sdk/data-command/#the-anchor-object). Any other id is rejected on `originate` and `edit`, including an id from another note, the Assessment a Diagnose command creates, and the Assessment of an Assess command entered in error. The link clears automatically if that Assessment is deleted or entered in error, or if [a move puts the two in different notes](/sdk/data-assessment/#commands-linked-to-an-assessment). |


<a id="goal-achievementstatus"></a>

| `AchievementStatus` | Value              | Description                                |
|:--------------------|:-------------------|:-------------------------------------------|
| `IN_PROGRESS`       | `"in-progress"`    | The goal is being pursued.                 |
| `IMPROVING`         | `"improving"`      | Progress toward the goal is improving.     |
| `WORSENING`         | `"worsening"`      | Progress toward the goal is worsening.     |
| `NO_CHANGE`         | `"no-change"`      | No change in progress toward the goal.     |
| `ACHIEVED`          | `"achieved"`       | The goal has been achieved.                |
| `SUSTAINING`        | `"sustaining"`     | The achieved goal is being sustained.      |
| `NOT_ACHIEVED`      | `"not-achieved"`   | The goal was not achieved.                 |
| `NO_PROGRESS`       | `"no-progress"`    | No progress has been made toward the goal. |
| `NOT_ATTAINABLE`    | `"not-attainable"` | The goal is not attainable.                |

<a id="goal-priority"></a>

| `Priority` | Value               | Description      |
|:-----------|:--------------------|:-----------------|
| `HIGH`     | `"high-priority"`   | High priority.   |
| `MEDIUM`   | `"medium-priority"` | Medium priority. |
| `LOW`      | `"low-priority"`    | Low priority.    |

**Example**:

```python
from canvas_sdk.commands import GoalCommand
from datetime import datetime

goal = GoalCommand(
    note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
    goal_statement='Eat more healthy vegetables.',
    start_date=datetime(2024, 1, 1),
    due_date=datetime(2024, 12, 31),
    achievement_status=GoalCommand.AchievementStatus.IN_PROGRESS,
    priority=GoalCommand.Priority.HIGH,
    progress='patient is frequenting local farmers market to find healthy options'
)
```

---

### HistoryOfPresentIllness

**Command-specific parameters**:

| Name        | Type     | Required to commit | Description                                                |
|:------------|:---------|:---------|:-----------------------------------------------------------|
| `narrative` | _string_ | `true`   | The narrative of the patient's history of present illness. |

**Example**:

```python
from canvas_sdk.commands import HistoryOfPresentIllnessCommand

hpi = HistoryOfPresentIllnessCommand(
        note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
        narrative='presents with chronic back pain and headaches'
    )
```

---


### ImagingOrder

**Command-specific parameters**:

| Name                    | Type              | Required to delegate / sign | Description                                                                   |
|:------------------------|:------------------|:---------|:------------------------------------------------------------------------------|
| `image_code`            | _string_          | `true`   | Code identifier of the imaging order. Search with the [imaging-codes endpoint](/sdk/utils/#searching-for-imaging-codes).                                         |
| `diagnosis_codes`       | _list[string]_    | `true`   | ICD-10 Diagnosis codes justifying the imaging order. Search with the [ICD-10 condition endpoint](/sdk/utils/#get-icdcondition--icd-10-conditions).                          |
| `priority`              | _[Priority](#imagingorder-priority) enum_   | `false`  | Priority of the imaging order. Must be one of [`ImagingOrderCommand.Priority`](#imagingorder-priority). |
| `additional_details`    | _string_          | `false`  | Additional details or instructions related to the imaging order (max length: 1024 characters). |
| `service_provider`      | _[ServiceProvider](#serviceprovider)_ | `true`   | Service provider of the imaging order. Search with the [contacts endpoint](/sdk/utils/#searching-for-contacts-and-service-providers).                                        |
| `comment`               | _string_          | `false`  | Additional comments (max length: 1024 characters).                            |
| `ordering_provider_key` | _string_          | `true`   | The [Staff](/sdk/data-staff/#staff) `id` of the provider ordering the imaging.                                |
| `linked_items_urns`     | _list[string]_    | `false`  | List of URNs for items linked to the imaging order command. See [Linked item URNs](#linked-item-urns). |
| `assessment_id`         | _string_          | `false`  | The id (a UUID) of the [Assessment](/sdk/data-assessment/#assessment) that an Assess command in the same note records as its [anchor object](/sdk/data-command/#the-anchor-object). Any other id is rejected on `originate` and `edit`, including an id from another note, the Assessment a Diagnose command creates, and the Assessment of an Assess command entered in error. The link clears automatically if that Assessment is deleted or entered in error, or if [a move puts the two in different notes](/sdk/data-assessment/#commands-linked-to-an-assessment). Linking also adds the assessed condition's ICD-10 codes to `diagnosis_codes` unless they're already listed, with or without the dot (`M10.9` or `M109`). Clearing the link, or moving it to another [Assess](#assess), removes only the codes the link added. |

**Command-specific actions**:

| Action Name        | Available When       | Description                                                       |
|--------------------|----------------------|-------------------------------------------------------------------|
| `delegate_action`  | command is staged    | Delegates the order by creating a task.                           |
| `sign_action`      | command is staged    | Signs the order, transitioning it from staged to committed state. |
| `print_specialist` | command is committed | Prints the order using a specialist-focused template.             |
| `print_patient`    | command is committed | Prints the order using a patient-friendly template.               |
| `fax`              | command is committed | Transmits the order electronically via fax.                       |



**Enums and Types**:

<a id="imagingorder-priority"></a>

**`Priority`**

| Priority  | Value       | Description               |
|:----------|:------------|:--------------------------|
| `ROUTINE` | `"Routine"` | A routine order.          |
| `URGENT`  | `"Urgent"`  | An urgent order.          |
| `STAT`    | `"STAT"`    | A STAT (immediate) order. |

**Example**:

```python
from canvas_sdk.commands import ImagingOrderCommand
from canvas_sdk.commands.constants import ServiceProvider

imaging_order = ImagingOrderCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    image_code="G0204",
    diagnosis_codes=["E119"],
    priority=ImagingOrderCommand.Priority.ROUTINE,
    comment="this is a comment",
    additional_details="more details",
    ordering_provider_key="b8a7c6d5-4e3f-4a2b-9c1d-0e8f7a6b5c4d",
    service_provider=ServiceProvider(
      first_name="Clinic",
      last_name="Imaging",
      practice_name="Clinic Imaging",
      specialty="radiology",
      business_address="Street Address",
      business_phone="1234569874",
      business_fax="1234569874"
 ),
)
```

---

### ImagingReview

**Command-specific parameters**:

| Name                     | Type                                     | Required to commit | Description                                                                                                    |
|--------------------------|:-----------------------------------------|:---------|:---------------------------------------------------------------------------------------------------------------|
| `report_ids`             | _list[string]_                           | `true`   | List of [ImagingReport](/sdk/data-imaging/#imagingreport) IDs to review. Must be reports on that patient's chart.                                                                          |
| `message_to_patient`     | _string_                                 | `false`  | Message to communicate findings to the patient (max length: 2048 characters).                                  |
| `communication_method`   | _[ReportReviewCommunicationMethod](#reportreviewcommunicationmethod) enum_   | `false`  | Method for patient communication. Must be one of [`ReportReviewCommunicationMethod`](#reportreviewcommunicationmethod).       |
| `linked_items_urns`      | _list[string]_                           | `false`  | List of URNs for items linked to the review. See [Linked item URNs](#linked-item-urns). |
| `comment`                | _string_                                 | `false`  | Internal comment about the review (max length: 2048 characters).                                               |

**Example**:

```python
from canvas_sdk.commands import ImagingReviewCommand
from canvas_sdk.commands.commands.review import ReportReviewCommunicationMethod
from canvas_sdk.v1.data import ImagingReport, Patient

patient = Patient.objects.get(id="patient-id")
# Get imaging reports to review
imaging_reports = ImagingReport.objects.filter(patient=patient, review__isnull=True, review_mode='RR')
report_ids = [str(report.id) for report in imaging_reports]

imaging_review = ImagingReviewCommand(
    note_uuid="a1b2c3d4-e5f6-4a5b-8c9d-0e1f2a3b4c5d",
    report_ids=report_ids,
    message_to_patient="Your imaging results show no abnormalities.",
    communication_method=ReportReviewCommunicationMethod.DELEGATED_CALL_CAN_LEAVE_MESSAGE,
    comment="All clear, no follow-up needed."
)
```

---

### ImmunizationStatement

**Command-specific parameters**:

| Name               | Type                 | Required to commit | Description                                                                                                         |
|--------------------|----------------------|----------|---------------------------------------------------------------------------------------------------------------------|
| `cpt_code`         | _string_ or _[Coding](#coding)_ | `false`* | The CPT code for the immunization procedure. Used with CVX code to search against ontologies server for validation. Search with the [immunization endpoint](/sdk/utils/#get-cptimmunization--search-immunizations). |
| `cvx_code`         | _string_ or _[Coding](#coding)_ | `false`* | The CVX code for the vaccine administered. Used with CPT code to search against ontologies server for validation. Search with the [immunization endpoint](/sdk/utils/#get-cptimmunization--search-immunizations).   |
| `unstructured`     | _[Coding](#coding)_             | `false`* | Free-text immunization description.                                                                                 |
| `approximate_date` | _[ApproximateDate](#approximatedate)_ | `false`  | The approximate date when the immunization was administered. Send a year or a month when that's all you know. |
| `comments`         | _string_             | `false`  | Additional comments about the immunization (max 255 characters).                                                    |

*Must provide either both `cpt_code` and `cvx_code` together, or `unstructured` alone (cannot mix structured and unstructured).

**Coding Support**:

The `cpt_code` and `cvx_code` parameters accept either:
- **String**: Looks up the code in the respective system (CPT or CVX)
- **Coding object**: Allows structured coding
  - `cpt_code` must use system: `CPT`
  - `cvx_code` must use system: `CVX`
  - Required fields: `system`, `code`
  - Optional field: `display`

The `unstructured` parameter:
- **Coding object**: For free-text immunizations
  - Required system: `UNSTRUCTURED`
  - Required fields: `system`, `code`
  - Optional field: `display`

**Examples**:

```python
from canvas_sdk.commands.commands.immunization_statement import ImmunizationStatementCommand
from canvas_sdk.commands.constants import CodeSystems, Coding
from datetime import date

immunization_statement = ImmunizationStatementCommand(
    cpt_code="90724",
    cvx_code="88",
    approximate_date=date(2024, 1, 15),
    comments="Patient received influenza vaccine"
)

# Using Coding objects for structured codes
immunization_statement_coded = ImmunizationStatementCommand(
    cpt_code=Coding(
        system=CodeSystems.CPT,
        code="90724"
    ),
    cvx_code=Coding(
        system=CodeSystems.CVX,
        code="88"
    ),
    approximate_date=date(2024, 1, 15),
    comments="Patient received influenza vaccine"
)

# Using unstructured (free text immunization)
immunization_statement_unstructured = ImmunizationStatementCommand(
    unstructured=Coding(
        system=CodeSystems.UNSTRUCTURED,
        code="COVID-19 booster at pharmacy"
    ),
    approximate_date=date(2024, 1, 15)
)
```

---

### Immunize

Records a vaccine **administered** during the visit, including the lot it came from.

**Command-specific parameters**:

| Name              | Type      | Required to commit | Description                                                                                                |
|-------------------|-----------|--------------------|------------------------------------------------------------------------------------------------------------|
| `vaccine_id`      | _UUID_    | `true`             | The `id` of a [Vaccine](/sdk/data-vaccine/#vaccine) in this instance's catalog. Must be active.            |
| `lot_id`          | _UUID_    | `false`*           | The `id` of a [VaccineLot](/sdk/data-vaccine/#vaccinelot) with doses on hand.                              |
| `lot_number`      | _string_  | `false`*           | A lot number this instance does not stock, recorded as free text (max 20 characters).                      |
| `manufacturer`    | _string_  | `false`            | The vaccine's manufacturer (max 100 characters).                                                           |
| `expiration_date` | _date_    | `false`            | The lot's expiration date.                                                                                 |
| `sig`             | _string_  | `false`            | Directions, as free text - for example `"0.5 mL IM, left deltoid"` (max 75 characters).                    |
| `consent_given`   | _boolean_ | `true`             | Whether the patient consented after reviewing the Vaccine Information Statement. Must be `true` to commit. |
| `given_by_id`     | _string_  | `true`             | The `id` of the [Staff](/sdk/data-staff/#staff) member who administered the vaccine. Must be active.       |
| `assessment_id`   | _string_  | `false`            | The id (a UUID) of the [Assessment](/sdk/data-assessment/#assessment) that an Assess command in the same note records as its [anchor object](/sdk/data-command/#the-anchor-object). Any other id is rejected on `originate` and `edit`, including an id from another note, the Assessment a Diagnose command creates, and the Assessment of an Assess command entered in error. The link clears automatically if that Assessment is deleted or entered in error, or if [a move puts the two in different notes](/sdk/data-assessment/#commands-linked-to-an-assessment). |

*`lot_id` and `lot_number` are mutually exclusive; supplying both raises an error. Either may
be omitted.

**Choosing a vaccine and lot**:

Both are instance-specific data, so look them up rather than hard-coding identifiers. A
vaccine is only selectable on a note if it is active and carries an active CPT charge. See
[Vaccine](/sdk/data-vaccine/) for the query.

**Manufacturer and expiration**:

When you supply a `lot_id` and leave `manufacturer` or `expiration_date` unset, the
command fills them in from the lot. Anything you set explicitly is used as-is - including an explicit `None`, which is
treated as a deliberate choice to leave the field empty rather than as an omission.

A `lot_number` is free text with no inventory record behind it, so nothing is derived
from it; set `manufacturer` and `expiration_date` yourself if you want them recorded.

**Example**:

```python?partial=true
from datetime import date

from canvas_sdk.commands.commands.immunize import ImmunizeCommand
from canvas_sdk.v1.data import Vaccine, VaccineLot

vaccine = Vaccine.objects.filter(active=True, cvx_code="135").first()
lot = VaccineLot.objects.filter(vaccine__id=vaccine.id, on_hand_inventory__gt=0).first()

# manufacturer and expiration_date are taken from the lot
immunize = ImmunizeCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    vaccine_id=vaccine.id,
    lot_id=lot.id,
    sig="0.5 mL IM, left deltoid",
    consent_given=True,
    given_by_id="b8a7c6d5-4e3f-4a2b-9c1d-0e8f7a6b5c4d",
)

# A lot the instance does not stock: supply the details yourself
immunize_unstocked = ImmunizeCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    vaccine_id=vaccine.id,
    lot_number="ABC-12345",
    manufacturer="Acme Vaccines",
    expiration_date=date(2028, 1, 31),
    sig="0.5 mL IM, left deltoid",
    consent_given=True,
    given_by_id="b8a7c6d5-4e3f-4a2b-9c1d-0e8f7a6b5c4d",
)
```

---

### Instruct

**Command-specific parameters**:

| Name      | Type       | Required to commit | Description                                                           |
|-----------|------------|----------|-----------------------------------------------------------------------|
| `coding`  | __[Coding](#coding)__ | `true`   | The SNOMED code or UNSTRUCTURED code that represents the instruction. Search SNOMED with the [instruction endpoint](/sdk/utils/#get-snomedinstruction--instructions). |
| `comment` | _string_   | `false`  | Additional comments related to the instruction.                       |
| `assessment_id` | _string_ | `false` | The id (a UUID) of the [Assessment](/sdk/data-assessment/#assessment) that an Assess command in the same note records as its [anchor object](/sdk/data-command/#the-anchor-object). Any other id is rejected on `originate` and `edit`, including an id from another note, the Assessment a Diagnose command creates, and the Assessment of an Assess command entered in error. The link clears automatically if that Assessment is deleted or entered in error, or if [a move puts the two in different notes](/sdk/data-assessment/#commands-linked-to-an-assessment). |

<!-- source: discussion #1047 -->
The Educational Material command only supports a fixed set of selectable values and is not available in this commands module. For free-text patient education, use `InstructCommand` instead — its `UNSTRUCTURED` coding accepts arbitrary instruction text.

**Example**:

```python
from canvas_sdk.commands import InstructCommand
from canvas_sdk.commands.constants import CodeSystems, Coding

# SNOMED code
InstructCommand(
    note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
    coding=Coding(system=CodeSystems.SNOMED, code="65921008"),
    comment="To address mild dehydration symptoms"
)

# UNSTRUCTURED code
InstructCommand(
    note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
    coding=Coding(system=CodeSystems.UNSTRUCTURED, code="Physical medicine neuromuscular training"),
)
```

---

### LabOrder

The `LabOrderCommand` is used to initiate a lab order through the Canvas system.
This command requires detailed information about the lab partner, the tests being ordered, and the provider placing the
order.

<!-- source: discussion #574 -->
<!-- REVIEW: clinical-accuracy sign-off required -->
There is no dedicated endpoint for ordering labs or medications. Labs and prescriptions are ordered by creating `LabOrderCommand` and [Prescribe](#prescribe) commands in a note via the SDK, typically in response to an [event](/sdk/events/).
Built-in validations ensure that:

- The specified lab partner exists (whether provided by name or ID).
- The ordered tests are available for the chosen lab partner.

**Electronic ordering:** LabOrder commands support the `send()` method for electronic ordering of signed orders directly to lab partners. However, electronic ordering has additional requirements:

- Only lab partners with electronic ordering enabled support the `send()` method.
- The command must be committed/signed before it can be sent electronically.
- The patient must have an address and phone number on file.
- The ordering provider must have an NPI.

**Command-specific parameters**:

| Name                    | Type           | Required to send | Description                                                                                                                                                      |
|-------------------------|----------------|----------|------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `lab_partner`           | _string_       | `true`   | The [lab partner](/sdk/data-lab-partner-and-test/#labpartner) processing the order. Accepts either the lab partner’s name or its unique identifier (ID).                                                       |
| `tests_order_codes`     | _list[string]_ | `true`   | A list of codes or IDs for the [tests](/sdk/data-lab-partner-and-test/#labpartnertest-attributes) being ordered. The system verifies that each provided value corresponds to an available test for the specified lab partner. |
| `ordering_provider_key` | _string_       | `false`  | The [Staff](/sdk/data-staff/#staff) `id` of the provider ordering the tests.                                                                                                                     |
| `diagnosis_codes`       | _list[string]_ | `false`  | ICD-10 Diagnosis codes justifying the lab order. Search with the [ICD-10 condition endpoint](/sdk/utils/#get-icdcondition--icd-10-conditions).                                                                                                                 |
| `fasting_required`      | _boolean_      | `false`  | Indicates if fasting is required for the tests.                                                                                                                  |
| `comment`               | _string_       | `false`  | Additional comments related to the lab order (max length: 128 characters).                                                                                        |
| `assessment_id`         | _string_       | `false`  | The id (a UUID) of the [Assessment](/sdk/data-assessment/#assessment) that an Assess command in the same note records as its [anchor object](/sdk/data-command/#the-anchor-object). Any other id is rejected on `originate` and `edit`, including an id from another note, the Assessment a Diagnose command creates, and the Assessment of an Assess command entered in error. The link clears automatically if that Assessment is deleted or entered in error, or if [a move puts the two in different notes](/sdk/data-assessment/#commands-linked-to-an-assessment). Linking also adds the assessed condition's ICD-10 codes to `diagnosis_codes` unless they're already listed, with or without the dot (`M10.9` or `M109`). Clearing the link, or moving it to another [Assess](#assess), removes only the codes the link added. |

**Command-specific actions**:

| Action Name              | Available When       | Description                                                               |
|--------------------------|----------------------|---------------------------------------------------------------------------|
| `sign_send_action`       | command is staged    | Signs and immediately sends the order electronically to the lab partner.  |
| `send_action`            | command is staged    | Sends the order electronically to the chosen lab partner.                 |
| `sign_action`            | command is staged    | Signs the order, transitioning it from staged to committed state.         |
| `print_requisition_form` | command is committed | Prints the order using a requisition-focused template for lab submission. |
| `print_specimen_label`   | command is committed | Prints the template using a specimen-focused template.                    |
| `fax_requisition_form`   | command is committed | Transmits the order electronically via fax.                               |

**ABN Workflow Actions**

When the ABN (Advance Beneficiary Notice) workflow is enabled, additional actions become available:

| Action Name       | Available When    | Description                                                       |
|-------------------|-------------------|-------------------------------------------------------------------|
| `send_abn_signed` | command is staged | Sends the order electronically after ABN requirements are met.    |
| `make_changes`    | command is staged | Allows modifications to complete ABN requirements before sending. |

#### Validations

- **Lab Partner Validation:**
  The system checks that the provided `lab_partner` (by name or ID) exists in the system. If no matching lab partner is
  found, a validation error is raised.

- **Tests Order Codes Validation:**
  Each test code or ID in `tests_order_codes` is verified against the tests available for the specified lab partner. If
  one or more tests cannot be found, the error will indicate which codes or IDs are missing.

**Example**:

```python
from canvas_sdk.commands import LabOrderCommand
from canvas_sdk.v1.data.lab import LabPartner, LabPartnerTest

partner = LabPartner.objects.first()
tests = [test.order_code for test in LabPartnerTest.objects.filter(lab_partner=partner)]

LabOrderCommand(
  lab_partner=str(partner.id),
  tests_order_codes=tests,
  ordering_provider_key="b8a7c6d5-4e3f-4a2b-9c1d-0e8f7a6b5c4d",
  diagnosis_codes=["E119"],
  fasting_required=True,
  comment="Patient should fast for 8 hours before the test."
)
```

---

### LabReview

**Command-specific parameters**:

| Name                     | Type                                     | Required to commit | Description                                                                                                    |
|--------------------------|:-----------------------------------------|:---------|:---------------------------------------------------------------------------------------------------------------|
| `report_ids`             | _list[string]_                           | `true`   | List of [LabReport](/sdk/data-labs/#labreport) IDs to review. Must be reports on that patient's chart.                                                                              |
| `message_to_patient`     | _string_                                 | `false`  | Message to communicate findings to the patient (max length: 2048 characters).                                  |
| `communication_method`   | _[ReportReviewCommunicationMethod](#reportreviewcommunicationmethod) enum_   | `false`  | Method for patient communication. Must be one of [`ReportReviewCommunicationMethod`](#reportreviewcommunicationmethod).           |
| `linked_items_urns`      | _list[string]_                           | `false`  | List of URNs for items linked to the review. See [Linked item URNs](#linked-item-urns). |
| `comment`                | _string_                                 | `false`  | Internal comment about the review (max length: 2048 characters).                                               |

**Example**:

```python
from canvas_sdk.commands import LabReviewCommand
from canvas_sdk.commands.commands.review import ReportReviewCommunicationMethod
from canvas_sdk.v1.data import LabReport, Patient

patient = Patient.objects.get(id="patient-id")
# Get lab reports to review
lab_reports = LabReport.objects.filter(patient=patient, review__isnull=True, review_mode='RR')
report_ids = [str(report.id) for report in lab_reports]

lab_review = LabReviewCommand(
    note_uuid="a1b2c3d4-e5f6-4a5b-8c9d-0e1f2a3b4c5d",
    report_ids=report_ids,
    message_to_patient="Your lab results are within normal range.",
    communication_method=ReportReviewCommunicationMethod.DELEGATED_CALL_CAN_LEAVE_MESSAGE,
    comment="All values normal, no follow-up needed."
)
```

---

### MedicalHistory

Backfills a condition the patient had in the past that is not active now. See
[Recording a condition](#recording-a-condition) for how it compares to Assess and AddCondition.

MedicalHistory records a condition only when the patient's chart doesn't already have its ICD-10
code. Codes match regardless of dots and case. For a code that's already on the chart:

- If the condition is active, use [Resolve Condition](#resolve-condition) to move it to past
  medical history.
- If the condition is resolved, use [Assess](#assess) with `icd10_code`.

A staged MedicalHistory with a charted code shows a message naming the command to use, and
committing it records nothing. When a plugin commits one with `commit()`, the command stays staged
and the plugin gets no error.

The condition is recorded as a problem list item. Clinicians can also pick an optional
**Category Domain**. `MedicalHistoryCommand` has no parameter for it, so a plugin's MedicalHistory
records no domain. Plugins can read the choice as `category_domain` in the command's data: `sdoh`,
`functional-status`, `disability-status`, `cognitive-status`, or an empty string for none.

**Command-specific parameters**:

| Name                     | Type      | Required to commit | Description                                                |
|--------------------------|-----------|----------|------------------------------------------------------------|
| `past_medical_history`   | _string_  | `true`   | An ICD-10 code or description of the past medical condition. ICD-10 codes are strongly preferred (see note below). Search with the [ICD-10 condition endpoint](/sdk/utils/#get-icdcondition--icd-10-conditions). |
| `approximate_start_date` | _[ApproximateDate](#approximatedate)_ | `false`  | Approximate start date of the condition. Send a year or a month when that's all you know. |
| `approximate_end_date`   | _[ApproximateDate](#approximatedate)_ | `false`  | Approximate end date of the condition. Send a year or a month when that's all you know. |
| `show_on_condition_list` | _boolean_ | `false`  | Whether the condition should appear on the condition list. |
| `comments`               | _string_  | `false`  | Additional comments (max length: 1000 characters).         |

**Important: Use ICD-10 codes for accurate matching.** The `past_medical_history` field searches for matching conditions and selects the first result. When a text description is provided, similar conditions may match first. To guarantee the correct condition, pass the ICD-10 code directly (e.g., `"I1010"`).

**Example**:

```python
from canvas_sdk.commands import MedicalHistoryCommand
from datetime import date

# Preferred: use the ICD-10 code for exact matching
MedicalHistoryCommand(
    past_medical_history="I1010",  # Resistant Hypertension
    approximate_start_date=date(2015, 1, 1),
    show_on_condition_list=True,
    comments="Controlled with medication."
)

# Also works but may match a different condition if the description is ambiguous
MedicalHistoryCommand(
    past_medical_history="Resistant Hypertension",
    approximate_start_date=date(2015, 1, 1),
    show_on_condition_list=True,
    comments="Controlled with medication."
)
```

{% include alert.html type="info" content="Once another command, such as an Assess, has a committed assessment of the condition this command recorded, the command can no longer be entered in error. This holds for plugins as well as for the note: an <a href='#enter_in_error'><code>ENTER_IN_ERROR</code></a> effect against such a command is rejected with <em>Command could not be entered in error due to command-specific business logic</em>. It can be entered in error again once that assessment is entered in error." %}

---

### MedicationStatement

Records a medication the patient reports taking, without prescribing it. See [Recording a medication](#recording-a-medication) for how it compares to the other medication commands.

**Command-specific parameters**:

| Name       | Type                 | Required to commit | Description                                            |
|:-----------|:---------------------|:---------|:-------------------------------------------------------|
| `fdb_code` | _string_ or _[Coding](#coding)_ | `true`   | The [FDB code](/sdk/utils/#fdb_code) of the medication |
| `sig`      | _string_             | `false`  | Administration details of the medication (max length: 1000 characters). |

**Coding Support**:

The `fdb_code` parameter accepts either:
- **String (FDB code)**: Looks up the medication in the FDB system
- **Coding object**: Allows structured or unstructured coding
  - Supported systems: `FDB`, `UNSTRUCTURED`
  - Required fields: `system`, `code`
  - Optional field: `display`

<!-- source: discussion #807 -->
<!-- REVIEW: clinical-accuracy sign-off required -->
**Converting an RxNorm code to an FDB code:** MedicationStatement requires an FDB code; it cannot be originated directly from an RxNorm RXCUI. If you have an RxNorm code, use the [ontologies service](/sdk/utils/#searching-for-medications) grouped-medication lookup, which returns a `med_medication_id` — that value is the FDB code:

```python
from urllib.parse import urlencode

from canvas_sdk.utils.http import ontologies_http

# search for a specific RxNorm RXCUI
response_json = ontologies_http.get_json(f"/fdb/grouped-medication/?{urlencode({'rxnorm_rxcui': 313782})}").json()
```

**Example**:

```python
from canvas_sdk.commands import MedicationStatementCommand
from canvas_sdk.commands.constants import CodeSystems, Coding

# Using an FDB code string (recommended for FDB medications)
medication_statement = MedicationStatementCommand(
    note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
    fdb_code='198698',
    sig='two pills taken orally'
)

# Using an FDB Coding object
medication_statement_fdb = MedicationStatementCommand(
    note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
    fdb_code=Coding(
        system=CodeSystems.FDB,
        code='198698',
        display='aspirin 81 mg oral tablet'
    ),
    sig='two pills taken orally'
)

# Using unstructured (free text medication)
medication_statement_unstructured = MedicationStatementCommand(
    note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
    fdb_code=Coding(
        system=CodeSystems.UNSTRUCTURED,
        code='Herbal supplement for joint health'
    )
)
```

---

### OrderDme

Orders durable medical equipment (DME), such as a wheelchair, catheter, or shower chair, from a note and sends the order to a supplier. Order a product from your DME formulary with `dme_product_id`, or describe an off-formulary item with `free_text_item`.

Admins manage the formulary in the Django Admin UI under **DME Products**. In a plugin, look up a product and its ID with the [DmeProduct](/sdk/data-dme/#dmeproduct) data model, as the example below does.

**Command-specific parameters**:

| Name                    | Type                                  | Required to sign | Description |
|:------------------------|:--------------------------------------|:-----------------|:------------|
| `dme_product_id`        | _string_                              | `true`, unless `free_text_item` is set | The `id` of an active [DmeProduct](/sdk/data-dme/#dmeproduct) in your DME formulary. Can't be combined with `free_text_item`. |
| `free_text_item`        | _string_                              | `true`, unless `dme_product_id` is set | Description of an off-formulary item (max length: 255 characters). Can't be combined with `dme_product_id`. |
| `diagnosis_codes`       | _list[string]_                        | `true`  | ICD-10 Diagnosis codes justifying the order. Search with the [ICD-10 condition endpoint](/sdk/utils/#get-icdcondition--icd-10-conditions). |
| `quantity`              | _integer_                             | `true`  | Number of units ordered. Must be at least 1. |
| `length_of_need`        | _string_                              | `false` | How long the patient needs the equipment, such as `"6 months"` or `"Lifetime"` (max length: 255 characters). Canvas prints this text on the order as written. |
| `service_provider`      | _[ServiceProvider](#serviceprovider)_ | `false` | The supplier the order is sent to. Search with the [contacts endpoint](/sdk/utils/#searching-for-contacts-and-service-providers). |
| `ordering_provider_key` | _string_                              | `true`  | The [Staff](/sdk/data-staff/#staff) `id` of the provider ordering the equipment. The staff member must be active and able to prescribe. |
| `assessment_id`         | _string_                              | `false` | The id (a UUID) of the [Assessment](/sdk/data-assessment/#assessment) that an Assess command in the same note records as its [anchor object](/sdk/data-command/#the-anchor-object). Any other id is rejected on `originate` and `edit`, including an id from another note, the Assessment a Diagnose command creates, and the Assessment of an Assess command entered in error. The link clears automatically if that Assessment is deleted or entered in error, or if [a move puts the two in different notes](/sdk/data-assessment/#commands-linked-to-an-assessment). Linking also adds the assessed condition's ICD-10 codes to `diagnosis_codes` unless they're already listed, with or without the dot (`M10.9` or `M109`). Clearing the link, or moving it to another [Assess](#assess), removes only the codes the link added. |

Setting both `dme_product_id` and `free_text_item`, a `quantity` below 1, or a `length_of_need` longer than 255 characters raises a validation error when you create the command object.

Canvas leaves a field empty when its value doesn't resolve. A `dme_product_id` resolves only to an active formulary product, and an `ordering_provider_key` only to an active staff member. Diagnosis codes that don't match an ICD-10 condition are dropped. The command can't be signed until every required field has a value. Signing also fails when the ordering provider isn't an active prescriber, because the printed order names them as the signer.

Signing saves the item's formulary name and code and the indications with the order, along with the patient's latest height and weight. Later changes to the formulary or the patient's vitals don't change the printed order.

**Command-specific actions**:

| Action Name   | Available When       | Description                                                                 |
|---------------|----------------------|-----------------------------------------------------------------------------|
| `sign_action` | command is staged    | Signs the order, transitioning it from staged to committed state.           |
| `print_order` | command is committed | Prints the order as a requisition. Requires printing access. |
| `fax`         | command is committed | Faxes the order, prefilling the supplier's fax number when one is on file. Requires printing access. |

To filter or annotate the products, indications, suppliers, and ordering providers a user sees while filling in the command, handle the `PRE_SEARCH` and `POST_SEARCH` [events](/sdk/events/#order-dme-command) for the `ITEM`, `INDICATIONS`, `SEND_TO`, and `ORDERING_PROVIDER` fields, such as `ORDER_DME__ITEM__POST_SEARCH`.

Suppliers you create with the [ServiceProvider effect](/sdk/effect-service-provider/) aren't searched in **Send to** automatically. To offer them there, see [Offering your own providers alongside the directory](/guides/customize-search-results/#offering-your-own-providers-alongside-the-directory).

**Example**:

```python
from canvas_sdk.commands import OrderDmeCommand
from canvas_sdk.commands.constants import ServiceProvider
from canvas_sdk.v1.data import DmeProduct

supplier = ServiceProvider(
    first_name="Acme",
    last_name="Medical Supply",
    practice_name="Acme Medical Supply",
    specialty="Durable Medical Equipment",
    business_fax="5555550100",
)

# A product from the DME formulary, looked up by its HCPCS code.
# get() raises an error unless exactly one active product has this code.
wheelchair = DmeProduct.objects.get(code="K0001", active=True)

formulary_order = OrderDmeCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    dme_product_id=str(wheelchair.id),
    diagnosis_codes=["N186"],
    quantity=1,
    length_of_need="Lifetime",
    service_provider=supplier,
    ordering_provider_key="b8a7c6d5-4e3f-4a2b-9c1d-0e8f7a6b5c4d",
)

# An off-formulary item
free_text_order = OrderDmeCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    free_text_item="Bariatric shower chair",
    diagnosis_codes=["E6601"],
    quantity=1,
    length_of_need="12 months",
    service_provider=supplier,
    ordering_provider_key="b8a7c6d5-4e3f-4a2b-9c1d-0e8f7a6b5c4d",
)
```

---

### SurgicalHistory

Records a past surgical procedure, coded in SNOMED. See [Recording a condition](#recording-a-condition) for how it compares to the other condition commands.

**Command-specific parameters**:

| Name                    | Type                 | Required to commit | Description                                        |
|-------------------------|----------------------|----------|----------------------------------------------------|
| `past_surgical_history` | _string_ or _[Coding](#coding)_ | `true`   | A description of the past surgical procedure. Search with the [procedures endpoint](/sdk/utils/#get-snomedprocedures--surgical-history-procedures).      |
| `approximate_date`      | _[ApproximateDate](#approximatedate)_ | `false`  | Approximate date of the surgery. Send a year or a month when that's all you know. |
| `comment`               | _string_             | `false`  | Additional comments (max length: 1000 characters). |

**Coding Support**:

The `past_surgical_history` parameter accepts either:
- **String**: Searches for matching surgical procedures and selects the first result.
- **Coding object**: Allows structured or unstructured coding
  - Supported systems: `SNOMED`, `UNSTRUCTURED`
  - Required fields: `system`, `code`
  - Optional field: `display`

**Example**:

```python
from canvas_sdk.commands import PastSurgicalHistoryCommand
from canvas_sdk.commands.constants import CodeSystems, Coding
from datetime import date

# Using a string (searches and takes the first result)
PastSurgicalHistoryCommand(
    past_surgical_history="Appendectomy",
    approximate_date=date(2008, 6, 15),
    comment="No complications reported."
)

# Using a SNOMED code
surgical_history_snomed = PastSurgicalHistoryCommand(
    past_surgical_history=Coding(
        system=CodeSystems.SNOMED,
        code="80146002",
        display="Appendectomy"
    ),
    approximate_date=date(2008, 6, 15),
    comment="No complications reported."
)

# Using unstructured (free text)
surgical_history_unstructured = PastSurgicalHistoryCommand(
    past_surgical_history=Coding(
        system=CodeSystems.UNSTRUCTURED,
        code="Minor outpatient procedure on left knee"
    ),
    approximate_date=date(2020, 3, 10)
)
```

---

### Perform

**Command-specific parameters**:

| Name       | Type                 | Required to commit | Description                                          |
|------------|----------------------|----------|------------------------------------------------------|
| `cpt_code` | _string_ or _[Coding](#coding)_ | `true`   | The CPT code of the procedure or action performed. Look it up in the [Charge Description Master](/sdk/data-charge-description-master/#chargedescriptionmaster).   |
| `notes`    | _string_             | `false`  | Additional notes related to the performed procedure. |
| `assessment_id` | _string_        | `false`  | The id (a UUID) of the [Assessment](/sdk/data-assessment/#assessment) that an Assess command in the same note records as its [anchor object](/sdk/data-command/#the-anchor-object). Any other id is rejected on `originate` and `edit`, including an id from another note, the Assessment a Diagnose command creates, and the Assessment of an Assess command entered in error. The link clears automatically if that Assessment is deleted or entered in error, or if [a move puts the two in different notes](/sdk/data-assessment/#commands-linked-to-an-assessment). |

**Coding Support**:

The `cpt_code` parameter accepts either:
- **String**: Searches for matching procedures
- **Coding object**: Allows structured or unstructured coding
  - Supported systems: `CPT`, `UNSTRUCTURED`
  - Required fields: `system`, `code`
  - Optional field: `display`

**Example**:

```python
from canvas_sdk.commands import PerformCommand
from canvas_sdk.commands.constants import CodeSystems, Coding

# Using a string (searches for matching procedures)
PerformCommand(
    cpt_code="99213",
    notes="Patient presented with a common cold."
)

# Using a CPT code
perform_cpt = PerformCommand(
    cpt_code=Coding(
        system=CodeSystems.CPT,
        code="99213",
        display="Office visit, established patient"
    ),
    notes="Annual wellness visit"
)

# Using unstructured (free text)
perform_unstructured = PerformCommand(
    cpt_code=Coding(
        system=CodeSystems.UNSTRUCTURED,
        code="Custom procedure performed"
    ),
    notes="Non-standard procedure documentation"
)
```

---

### Plan

**Command-specific parameters**:

| Name        | Type     | Required to commit | Description                          |
|:------------|:---------|:---------|:-------------------------------------|
| `narrative` | _string_ | `true`   | The narrative of the patient's plan. |
| `assessment_id` | _string_ | `false` | The id (a UUID) of the [Assessment](/sdk/data-assessment/#assessment) that an Assess command in the same note records as its [anchor object](/sdk/data-command/#the-anchor-object). Any other id is rejected on `originate` and `edit`, including an id from another note, the Assessment a Diagnose command creates, and the Assessment of an Assess command entered in error. The link clears automatically if that Assessment is deleted or entered in error, or if [a move puts the two in different notes](/sdk/data-assessment/#commands-linked-to-an-assessment). |

**Example**:

```python
from canvas_sdk.commands import PlanCommand

plan = PlanCommand(
    note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
    narrative='will return in 2 weeks to check on pain management'
)
```

---

### POCLabTest

The `POCLabTestCommand` is used to document the results of a Point-of-Care (POC) lab test performed
in the clinic — distinct from `LabOrder` (which sends tests to an external lab partner) and
`LabReview` (which reviews returned results). The command captures the template used, the
indications, individual measured values, and a free-text remarks field.

Built-in validations ensure that:

- The provided `template` UUID resolves to an active POC [`LabReportTemplate`](/sdk/data-lab-report-template/#labreporttemplate).
- Each `test_values` entry's `label` matches one of the template's [field labels](/sdk/data-lab-report-template/#labreporttemplatefield) (case-insensitive).

**Command-specific parameters**:

| Name          | Type              | Required to commit | Description                                                                                                          |
|---------------|-------------------|--------------------|----------------------------------------------------------------------------------------------------------------------|
| `template`    | _UUID \| string_  | `true`             | The UUID of the active POC [`LabReportTemplate`](/sdk/data-lab-report-template/#labreporttemplate). Accepts UUID instances or UUID-formatted strings.                    |
| `indications` | _list[string]_    | `false`            | ICD-10 diagnosis codes justifying the test. Search with the [ICD-10 condition endpoint](/sdk/utils/#get-icdcondition--icd-10-conditions).                                                                          |
| `test_values` | _list[[TestValue](#poclabtest-testvalue)]_ | `false`            | The measured values, each tagged with its template-field label. See [`TestValue`](#poclabtest-testvalue) below.                               |
| `remarks`     | _string (≤512)_   | `false`            | Free-text comments from the clinician.                                                                               |

**Enums and Types**:

<a id="poclabtest-testvalue"></a>
**`TestValue`**

A dataclass representing a single measured value within a POC lab test result.

| Attribute | Type     | Description                                                       |
|-----------|----------|-------------------------------------------------------------------|
| `label`   | _string_ | The template field's label (must match a field on the template).  |
| `value`   | _string_ | The measured value (as a string).                                 |

`TestValue.to_dict()` returns the `{"label": ..., "value": ...}` dict shape consumed by the runtime.

**Helper methods**:

- `set_test_value(label, value)` — Adds or replaces a test value by label. If a `TestValue` with
  the same `label` already exists on the command, it is replaced (so calling `set_test_value` twice
  with the same label leaves a single entry).

#### Validations

- **Template Validation:** The `template` UUID must resolve to a [`LabReportTemplate`](/sdk/data-lab-report-template/#labreporttemplate) that is
  `active=True` and `poc=True`. Templates from external lab partners or inactive templates are
  rejected.
- **Test Values Validation:** Each `TestValue.label` must match (case-insensitive) the `label` of
  one of the resolved template's [fields](/sdk/data-lab-report-template/#labreporttemplatefield). Unknown labels cause a validation error.

The valid labels are the `label` of each [`LabReportTemplateField`](/sdk/data-lab-report-template/#labreporttemplatefield) on the template's [`fields`](/sdk/data-lab-report-template/#labreporttemplate) relation:

```python
from canvas_sdk.v1.data import LabReportTemplate

template = LabReportTemplate.objects.active().point_of_care().first()
valid_labels = [field.label for field in template.fields.all()]
```

**Example**:

```python
from canvas_sdk.commands import POCLabTestCommand
from canvas_sdk.commands.commands.poc_lab_test import TestValue
from canvas_sdk.v1.data import LabReportTemplate

template = LabReportTemplate.objects.active().point_of_care().first()

command = POCLabTestCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    template=template.id,
    indications=["E11.9"],
    test_values=[
        TestValue(label="pH", value="6.5"),
        TestValue(label="Glucose", value="120"),
    ],
    remarks="Sample collected mid-stream",
)

# Or via the helper (overwrites by label):
command.set_test_value("pH", "6.8")
```

---

### Prescribe

Writes a new prescription for a medication the patient is not already on, and can send it to a pharmacy. See [Recording a medication](#recording-a-medication) for how it compares to the other medication commands.

**Electronic prescribing:** Prescribe commands support the `send()` method for electronic transmission of signed prescriptions. However, electronic prescribing has additional validations:

- A pharmacy must be specified on the command before it can be sent.
- The command must be committed/signed before it can be sent electronically.
- The prescriber must have an SPI (Surescripts Prescriber Identifier) number on file, or the send is restricted with `eRx unavailable, prescriber missing SPI number`. SPI is a send requirement only: a prescriber without one can still review and sign the prescription.
- For a controlled substance (a medication with a DEA schedule), the prescriber must be enrolled in EPCS, or the send is restricted with `eRx unavailable, prescriber not enrolled in EPCS`.
- For a controlled substance, the patient's [sex at birth](/sdk/data-patient/#sexatbirth) must be male or female, or the send is restricted with `eRx unavailable, patient sex at birth must be male or female`.
- `send()` from a plugin refuses a controlled substance with `Controlled substances can't be automatically sent.`, even when the prescriber and patient pass the two checks above. A prescriber sends those from the Canvas UI, where EPCS two-factor signing happens.

These validations apply to [Refill](#refill) and [AdjustPrescription](#adjustprescription) as well. All of them except the plugin refusal of controlled substances apply in the Canvas UI as well as through the SDK. In the UI, a restricted prescription offers no send action at all.

<a id="resending-a-prescription"></a>
**Resending a prescription that failed to send:** Call [`send()`](#send) again on a Prescribe, Refill, or AdjustPrescription command whose [prescription](/sdk/data-prescription/#prescription) has the `error` [status](/sdk/data-prescription/#prescriptionstatus). The resend works when the prescription failed for a reason a second attempt can fix. A plugin can use this to resend prescriptions that failed during a Surescripts or network outage. A resend is accepted after these failures, where Surescripts never accepted the prescription and nothing on it needs to change:

- Surescripts returned error 600 or 602 when Canvas sent the prescription.
- The e-prescribing gateway returned HTTP 503.
- Canvas couldn't connect to the e-prescribing gateway.
- Surescripts couldn't match Canvas's certificate to an account.

Any other error makes the resend fail with a validation error, and the prescription keeps its `error` status. Some of those errors need a change to the prescription before it can go out. Others, such as a timeout or an error Surescripts reported after accepting the prescription, mean the pharmacy may already have it. A resend could then send the patient a duplicate.

The electronic prescribing validations above still apply to a resend, so a plugin can't resend a controlled substance. When a resend succeeds, Canvas clears the prescription's `error_message`.

**Sending a prescription twice:** A plugin that submits a prescription twice doesn't send it twice. Before sending, Canvas moves the prescription to the `pending` [status](/sdk/data-prescription/#prescriptionstatus), so only one of two overlapping sends goes out. A second `send()` fails in one of two ways:

- When it overlaps the first send, it fails with the validation error `This prescription is already being sent.`
- When it arrives after the prescription has left the `open` and `error` statuses, it fails with `Command cannot be sent.`

Both apply to the first send of an open prescription as well as to a resend.

**Overriding the prescriber address:** By default, the prescriber address transmitted on the prescription is derived from the prescriber's primary practice location. For workflows where a provider works across multiple offices — for example white bagging, where the medication ships to the office where the patient is being seen — pass a `practice_location_override` to [`send()`](#send) to use a specific practice location's address instead:

```python
from canvas_sdk.commands import PrescribeCommand

def compute():
    existing_prescribe = PrescribeCommand(command_uuid='e32b85d9-ccb7-4e4f-a0e5-8783ed2d9528')

    return [existing_prescribe.send(practice_location_override='a1b2c3d4-e5f6-7890-abcd-ef1234567890')]
```

- `practice_location_override` is the `id` of a [PracticeLocation](/sdk/data-practicelocation/#practicelocation). When set, that location's business name, phone, fax, and street address replace the prescriber's default on the outgoing prescription.
- If the id does not correspond to an existing practice location, the send raises an error rather than falling back to the default address.
- The override applies only to `send()`-initiated (plugin-driven) prescriptions. It does not affect prescriptions a clinician sends from the charting UI.

<!-- source: discussion #1493 -->
<!-- REVIEW: clinical-accuracy sign-off required -->
**Signing is not supported programmatically.** A Prescribe command cannot be committed (signed) via the SDK. Surescripts requires certain elements to be present in the UI when prescribing in order to remain certified, so the prescriber must physically sign the prescription in the UI. The sign and send actions were separated into distinct steps so that the **send** step can be performed programmatically, but only after the prescription has been manually signed in the UI. The [send all prescriptions](/sdk/example-send_all_prescriptions/) example plugin demonstrates the supported programmatic-send flow.


**Command-specific parameters**:

| Name                        | Type                          | Required to review / send | Description                                                         |
|-----------------------------|-------------------------------|----------|---------------------------------------------------------------------|
| `fdb_code`                  | _string_ or _[Coding](#coding)_ | `false`* | The [FDB code](/sdk/utils/#fdb_code) of the medication, or a [Coding](#prescribe-coding-support) that names an FDB code or a Fullscript product. |
| `compound_medication_id`    | _string_                      | `false`* | The id of an existing [CompoundMedication](/sdk/data-compound-medication/#compoundmedication) to prescribe.             |
| `compound_medication_data`  | [`CompoundMedicationData`](#prescribe-compoundmedicationdata)      | `false`* | Data for creating a new compound medication inline.                 |
| `icd10_codes`               | _list[string]_                | `false`  | List of ICD-10 codes (maximum 2) associated with the prescription, with or without the dot. A code that one of the patient's active [Conditions](/sdk/data-condition/#condition) has, including an encounter diagnosis kept off the problem list, names that condition. When the prescription is committed, any other valid ICD-10 code names the patient's most recently charted condition with that code and makes it active again if it's resolved. If the patient has no charted condition with that code, the commit records the code on the chart as a new active encounter diagnosis, kept off the problem list. A code that isn't a valid ICD-10 code is left out.  |
| `sig`                       | _string_                      | `true`   | Administration instructions/details of the medication. Up to 1000 characters — see [Limits](#prescribe-limits). |
| `days_supply`               | _integer_                     | `false`  | Number of days the prescription is intended to cover.               |
| `quantity_to_dispense`      | _Decimal \| float \| integer_ | `true`   | The amount of medication to dispense. Must be greater than zero — see [Limits](#prescribe-limits). |
| `type_to_dispense`          | _[ClinicalQuantity](#clinicalquantity)_            | `true`** | Information about the form or unit of the medication to dispense. Get the available quantities from the [medication search](/sdk/utils/#searching-for-medications)'s `clinical_quantities`.   |
| `refills`                   | _integer_                     | `true`   | Number of refills allowed for the prescription. From 0 to 99 — see [Limits](#prescribe-limits). |
| `substitutions`             | _[Substitutions](#prescribe-substitutions) enum_          | `true`   | Specifies whether substitutions (e.g., generic drugs) are allowed.  |
| `pharmacy`                  | _string_                      | `false`  | The NCPDP ID of the pharmacy where the prescription should be sent. [Look it up via the pharmacy search](/sdk/utils/#searching-for-pharmacies). |
| `prescriber_id`             | _string_                      | `true`   | The [Staff](/sdk/data-staff/#staff) id of the prescriber.                                          |
| `supervising_provider_id`   | _string_                      | `false`   | The [Staff](/sdk/data-staff/#staff) id of the supervising provider of the prescriber.               |
| `note_to_pharmacist`        | _string_                      | `false`  | Additional notes or instructions for the pharmacist. Up to 210 characters — see [Limits](#prescribe-limits). |
| `assessment_id`             | _string_                      | `false`  | The id (a UUID) of the [Assessment](/sdk/data-assessment/#assessment) that an Assess command in the same note records as its [anchor object](/sdk/data-command/#the-anchor-object). Any other id is rejected on `originate` and `edit`, including an id from another note, the Assessment a Diagnose command creates, and the Assessment of an Assess command entered in error. The link clears automatically if that Assessment is deleted or entered in error, or if [a move puts the two in different notes](/sdk/data-assessment/#commands-linked-to-an-assessment). Linking also adds the assessed condition to `icd10_codes` unless `icd10_codes` already holds its ICD-10 code, with or without the dot (`M10.9` or `M109`). Clearing the link, or moving it to another [Assess](#assess), removes only the condition the link added. A prescription holds at most two codes, so a link that would add a third is rejected. When a link moves to another Assess, the condition the earlier link added doesn't count toward that limit. |

*Must provide exactly one of: fdb_code, compound_medication_id, or compound_medication_data

**[ClinicalQuantity](#clinicalquantity) is only required when `fdb_code` names an FDB code. It is optional for compound medications and [Fullscript products](#prescribe-coding-support).

<!-- source: discussion #731 -->
<!-- source: discussion #1026 -->
<!-- REVIEW: clinical-accuracy sign-off required -->
**Compound medications:** Compound medications have no FDB code, so they are referenced with `compound_medication_id` or `compound_medication_data` rather than `fdb_code`. Because a compound medication has no FDB code, the quantity-to-dispense format is not preselected — the same as the UI behavior — and must be chosen manually in the UI after the command is inserted. Do not supply `type_to_dispense` for compound medications.

<a id="prescribe-coding-support"></a>

**Coding support**:

The `fdb_code` parameter accepts either:
- **String (FDB code)**: Looks up the medication in the FDB system.
- **Coding object**: Names the medication by its code system.
  - Supported systems: `FDB`, `FULLSCRIPT`
  - Required fields: `system`, `code`, and, for `FULLSCRIPT`, `display`
  - Optional field: `display` for `FDB`

A Coding with the `FDB` system is looked up the same way as an FDB code string.

**Fullscript products:** To prescribe a Fullscript supplement, pass a Coding with the `FULLSCRIPT` system, the product's Fullscript code as `code`, and the product name as `display`. The [Fullscript example](#prescribe-fullscript-example) shows one. The prescription shows `display` as the medication name.

- `quantity_to_dispense` is the number of packages of the product to purchase, not the number of doses: a 60-day supply of one capsule a day from a 60-capsule bottle is `1`.
- A Fullscript product has no FDB clinical quantities, so set its unit with `type_to_dispense`. Put the package unit, such as `bottle`, in `description`, and pass empty strings for `representative_ndc` and `ncpdp_quantity_qualifier_code`. Without a `description`, the unit is `Unit`.
- To change the unit with `edit()`, send `fdb_code` again with the new `type_to_dispense`. An edit that sends only `type_to_dispense` is refused, because the draft holds only the unit it was created with.
- Fullscript supplements are dispensed through Fullscript, not sent to a pharmacy. Don't call `send()` on a Fullscript prescription.

**Command-specific actions**:

| Action Name        | Available When       | Description                                                              |
|--------------------|----------------------|--------------------------------------------------------------------------|
| `sign_send_action` | command is in review | Signs and immediately sends the prescription electronically.             |
| `sign_action`      | command is in review | Signs the prescription, transitioning it from staged to committed state. |
| `print_action`     | command is in review | Prints and commits the command.                                          |
| `make_changes`     | command is in review | Allow users to revert the command to staged state and make changes.      |
| `send_action`      | command is committed | Sends the prescription electronically.                                   |

**Enums and Types**

<a id="prescribe-substitutions"></a>

| Substitutions | Value           | Description                                      |
|---------------|-----------------|--------------------------------------------------|
| `ALLOWED`     | `"allowed"`     | Generic or substitute medications are permitted. |
| `NOT_ALLOWED` | `"not_allowed"` | Only the prescribed brand is allowed.            |


<a id="prescribe-compoundmedicationdata"></a>

**CompoundMedicationData**:
Data for creating a compound medication inline within a prescription.

| Field Name                 | Type     | Description                                               | Required |
|----------------------------|----------|-----------------------------------------------------------|----------|
| `formulation`              | _string_ | The compound medication formulation (max 105 characters)  | `true`   |
| `potency_unit_code`        | _[PotencyUnit](/sdk/data-compound-medication/#potencyunit) value_ | The unit of measurement for the medication. | `true`   |
| `controlled_substance`     | _[ControlledSubstanceSchedule](/sdk/data-compound-medication/#controlledsubstanceschedule) value_ | The controlled substance schedule (`N` for none). | `true`   |
| `controlled_substance_ndc` | _string_ | NDC for controlled substances (dashes removed)            | `false`* |
| `active`                   | _bool_   | Whether the compound medication is active (default: true) | `false`  |


*Required when controlled_substance is not "N" (None)


**Examples**

***Option 1: Standard Prescription (FDB Code)***
```python
from canvas_sdk.commands.constants import ClinicalQuantity
from canvas_sdk.commands import PrescribeCommand

prescription = PrescribeCommand(
    fdb_code="216092",
    icd10_codes=["R51"],
    sig="Take one tablet daily after meals",
    days_supply=30,
    quantity_to_dispense=30,
    type_to_dispense=ClinicalQuantity(
        representative_ndc="12843016128",
        ncpdp_quantity_qualifier_code="C48542"
    ),
    refills=3,
    substitutions=PrescribeCommand.Substitutions.ALLOWED,
    pharmacy="pharmacy_ncpdp_id",
    prescriber_id="a7c2e9d1-3b4f-4a6c-8e0d-5f1a2b3c4d5e",
    supervising_provider_id='c3d4e5f6-7a8b-4c9d-0e1f-2a3b4c5d6e7f',
    note_to_pharmacist="Please verify patient's insurance before processing."
)
```

***Option 2: Existing Compound Medication (by ID)***

Note: `type_to_dispense` should not be provided for compound medications as this field will auto-populate in the command when it is inserted in the note
```python
from canvas_sdk.commands.constants import ClinicalQuantity
from canvas_sdk.commands import PrescribeCommand

from canvas_sdk.v1.data.compound_medication import CompoundMedication as CompoundMedicationModel

# Get an existing compound medication (let's assume it exists in the database)
compound_med = CompoundMedicationModel.objects.filter(
    active=True,
    formulation="Testosterone 200mg/mL in Grapeseed Oil"
).first()

prescription = PrescribeCommand(
    compound_medication_id=str(compound_med.id),
    icd10_codes=["R51"],
    sig="Take one tablet daily after meals",
    days_supply=30,
    quantity_to_dispense=30,
    refills=3,
    substitutions=PrescribeCommand.Substitutions.ALLOWED,
    pharmacy="pharmacy_ncpdp_id",
    prescriber_id="a7c2e9d1-3b4f-4a6c-8e0d-5f1a2b3c4d5e",
    supervising_provider_id='c3d4e5f6-7a8b-4c9d-0e1f-2a3b4c5d6e7f',
    note_to_pharmacist="Please verify patient's insurance before processing."
)
```

***Option 3: Create New Compound Medication Inline***
```python
from canvas_sdk.commands.constants import ClinicalQuantity
from canvas_sdk.commands.commands.prescribe import PrescribeCommand, CompoundMedicationData

from canvas_sdk.v1.data.compound_medication import CompoundMedication

compound_medication_data = CompoundMedicationData(
    formulation="Testosterone 200mg/mL in Grapeseed Oil",
    potency_unit_code=CompoundMedication.PotencyUnits.GRAM,
    controlled_substance=CompoundMedication.ControlledSubstanceOptions.SCHEDULE_III,
    controlled_substance_ndc="12345678901",
    active=True,
)

prescription = PrescribeCommand(
    compound_medication_data=compound_medication_data,
    icd10_codes=["M79.3"],
    sig="Apply thin layer to affected area twice daily",
    days_supply=30,
    quantity_to_dispense=30,
    refills=3,
    substitutions=PrescribeCommand.Substitutions.ALLOWED,
    pharmacy="pharmacy_ncpdp_id",
    prescriber_id="a7c2e9d1-3b4f-4a6c-8e0d-5f1a2b3c4d5e",
    supervising_provider_id='c3d4e5f6-7a8b-4c9d-0e1f-2a3b4c5d6e7f',
    note_to_pharmacist="Please verify patient's insurance before processing."
)
```

<a id="prescribe-fullscript-example"></a>

***Option 4: Fullscript Product***
```python
from canvas_sdk.commands import PrescribeCommand
from canvas_sdk.commands.constants import ClinicalQuantity, CodeSystems, Coding

prescription = PrescribeCommand(
    fdb_code=Coding(
        system=CodeSystems.FULLSCRIPT,
        code="fullscript-12345",  # "fullscript-" and the Fullscript variant id
        display="Magnesium Glycinate 120mg",
    ),
    sig="Take 1 capsule daily",
    days_supply=60,
    quantity_to_dispense=1,  # packages of the product, not capsules
    # A supplement has no NDC or NCPDP qualifier, so only the unit is given.
    type_to_dispense=ClinicalQuantity(
        representative_ndc="",
        ncpdp_quantity_qualifier_code="",
        description="bottle",
    ),
    refills=0,
    substitutions=PrescribeCommand.Substitutions.ALLOWED,
    prescriber_id="a7c2e9d1-3b4f-4a6c-8e0d-5f1a2b3c4d5e",
)
```

**Validation Notes**

* Medication Type Validation: Exactly one of fdb_code, compound_medication_id, or compound_medication_data must be provided
* Compound Medication ID: When using compound_medication_id, the system validates that the compound medication exists
* Compound Medication Data: When using compound_medication_data:
  * All required fields in the dataclass must be provided
  * If controlled substance is not "N" (None), then controlled_substance_ndc is required
  * The formulation is limited to 105 characters
  * Any dashes in the NDC are automatically removed
  * Before creating a new compound medication, the system checks if a compound with the same formulation and potency unit code already exists. If it does, it reuses the existing compound medication instead of creating a new one.
* Potency Unit and Controlled Substance Values: Must use valid enum values from PotencyUnit and ControlledSubstanceSchedule

<a id="prescribe-limits"></a>

**Limits**

A prescription has to fit what can be transmitted to the pharmacy, so four fields are bounded. These apply to [Refill](#refill) and [AdjustPrescription](#adjustprescription) as well, which share the fields.

| Field                  | Limit           |
|------------------------|-----------------|
| `sig`                  | 1000 characters |
| `note_to_pharmacist`   | 210 characters  |
| `refills`              | 0 to 99         |
| `quantity_to_dispense` | greater than 0  |

All four are checked when the command is turned into an effect, not when the field is set. Building a command up field by field therefore never fails part-way through, and `originate()` or `edit()` reports every value that is out of bounds at once:

```python
from canvas_sdk.commands import PrescribeCommand

def compute():
    prescribe = PrescribeCommand(note_uuid='c4d1e4b8-6a5f-4b3a-9e2d-7f8a9b0c1d2e')

    # Neither assignment raises.
    prescribe.refills = 100
    prescribe.quantity_to_dispense = 0

    # This raises a validation error naming both values.
    return [prescribe.originate()]
```

---

### PhysicalExam

**Note:** The PhysicalExamCommand is a subclass of the QuestionnaireCommand, so it supports all the questionnaire features. That includes recording responses either with the `answers` parameter or with the `questions` property and `add_response()` — see [Recording responses](#questionnaire).

**Command-specific parameters**:

| Name               | Type     | Required to commit | Description                                                                     |
|:-------------------|:---------|:---------|:--------------------------------------------------------------------------------|
| `questionnaire_id` | _string_ | `true`   | The id of the [Questionnaire](/sdk/data-questionnaire/#questionnaire) being answered by the patient. The questionnaire's use case in charting must be **Physical Exam**, and it must be set to originate in charting. |
| `answers`          | _list of [Answer](#questionnaire-answer)_ | `false`  | The responses to record, one per question. Defaults to an empty list. |

<a id="toggle-questions"></a>
#### Toggle Questions Feature

The PhysicalExamCommand and the [ReviewOfSystemsCommand](#review-of-systems) both support toggling questions on/off, so practitioners can enable or disable specific questions based on patient relevance. The methods, property, and behavior described here are identical for both commands.

The following methods are available. In each, `question_id` is the [Question](/sdk/data-questionnaire/#question) `dbid` (an integer, accepted as `int` or `str`):

**Methods**:

| Method                      | Parameters                                 | Returns   | Description                                                |
|:----------------------------|:-------------------------------------------|:----------|:-----------------------------------------------------------|
| `is_question_enabled`       | `question_id: str` or `int`                | `bool`    | Check if a specific question is enabled (not skipped).     |
| `set_question_enabled`      | `question_id: str` or `int, enabled: bool` | `None`    | Enable or disable a specific question.                     |

**Properties**:

| Property           | Type   | Description                                            |
|:-------------------|:-------|:-------------------------------------------------------|
| `question_toggles` | `dict` | All current toggle states, mapping `question_id` → `enabled` — e.g. `{"12": True, "13": False, "14": True}`. |

**Example - Working with Existing Commands**:

A common use case is retrieving existing PhysicalExam commands from a note and modifying their toggle states. Here's how to work with the Canvas SDK data objects:

```python
from canvas_sdk.commands import PhysicalExamCommand
from canvas_sdk.v1.data import Command, Note
from logger import log

# Get existing physical exam commands from a note
note = Note.objects.get(id="ff287601-fff4-46c4-b21f-04760e88adf1")
physical_exam_commands = Command.objects.filter(
    note=note,
    schema_key="exam"  # Physical exam commands have schema_key "exam"
).all()

effects = []
for command in physical_exam_commands:
    # The command.data contains the question responses and skip states
    # Example structure of command.data:
    # {
    #     "questionnaire": {"value": "83d93454-25a9-404d-83a5-e0ed2ec3af00"},
    #     "question-12": "70",  # Body length response
    #     "question-13": None,   # Head circumference (no response)
    #     "skip-12": True,   # Body length is enabled (counterintuitive: skip=True means enabled)
    #     "skip-13": False,  # Head circumference is disabled
    # }

    # Create a PhysicalExamCommand instance from the existing command
    exam = PhysicalExamCommand(command_uuid=str(command.id))

    # The exam.questions property gives you access to all questions with their IDs
    log.info(f"Processing Physical Exam Command: {exam.command_uuid}")
    for question in exam.questions:
        # Each question object has an 'id' property with the question ID
        question_id = question.dbid
        if exam.is_question_enabled(question_id):
            log.info(f"Question {question_id} is enabled")

            # Check if there's a response in the command data
            question_key = f"question-{question_id}"
            if question_key in command.data:
                response = command.data[question_key]
                if response:
                    log.info(f"Response: {response}")

    # Example: Enable all questions that have responses, disable those without
    for question in exam.questions:
        question_id = question.dbid
        question_key = f"question-{question_id}"
        # Check if question has a response in command.data
        has_response = question_key in command.data and command.data[question_key]

        if has_response:
            exam.set_question_enabled(question_id, True)
        else:
            # Optionally disable questions without responses
            exam.set_question_enabled(question_id, False)

    effects.append(exam.edit())
```


**Example - Creating a New Physical Exam**:

```python
from canvas_sdk.commands import PhysicalExamCommand

# Create a new physical exam
exam = PhysicalExamCommand(
  note_uuid='a229456f-c10d-4f85-a04e-e8675d4e56dd',
  questionnaire_id='83d93454-25a9-404d-83a5-e0ed2ec3af00',
)

questions = exam.questions  # Retrieve the list of questions
# Returns: [
#               Question(
#                       self.name='question-12',
#                       self.label='Body length (in)',
#                       self.type='TXT',
#                       self.options=[ResponseOption(self.dbid=38, self.name='Body length (in)', self.code='8306-3', self.value='')],
#                       self.response=None
#               ),
#               Question(
#                       self.name='question-13',
#                       self.label='Head circumference (cm)',
#                       self.type='TXT', self.options=[ResponseOption(self.dbid=39, self.name='Head circumference (cm)', self.code='8287-5', self.value='')],
#                       self.response=None
#               )

# Check if a question is enabled
if exam.is_question_enabled("12"):
  print("Body length question is enabled.")

# Disable irrelevant questions
exam.set_question_enabled("13", False)

# Get all toggle states
states = exam.question_toggles
# Returns: {"12": True, "13": False, "14": True, ...}, where keys are question IDs and values are enabled states.

# Working with existing exam - toggle states are preserved
existing_exam = PhysicalExamCommand(command_uuid='d4e5f6a7-8b9c-4d0e-1f2a-3b4c5d6e7f80')
# All previously set toggle states are automatically loaded
```

---


### Questionnaire

#### Overview

The `QuestionnaireCommand` is used to present a questionnaire to a patient and commit their responses to an interview. It requires the ID of the questionnaire

**Automatic Questionnaire ID Loading**: When instantiating a QuestionnaireCommand with an existing `command_uuid`, the questionnaire_id will be automatically loaded from the database if not explicitly provided. This means you don't need to specify the questionnaire_id when working with existing commands.

<!-- source: discussion #1545 -->
**Note on the scoring narrative:** Setting a `result` value on the command instance has no effect — it is ignored by the command methods (`originate`, `edit`, `commit`). The questionnaire scoring narrative is instead set through the [Create a Questionnaire Result](/sdk/effect-questionnaires/#creating-a-questionnaire-result) effect. Once set, the narrative can be read from the command's `data` attribute, displays in the UI command, and (if the questionnaire is configured to show in the Social Determinants section) displays there too.

In addition to the basic parameters, this command records responses in either of two ways:

- **The `answers` parameter** — you pass the responses in, one per question, and the command works out how to apply each one. Nothing in your code branches on a question's type. Use this when you already have the question and option ids.
- **The `questions` property with `add_response()`** — you read the questionnaire's questions off the command and record a response on each question object. The keyword you pass differs by question type, so your code branches on it. Use this when you need to inspect the questions or their options at runtime to decide what to answer.

Both arrive at the same result, and they can be combined. `answers` is applied when the command's effect is built: it replaces whatever was recorded on the questions it names, and leaves a response recorded with `add_response()` on any other question alone. `answers` is not itself carried in the effect.

**Recording responses with `answers`**

The `answers` parameter takes a list of `Answer` objects, one per question. Each names a question and the response it takes; the command looks up the question, dispatches on its type, and resolves an option id to the option itself. A question id that is not in the questionnaire, an option id the question does not offer, or a response the question's type does not allow raises a `ValueError` when the effect is built.

<a id="questionnaire-answer"></a>

**`Answer` fields**:

| Name          | Type                                      | Required | Description                                                                                     |
|:--------------|:------------------------------------------|:---------|:------------------------------------------------------------------------------------------------|
| `question_id` | _integer_                                  | `true`   | The [Question](/sdk/data-questionnaire/#question) `dbid`.                                        |
| `response`    | _string_, _integer_, or _list of [Selection](#questionnaire-selection)_ | `true`   | Text for a text question, a number for an integer question, a [ResponseOption](/sdk/data-questionnaire/#responseoption) `dbid` for a radio question, an ISO 8601 `YYYY-MM-DD` string for a date question, or a list of [`Selection`](#questionnaire-selection) objects for a checkbox question. |

A checkbox question is the only kind whose responses carry comments, and each of its selections carries its own — so a comment belongs to a [`Selection`](#questionnaire-selection) rather than to the answer as a whole.

{% include alert.html type="warning" content="A date answer given through <code>answers</code> must be a string. <code>response</code> accepts a string, an integer or a list of <code>Selection</code>, so a <code>datetime.date</code> is refused. The question's own <code>add_response(date=...)</code> is the path that takes a <code>datetime.date</code> or a <code>datetime.datetime</code>." %}

<a id="questionnaire-selection"></a>

**`Selection` fields**:

| Name        | Type      | Required | Description                                                                                    |
|:------------|:----------|:---------|:-------------------------------------------------------------------------------------------------|
| `option_id` | _integer_ | `true`   | The [ResponseOption](/sdk/data-questionnaire/#responseoption) `dbid` to tick.                    |
| `comment`   | _string_  | `false`  | What this selection is qualified with.                                                           |
| `selected`  | _boolean_ | `false`  | Defaults to `true`. Set it to `false` to untick the option — one a payload says nothing about keeps the state it already had. |

**Recording responses with `questions` and `add_response()`**

Retrieve the list of questions via the `questions` property and record responses for each question using the question object's `add_response()` method. Each question type enforces its expected response format:

- **Text questions (TYPE_TEXT):** Accept a keyword argument `text` (a string).
- **Integer questions (TYPE_INTEGER):** Accept a keyword argument `integer` (a value convertible to an integer; a non-convertible value raises an error).
- **Radio questions (TYPE_RADIO):** Accept a keyword argument `option` (a `ResponseOption` instance); only one option may be selected.
- **Checkbox questions (TYPE_CHECKBOX):** Accept a keyword argument `option` (a `ResponseOption` instance) along with an optional boolean `selected` (defaulting to True) and an optional string `comment`. Multiple responses can be recorded.
- **Date questions (TYPE_DATE):** Accept a keyword argument `date` (a `datetime.date`, a `datetime.datetime` normalized to its date, or an ISO 8601 date string `YYYY-MM-DD`). The value is stored as a normalized `YYYY-MM-DD` string; a string carrying a time component, an unparseable string, or a wrong type raises an error.


**Command-specific parameters**:

| Name               | Type     | Required to commit | Description                                                                     |
|:-------------------|:---------|:---------|:--------------------------------------------------------------------------------|
| `questionnaire_id` | _string_ | `true`   | The id of the [Questionnaire](/sdk/data-questionnaire/#questionnaire) being answered by the patient. |
| `answers`          | _list of [Answer](#questionnaire-answer)_ | `false`  | The responses to record, one per question. Defaults to an empty list. |

**Example** — instantiating an empty questionnaire:

```python
from canvas_sdk.commands import QuestionnaireCommand

questionnaire = QuestionnaireCommand(
    note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
    questionnaire_id='c1a2b3d4-e5f6-4a7b-8c9d-0e1f2a3b4c5d'
)
```

#### Usage Example

Below is an example that answers a questionnaire with `answers`. Each `Answer` names a question by its `dbid` and gives the response in the form that question takes, so nothing branches on the question's type:

```python?partial=true
from canvas_sdk.commands.commands.questionnaire import Answer, QuestionnaireCommand, Selection
from canvas_sdk.effects import Effect
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.v1.data import Note, Questionnaire

class MyHandler(BaseHandler):

    def compute(self) -> list[Effect]:
      questionnaire = Questionnaire.objects.filter(name="Exercise").first()
      note = Note.objects.last()

      command = QuestionnaireCommand(
          note_uuid=str(note.id),
          questionnaire_id=str(questionnaire.id),
          answers=[
              # A text question.
              Answer(question_id=12, response="Thanks for all the fish"),
              # An integer question.
              Answer(question_id=13, response=42),
              # A radio question, answered with the id of one of its options.
              Answer(question_id=14, response=101),
              # A date question. Give the date as a string, not a datetime.date.
              Answer(question_id=15, response="2026-07-14"),
              # A checkbox question, answered with one Selection per option ticked.
              Answer(
                  question_id=16,
                  response=[
                      Selection(option_id=201),
                      Selection(option_id=202, comment="Don't panic"),
                  ],
              ),
          ],
      )

      # The responses are included when the command is originated.
      return [command.originate()]
```

An option id that the question does not offer, or a question id that is not in the questionnaire, raises a `ValueError` rather than recording something the questionnaire does not define.

Below is the same thing written the other way, retrieving the questions and adding responses to them based on their type:

```python
from canvas_sdk.commands.commands.questionnaire import QuestionnaireCommand
from canvas_sdk.commands.commands.questionnaire.question import ResponseOption
from canvas_sdk.effects import Effect
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.v1.data import Note, Questionnaire

class MyHandler(BaseHandler):

    def compute(self) -> list[Effect]:
      q = Questionnaire.objects.filter(name="Exercise").first()
      note = Note.objects.last()
      # Create a QuestionnaireCommand instance.
      command = QuestionnaireCommand(questionnaire_id=str(q.id))
      command.note_uuid = str(note.id)

      # Alternatively you can just retrieve an existing questionnaire command, and only return an `edit` effect.

      # Retrieve the list of questions.
      questions = command.questions

      # Record responses for each question.
      for question in questions:
          if question.type == ResponseOption.TYPE_TEXT:
              # For text questions, pass a 'text' keyword argument.
              question.add_response(text=f"Thanks for all the fish")
          elif question.type == ResponseOption.TYPE_INTEGER:
              # For integer questions, pass an 'integer' keyword argument.
              question.add_response(integer=42)
          elif question.type == ResponseOption.TYPE_RADIO:
              # For radio questions, pass an 'option' keyword argument (a ResponseOption instance).
              first_option = question.options[0]
              question.add_response(option=first_option)
          elif question.type == ResponseOption.TYPE_CHECKBOX:
              # For checkbox questions, add responses with option, selected flag, and optionally a comment.
              first_option = question.options[0]
              last_option = question.options[-1]
              question.add_response(option=first_option, selected=True, comment="Don't panic")
              question.add_response(option=last_option, selected=True)
          elif question.type == ResponseOption.TYPE_DATE:
              # For date questions, pass a 'date' keyword argument.
              question.add_response(date="2026-01-15")

      # The responses are included when the command is originated.
      return [command.originate()]
```

#### Explanation

- **Retrieving Questions:**
  The `questions` property returns a list of question objects created from the questionnaire's data.


- **Recording Responses:**
  Either set `answers` and let the command resolve each response against its question, or record them one at a time. Each question object provides an `add_response()` method that enforces the correct response format:
  - For **TextQuestion**, you must pass a `text` parameter.
  - For **IntegerQuestion**, you must pass an `integer` parameter.
  - For **RadioQuestion**, you must pass an `option` parameter (a `ResponseOption` instance) that corresponds to one of the allowed options.
  - For **CheckboxQuestion**, you must pass an `option` parameter along with an optional `selected` flag (defaulting to True) and an optional `comment`. Multiple responses can be recorded for checkbox questions.
  - **Note for Checkboxes:** Only the responses explicitly provided in the command payload will be updated in the UI. If a checkbox response is already selected and is not sent as unselected in the payload, its state remains unchanged.
  - For **DateQuestion**, you must pass a `date` parameter (a `datetime.date`, a `datetime.datetime`, or an ISO 8601 date string), stored as a normalized `YYYY-MM-DD` string.


 - **Creating and editing:** responses recorded with `answers` or `add_response()` are included when the command is originated, so `[command.originate()]` inserts the questionnaire already filled in, and `command.originate(commit=True)` also commits it. To change the responses of a questionnaire command that is already in the note, set them on a command with the same `command_uuid` and return its `edit()`.
 - **Changing the questionnaire:** `edit()` keeps the questionnaire the command already uses, along with its responses. A `questionnaire_id` set on the edited command is ignored, so set the questionnaire when you originate the command.

---

### ReasonForVisit

**Command-specific parameters**:

| Name         | Type                     | Required                  | Description                                                                                                                                                                                                                |
|:-------------|:-------------------------|:--------------------------|:---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `structured` | _boolean_                | `false`                   | Whether the RFV is structured or not. Defaults to False.                                                                                                                                                                   |
| `coding`     | _[Coding](#coding)_ or _UUID (str)_ | `true` if structured=True | The coding for the structured RFV. Either a full [Coding](#coding) object (with `code`, `system`, `display`) or a UUID string referencing a verified coding record. If a [Coding](#coding) is provided, it is validated against existing [ReasonForVisitSettingCoding](/sdk/data-reason-for-visit/#reasonforvisitsettingcoding) records |
| `comment`    | _string_                 | `false`                   | Additional commentary on the RFV.                                                                                                                                                                                          |

**Example**:

```python
from canvas_sdk.commands import ReasonForVisitCommand

structured_rfv = ReasonForVisitCommand(
  note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
  structured=True,
  coding={'code': '49727002', 'system': 'http://snomed.info/sct', 'display': 'Cough'},
  comment='also wants to discuss treatment options'
)

# Example with a UUID string referencing a Coding record
structured_rfv2 = ReasonForVisitCommand(
  note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
  structured=True,
  coding="e2b1e1e3-3f52-4a0a-bb3a-123456789abc",  # Must correspond to an existing coding record
  comment="Discuss treatment options"
)

unstructured_rfv = ReasonForVisitCommand(
  note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
  comment='also wants to discuss treatment options'
)
```

### Refer

**Command-specific parameters**:

| Name                  | Type                    | Required to delegate / sign | Description                                                                                  |
|:----------------------|:------------------------|:---------|:---------------------------------------------------------------------------------------------|
| `service_provider`    | _[ServiceProvider](#serviceprovider)_       | `true`   | The service provider associated with the referral command. Search with the [contacts endpoint](/sdk/utils/#searching-for-contacts-and-service-providers).                                   |
| `diagnosis_codes`     | _list[string]_          | `true`   | A list of relevant ICD-10 Diagnosis. Search with the [ICD-10 condition endpoint](/sdk/utils/#get-icdcondition--icd-10-conditions).                                                         |
| `clinical_question`   | _[ClinicalQuestion](#refer-clinicalquestion) enum_ | `true`   | The clinical question prompting the referral. Must be one of [`ReferCommand.ClinicalQuestion`](#refer-clinicalquestion) |
| `priority`            | _[Priority](#refer-priority) enum_         | `false`  | Priority of the imaging order. Must be one of [`ReferCommand.Priority`](#refer-priority).                       |
| `notes_to_specialist` | _string_                | `true`   | Notes or additional information directed to the specialist.                                  |
| `include_visit_note`  | _boolean_               | `false`  | Flag indicating whether the visit note should be included in the referral.                   |
| `comment`             | _string_                | `false`  | An optional comment providing further details about the referral.                            |
| `linked_items_urns`   | _list[string]_          | `false`  | List of URNs for items linked to the referral command. See [Linked item URNs](#linked-item-urns). |
| `assessment_id`       | _string_                | `false`  | The id (a UUID) of the [Assessment](/sdk/data-assessment/#assessment) that an Assess command in the same note records as its [anchor object](/sdk/data-command/#the-anchor-object). Any other id is rejected on `originate` and `edit`, including an id from another note, the Assessment a Diagnose command creates, and the Assessment of an Assess command entered in error. The link clears automatically if that Assessment is deleted or entered in error, or if [a move puts the two in different notes](/sdk/data-assessment/#commands-linked-to-an-assessment). Linking also adds the assessed condition's ICD-10 codes to `diagnosis_codes` unless they're already listed, with or without the dot (`M10.9` or `M109`). Clearing the link, or moving it to another [Assess](#assess), removes only the codes the link added. |

**Command-specific actions**:

| Action Name        | Available When       | Description                                                       |
|--------------------|----------------------|-------------------------------------------------------------------|
| `delegate_action`  | command is staged    | Delegates the order by creating a task.                           |
| `sign_action`      | command is staged    | Signs the order, transitioning it from staged to committed state. |
| `print_specialist` | command is committed | Prints the order using a specialist-focused template.             |
| `print_patient`    | command is committed | Prints the order using a patient-friendly template.               |
| `fax`              | command is committed | Transmits the order electronically via fax.                       |

**Enums and Types**:

<a id="refer-priority"></a>

**`Priority`**

| Priority  | Value       | Description                  |
|:----------|:------------|:-----------------------------|
| `ROUTINE` | `"Routine"` | A routine referral.          |
| `URGENT`  | `"Urgent"`  | An urgent referral.          |
| `STAT`    | `"STAT"`    | A STAT (immediate) referral. |

<a id="refer-clinicalquestion"></a>

**`ClinicalQuestion`**

| Clinical Question                    | Value                                      | Description                             |
|:-------------------------------------|:-------------------------------------------|:----------------------------------------|
| `COGNITIVE_ASSISTANCE`               | `"Cognitive Assistance (Advice/Guidance)"` | Cognitive assistance (advice/guidance). |
| `ASSISTANCE_WITH_ONGOING_MANAGEMENT` | `"Assistance with Ongoing Management"`     | Assistance with ongoing management.     |
| `SPECIALIZED_INTERVENTION`           | `"Specialized intervention"`               | Specialized intervention.               |
| `DIAGNOSTIC_UNCERTAINTY`             | `"Diagnostic Uncertainty"`                 | Diagnostic uncertainty.                 |


**Example**:

```python
from canvas_sdk.commands import ReferCommand
from canvas_sdk.commands.constants import ServiceProvider

refer_command = ReferCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    diagnosis_codes=["E119"],
    priority=ReferCommand.Priority.ROUTINE,
    clinical_question=ReferCommand.ClinicalQuestion.DIAGNOSTIC_UNCERTAINTY,
    comment="this is a comment",
    notes_to_specialist="This is a note to specialist",
    include_visit_note=True,
    service_provider=ServiceProvider(
      first_name="Clinic",
      last_name="Acupuncture",
      practice_name="Clinic Acupuncture",
      specialty="Acupuncture",
      business_address="Street Address",
      business_phone="1234569874",
      business_fax="1234569874"
 ),
)
```

---

### Reference

Embeds a diagnostic view in the note. A diagnostic view is a saved combination of lab tests and questionnaire codes configured on your instance; referencing one renders that patient's results for those codes as a timeseries inside the note, so a reviewer sees the trend without leaving the chart.

The command renders as a read-only table. There are no fields for a user to fill in, so the diagnostic view has to be chosen by whatever inserts the command — a user can only commit or delete it, and enter it in error once committed.

Unlike [ChartSectionReview](#chartsectionreview), it is not committed on origination: it stays staged until you pass `commit=True` to `originate()` or send a separate `commit()`.

Read the committed reference back with the [Reference](/sdk/data-reference/#reference) data model.

{% include alert.html type="warning" content="The rendered name and table are derived from the diagnostic view when the command is originated, and are not recalculated afterwards. Pointing an existing command at a different diagnostic view with <code>edit()</code> leaves the previous view's name and table on display. To change the view, delete the command and originate a new one." %}

**Command-specific parameters**:

| Name                  | Type                | Required to commit | Description                                                                                                                                   |
|:----------------------|:--------------------|:-------------------|:----------------------------------------------------------------------------------------------------------------------------------------------|
| `diagnostic_view_id`  | _UUID_ or _string_  | `true`             | The id of the [DiagnosticView](/sdk/data-diagnostic-view/#diagnosticview) to embed. It must match a diagnostic view on your instance. |

**Example**:

```python
from canvas_sdk.commands import ReferenceCommand
from canvas_sdk.v1.data import DiagnosticView

def compute():
    a1c_view = DiagnosticView.objects.filter(name="Hemoglobin A1c").first()
    if not a1c_view:
        return []

    reference = ReferenceCommand(
        note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
        diagnostic_view_id=a1c_view.id,
    )

    return [reference.originate(commit=True)]
```

---

### ReferralReview

**Command-specific parameters**:

| Name                     | Type                                     | Required to commit | Description                                                                                                    |
|--------------------------|:-----------------------------------------|:---------|:---------------------------------------------------------------------------------------------------------------|
| `report_ids`             | _list[string]_                           | `true`   | List of [ReferralReport](/sdk/data-referral/#referralreport) IDs to review. Must be reports on that patient's chart.                                                                         |
| `message_to_patient`     | _string_                                 | `false`  | Message to communicate findings to the patient (max length: 2048 characters).                                  |
| `communication_method`   | _[ReportReviewCommunicationMethod](#reportreviewcommunicationmethod) enum_   | `false`  | Method for patient communication. Must be one of [`ReportReviewCommunicationMethod`](#reportreviewcommunicationmethod).      |
| `linked_items_urns`      | _list[string]_                           | `false`  | List of URNs for items linked to the review. See [Linked item URNs](#linked-item-urns). |
| `comment`                | _string_                                 | `false`  | Internal comment about the review (max length: 2048 characters).                                               |

**Example**:

```python
from canvas_sdk.commands import ReferralReviewCommand
from canvas_sdk.commands.commands.review import ReportReviewCommunicationMethod
from canvas_sdk.v1.data import Patient, ReferralReport

patient = Patient.objects.get(id="patient-id")
# Get referral reports to review
referral_reports = ReferralReport.objects.filter(patient=patient, review__isnull=True, review_mode='RR')
report_ids = [str(report.id) for report in referral_reports]

referral_review = ReferralReviewCommand(
    note_uuid="a1b2c3d4-e5f6-4a5b-8c9d-0e1f2a3b4c5d",
    report_ids=report_ids,
    message_to_patient="Your referral has been reviewed and approved.",
    communication_method=ReportReviewCommunicationMethod.DELEGATED_CALL_CAN_LEAVE_MESSAGE,
    comment="Referral approved, patient notified."
)
```

---

### Refill

Renews a prescription for a medication the patient is already on, and can send it to a pharmacy. See [Recording a medication](#recording-a-medication) for how it compares to the other medication commands.

**Command-specific parameters**:

Check the [Prescribe](#prescribe) command for the parameters used in the Refill command. Refill renews a medication already on the patient's chart, so its `fdb_code` takes an [FDB code](/sdk/utils/#fdb_code) string, not a [Coding](#coding). Refill supports [`send()`](#send) under the same [electronic prescribing validations](#prescribe).

**Example**:

```python
from canvas_sdk.commands import RefillCommand, PrescribeCommand
from canvas_sdk.commands.constants import ClinicalQuantity

RefillCommand(
    fdb_code="216092",
    icd10_codes=["R51"],
    sig="Take one tablet daily after meals",
    days_supply=30,
    quantity_to_dispense=30,
    type_to_dispense=ClinicalQuantity(
        representative_ndc="12843016128",
        ncpdp_quantity_qualifier_code="C48542"
    ),
    refills=3,
    substitutions=PrescribeCommand.Substitutions.ALLOWED,
    pharmacy="pharmacy_ncpdp_id",
    prescriber_id="a7c2e9d1-3b4f-4a6c-8e0d-5f1a2b3c4d5e",
    supervising_provider_id="c3d4e5f6-7a8b-4c9d-0e1f-2a3b4c5d6e7f",
    note_to_pharmacist="Please verify patient's insurance before processing."
)
```

---

### RemoveAllergy

**Command-specific parameters**:

| Name         | Type     | Required to commit | Description                                      |
|--------------|----------|----------|--------------------------------------------------|
| `allergy_id` | _string_ | `true`   | The id of the [AllergyIntolerance](/sdk/data-allergy-intolerance/#allergyintolerance) to remove. Must be an allergy already recorded on that patient's chart.        |
| `narrative`  | _string_ | `false`  | Additional context or narrative for the removal (max length: 512 characters). |

Committing this command takes the allergy off the patient's chart. Each removal is recorded as a [RemoveAllergyEvent](/sdk/data-remove-allergy-event/#removeallergyevent). The commit checks `allergy_id` again. If the allergy was removed in another note or entered in error after it was picked, the commit fails. The error is `Select one of this patient's active allergies to remove.`, and the command stays uncommitted.

Entering this command in error puts the allergy back on the patient's chart, unless another committed Remove Allergy of the same allergy still stands.

**Example**:

```python
from canvas_sdk.commands import RemoveAllergyCommand

RemoveAllergyCommand(
    allergy_id="e5f6a7b8-9c0d-4e1f-a2b3-c4d5e6f7a8b9",
    narrative="Allergy no longer applies after reassessment."
)
```

---

### Remove Past Medical History

**Command-specific parameters**:

| Name           | Type     | Required to commit | Description                                      |
|----------------|----------|----------|--------------------------------------------------|
| `condition_id` | _string_ | `true`   | The id of the [Condition](/sdk/data-condition/#condition) being removed from the patient's past medical history. Must be a committed, resolved, non-surgical condition already recorded on that patient's chart, with no committed assessment against it. An assessment that was entered in error, or is not committed yet, does not block removal. |
| `rationale`    | _string_ | `false`  | Additional context or narrative for the removal (max length: 512 characters). |

Committing this command enters the target condition in error, removing it from the patient's conditions list. The Past Medical History command that originally recorded the entry stays committed and visible in the note. Entering this command in error reverses the removal, returning the entry to the patient's chart. Each removal is recorded as a [RemovePastMedicalHistoryEvent](/sdk/data-remove-past-medical-history-event/), which you can query from the data module.

{% include alert.html type="info" content="An entry with a committed assessment cannot be removed, because the assessment would be left describing nothing. The in-note picker leaves these entries out, and a plugin that names one gets a validation error: <code>Condition {id} has assessments recorded against it, so this command cannot remove it</code>. The rule also applies at commit, so an assessment committed after the removal was originated still blocks the commit." %}

**Example**:

```python
from canvas_sdk.commands import RemovePastMedicalHistoryCommand
from canvas_sdk.v1.data import Condition

patient_id = "1eed3ea2a8d546a1b681a2a45de1d790"

# Leave out entries with a committed assessment, which this command refuses.
past_medical_history_entry = (
    Condition.objects.for_patient(patient_id)
    .committed()
    .filter(clinical_status="resolved", surgical=False)
    .exclude(assessments__committer__isnull=False, assessments__entered_in_error__isnull=True)
    .first()
)

RemovePastMedicalHistoryCommand(
    condition_id=past_medical_history_entry.id,
    rationale="Imported in error from the HIE feed.",
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
)
```

---

### Resolve Condition

Closes an active condition that is no longer relevant to track. See [Updating or removing a condition](#updating-or-removing-a-condition) for how it compares to the other condition commands.

**Command-specific parameters**:

| Name                     | Type      | Required to commit | Description                                                                |
|--------------------------|-----------|----------|----------------------------------------------------------------------------|
| `condition_id`           | _string_  | `true`   | The id of the [Condition](/sdk/data-condition/#condition) being resolved. Must be an **active** condition on that patient's chart — committed, not entered in error, and not already resolved. |
| `show_in_condition_list` | _boolean_ | `false`  | Determines whether the condition remains visible in patient chart summary. |
| `rationale`              | _string_  | `false`  | Additional context.                                                        |

```python
from canvas_sdk.commands.commands.resolve_condition import ResolveConditionCommand
from canvas_sdk.v1.data import Condition

patient_id = "1eed3ea2a8d546a1b681a2a45de1d790"

patient_condition = Condition.objects.for_patient(patient_id).committed().active().first()

ResolveConditionCommand(
   condition_id=patient_condition.id,
   show_in_condition_list=True,
   rationale="Additional notes.",
   note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
)
```

---

### Review of Systems

**Command-specific parameters**:

| Name               | Type     | Required to commit | Description                                                                     |
|:-------------------|:---------|:---------|:--------------------------------------------------------------------------------|
| `questionnaire_id` | _string_ | `true`   | The id of the [Questionnaire](/sdk/data-questionnaire/#questionnaire) being answered by the patient. The questionnaire's use case in charting must be **Review of Systems**, and it must be set to originate in charting. |
| `answers`          | _list of [Answer](#questionnaire-answer)_ | `false`  | The responses to record, one per question. Defaults to an empty list. |


#### Toggle Questions Feature

The ReviewOfSystemsCommand supports the same question-toggling functionality as the PhysicalExamCommand, allowing practitioners to enable or disable specific system-review questions based on patient relevance. The available methods (`is_question_enabled`, `set_question_enabled`) and the `question_toggles` property are documented once under the [PhysicalExam Toggle Questions Feature](#toggle-questions) — they behave identically here.

**Example**:

```python
from canvas_sdk.commands import ReviewOfSystemsCommand

# Create a new review of systems
ros = ReviewOfSystemsCommand(
  note_uuid='8a18931a-acd9-474b-9070-ccd6fd472313',
  questionnaire_id='ed92577b-a023-4370-bc85-2b57e8afc4d8',
)

questions = ros.questions  # Retrieve the list of questions
# Returns: [
#               Question(
#                       self.name='question-14',
#                       self.label='Recurrent fever or chills',
#                       self.type='TXT',
#                       self.options=[]],
#                       self.response=None
#               ),
#               Question(
#                       self.name='question-25',
#                       self.label='Other',
#                       self.type='TXT', self.options=[],
#                       self.response=None
#               )

# Check if a question is enabled
if ros.is_question_enabled("14"):
  print("Recurrent fever or chills question is enabled.")

# Disable irrelevant questions
ros.set_question_enabled("25", False)

# Get all toggle states
states = ros.question_toggles
# Returns: {"14": True, "25": False, "26": True, ...}, where keys are question IDs and values are enabled states.

# Working with existing ros - toggle states are preserved
existing_ros = ReviewOfSystemsCommand(command_uuid='d4e5f6a7-8b9c-4d0e-1f2a-3b4c5d6e7f80')
# All previously set toggle states are automatically loaded
```

**Note:** The ReviewOfSystemsCommand is a subclass of the QuestionnaireCommand, so it supports all the questionnaire features. That includes recording responses either with the `answers` parameter or with the `questions` property and `add_response()` — see [Recording responses](#questionnaire).

---


### StopMedication

Records that a patient is stopping a medication, along with the reason. See [Recording a medication](#recording-a-medication) for how it compares to the other medication commands.

**Command-specific parameters**:

| Name            | Type     | Required to commit | Description                                                        |
|:----------------|:---------|:---------|:-------------------------------------------------------------------|
| `medication_id` | _string_ | `true`   | The id of the [Medication](/sdk/data-medication/#medication) being stopped. Must be a medication already recorded on that patient's chart. |
| `rationale`     | _string_ | `false`  | The reason for stopping the medication (max length: 1024 characters). |
| `assessment_id` | _string_ | `false`  | The id (a UUID) of the [Assessment](/sdk/data-assessment/#assessment) that an Assess command in the same note records as its [anchor object](/sdk/data-command/#the-anchor-object). Any other id is rejected on `originate` and `edit`, including an id from another note, the Assessment a Diagnose command creates, and the Assessment of an Assess command entered in error. The link clears automatically if that Assessment is deleted or entered in error, or if [a move puts the two in different notes](/sdk/data-assessment/#commands-linked-to-an-assessment). |

**Example**:

```python
from canvas_sdk.commands import StopMedicationCommand

stop_medication = StopMedicationCommand(
    note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
    medication_id='f0a1b2c3-d4e5-4f6a-8b9c-0d1e2f3a4b5c',
    rationale='In remission'
)
```

---

### StructuredAssessment

**Command-specific parameters**:

| Name               | Type     | Required to commit | Description                                                                     |
|:-------------------|:---------|:---------|:--------------------------------------------------------------------------------|
| `questionnaire_id` | _string_ | `true`   | The id of the [Questionnaire](/sdk/data-questionnaire/#questionnaire) being answered by the patient. The questionnaire's use case in charting must be **Structured Assessment**, and it must be set to originate in charting. |
| `answers`          | _list of [Answer](#questionnaire-answer)_ | `false`  | The responses to record, one per question. Defaults to an empty list. |
| `assessment_id`    | _string_ | `false`  | The id (a UUID) of an [Assessment](/sdk/data-assessment/#assessment) made in the same note as this command. A cross-note reference or an unknown id is rejected on `originate` and `edit`. The link clears automatically if that Assessment is deleted or entered in error, or if [a move puts the two in different notes](/sdk/data-assessment/#commands-linked-to-an-assessment). The command stays in the note's Assessment section. A Structured Assessment that a user adds from the note starts with no questionnaire picked, and you can still set `assessment_id` on it with `edit()`, for example in a `STRUCTURED_ASSESSMENT_COMMAND__POST_ORIGINATE` handler. When the questionnaire carries responses forward, the link given at `originate` is kept, and a link from an earlier note isn't carried into the new command. |

**Validation**:

For each ICD-10 code in the responses, committing the command assesses the patient's active condition already charted with that code, or records a new condition when there is none. Codes match regardless of dots and case, so a response coded `J449` assesses a charted `J44.9` condition.

Before it records anything, the commit checks these ICD-10 codes against the note's date of service, as an [Assess](#assess) commit does:

- A response code retired before the date of service fails with `This ICD-10 code was valid through <MM/DD/YYYY>. Use the code that replaced it instead.`, even when the patient has a charted condition with that code. Answer with the replacement code.
- A charted condition the commit reuses fails when one of its other codes was retired before the date of service, with `This condition's ICD-10 code was valid through <MM/DD/YYYY>. Use Change Diagnosis to recode it before assessing it.`

**Note:** The StructuredAssessmentCommand is a subclass of the QuestionnaireCommand, so it supports all the questionnaire features. That includes recording responses either with the `answers` parameter or with the `questions` property and `add_response()` — see [Recording responses](#questionnaire).

**Example**:

```python
from canvas_sdk.commands import StructuredAssessmentCommand

questionnaire = StructuredAssessmentCommand(
    note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
    questionnaire_id='c1a2b3d4-e5f6-4a7b-8c9d-0e1f2a3b4c5d'
)
```

---

### Task

**Command-specific parameters**:

| Name                | Type           | Required to commit | Description                                         |
|---------------------|----------------|----------|-----------------------------------------------------|
| `title`             | _string_       | `true`   | The title or summary of the task.                   |
| `assign_to`         | _[TaskAssigner](#taskassigner)_ | `true`   | Specifies the assignee (role, team, or individual). |
| `due_date`          | _date_         | `false`  | Due date for completing the task.                   |
| `priority`          | _[TaskPriority](#taskpriority) enum_ | `false` | Priority of the task. Must be one of [`TaskPriority`](#taskpriority). |
| `comment`           | _string_       | `false`  | Additional comments or notes about the task.        |
| `labels`            | _list[string]_ | `false`  | Labels to apply to the task. Each value is matched (case-insensitive) against an existing [TaskLabel](/sdk/data-task/#tasklabel) by name; values that don't match an existing label are ignored. |
| `linked_items_urns` | _list[string]_ | `false`  | URNs for items linked to the task. See [Linked item URNs](#linked-item-urns). |
| `assessment_id`     | _string_       | `false`  | The id (a UUID) of the [Assessment](/sdk/data-assessment/#assessment) that an Assess command in the same note records as its [anchor object](/sdk/data-command/#the-anchor-object). Any other id is rejected on `originate` and `edit`, including an id from another note, the Assessment a Diagnose command creates, and the Assessment of an Assess command entered in error. The link clears automatically if that Assessment is deleted or entered in error, or if [a move puts the two in different notes](/sdk/data-assessment/#commands-linked-to-an-assessment). |

**Enums and Types**:

<a id="taskpriority"></a>
**`TaskPriority`**

| Priority  | Description                                                                                |
|-----------|--------------------------------------------------------------------------------------------|
| `STAT`    | The request should be actioned immediately — highest possible priority. E.g. an emergency. |
| `URGENT`  | The request should be actioned promptly — higher priority than routine.                    |
| `ROUTINE` | The request has normal priority.                                                           |

<a id="taskassigner"></a>
**TaskAssigner Type**:

| Key  | Type           | Required | Description                                |
|------|----------------|----------|--------------------------------------------|
| `to` | _[AssigneeType](#assigneetype)_ | `true`   | Type of assignee (e.g., role, team, etc.). |
| `id` | _integer_      | `false`  | The `dbid` of the assignee, in the table selected by `to`: a [CareTeamRole](/sdk/data-care-team/#careteamrole) when `to` is `ROLE`, a [Team](/sdk/data-team/#team) when `to` is `TEAM`, or a [Staff](/sdk/data-staff/#staff) when `to` is `STAFF`. Omit when `to` is `UNASSIGNED`. |

<a id="assigneetype"></a>

| AssigneeType | Value          | Description                               |
|--------------|----------------|-------------------------------------------|
| `ROLE`       | `"role"`       | Task assigned to a specific [CareTeamRole](/sdk/data-care-team/#careteamrole) (`id` is the role's `dbid`). |
| `TEAM`       | `"team"`       | Task assigned to a specific [Team](/sdk/data-team/#team) (`id` is the team's `dbid`).         |
| `UNASSIGNED` | `"unassigned"` | Task is unassigned.                       |
| `STAFF`      | `"staff"`      | Task assigned to a specific [Staff](/sdk/data-staff/#staff) member (`id` is the staff member's `dbid`). |


**Example**:

```python
import base64
from datetime import date

from canvas_sdk.commands import TaskCommand
from canvas_sdk.commands.commands.task import AssigneeType, TaskAssigner
from canvas_sdk.v1.data import ContentType, Note
from canvas_sdk.v1.data.task import TaskPriority

# Link the visit note to the task. See "Linked item URNs" above.
note = Note.objects.get(id="d2194110-5c9a-4842-8733-ef09ea5ead11")
content_type = ContentType.objects.get(app_label="api", model="note")
note_urn = base64.b64encode(
    f"{content_type.model}:{content_type.dbid}:{note.dbid}".encode("ascii")
).decode("ascii")

TaskCommand(
    title="Follow-up appointment scheduling",
    assign_to=TaskAssigner(to=AssigneeType.STAFF, id=123),
    due_date=date(2024, 12, 15),
    priority=TaskPriority.URGENT,
    comment="Ensure the patient schedules a follow-up within 30 days.",
    labels=["Urgent"],
    linked_items_urns=[note_urn],
)
```


---

### UncategorizedDocumentReview

**Command-specific parameters**:

| Name                     | Type                                     | Required to commit | Description                                                                                                    |
|--------------------------|:-----------------------------------------|:---------|:---------------------------------------------------------------------------------------------------------------|
| `report_ids`             | _list[string]_                           | `true`   | List of [UncategorizedClinicalDocument](/sdk/data-uncategorized-clinical-document/#uncategorizedclinicaldocument) ids to review. Must be documents already on that patient's chart.                                                                  |
| `message_to_patient`     | _string_                                 | `false`  | Message to communicate findings to the patient (max length: 2048 characters).                                  |
| `communication_method`   | _[ReportReviewCommunicationMethod](#reportreviewcommunicationmethod) enum_   | `false`  | Method for patient communication. Must be one of [`ReportReviewCommunicationMethod`](#reportreviewcommunicationmethod).                            |
| `linked_items_urns`      | _list[string]_                           | `false`  | List of URNs for items linked to the review. See [Linked item URNs](#linked-item-urns). |
| `comment`                | _string_                                 | `false`  | Internal comment about the review (max length: 2048 characters).                                               |

**Example**:

```python
from canvas_sdk.commands import UncategorizedDocumentReviewCommand
from canvas_sdk.v1.data import UncategorizedClinicalDocument, Patient
from canvas_sdk.commands.commands.review import ReportReviewCommunicationMethod

patient = Patient.objects.last()
# Get uncategorized documents to review
uncategorized_documents = UncategorizedClinicalDocument.objects.filter(patient=patient, review__isnull=True, review_mode='RR')
report_ids = [str(doc.id) for doc in uncategorized_documents]

uncategorized_review = UncategorizedDocumentReviewCommand(
    note_uuid="a1b2c3d4-e5f6-4a5b-8c9d-0e1f2a3b4c5d",
    report_ids=report_ids,
    message_to_patient="Your document has been reviewed.",
    communication_method=ReportReviewCommunicationMethod.DELEGATED_CALL_CAN_LEAVE_MESSAGE,
    comment="Document reviewed, no further action needed."
)
```

---

### UpdateDiagnosis

Replaces an existing diagnosis with a different code. Committing the command resolves the original condition with the rationale "Change of diagnosis". What happens to the new code depends on whether the patient already has it charted:

- If the patient has no charted condition with `new_condition_code`, committing records a new condition that carries the original's history. The new condition takes the original's categories, so an encounter diagnosis stays an encounter diagnosis and a health concern stays a health concern.
- If the patient already has a charted condition with that code, committing assesses that condition instead of recording a duplicate, the way [Assess](#assess) with `icd10_code` does. This works the same for a plugin's `UpdateDiagnosisCommand` and for a clinician's Change Diagnosis in the note. Codes match regardless of dots and case, and an active condition is preferred over a resolved one. The `background` and `narrative` go on the new assessment, and a resolved condition becomes active again.

When the new code is one the patient already has, the command can also set the fields of an Assess:

- `approximate_date_of_onset`
- `show_in_problem_list`
- `category_domain`
- `status`

Committing applies them to the charted condition as an [Assess](#assess) commit does:

- If you leave `approximate_date_of_onset`, `show_in_problem_list`, or `category_domain` unset, the charted condition keeps its onset date, problem list status, or domain. Passing `None` for `show_in_problem_list` or `category_domain` also keeps the charted value.
- Committing with `show_in_problem_list=False` removes the domain, as on Assess. [`CategoryDomain`](#categorydomain) has no empty value, so a plugin can set a domain but can't remove one while the condition stays on the problem list.
- If you leave `status` unset, the assessment has no status.
- `category_domain` can't be combined with `show_in_problem_list=False`. The SDK raises a validation error when the effect is built only if both are set on the same command object. It doesn't see the values an earlier originate or edit stored. An edit that sends only `category_domain` to a command whose stored `show_in_problem_list` is `False` raises no error. Committing that command is refused: it stays staged, and nothing is written to the chart.

Send the four fields only when `new_condition_code` is already on the chart, since the card shows them only for a charted condition. If any of them comes with a code that isn't on the chart, the SDK raises a validation error when the effect is built. Your handler gets the error, and nothing is sent. The SDK looks for the code the way Canvas does when it picks the condition. It searches the patient's committed conditions that aren't entered in error, deleted, or surgical, and ignores dots, spaces, and case. An edit that sends only the fields is checked against the code the command already holds.

The SDK skips this check when it can't tell yet whose chart the command writes to. That happens when an earlier effect in the same handler creates the note. Canvas still refuses the effect, but only after the handler returns, so the handler sees no error:

- A refused originate adds no command to the note. To confirm an originate worked, check the note for the command.
- A refused edit leaves the command's fields unchanged.
- The refusal appears only in Canvas's server logs, as for any refused effect.

So when the handler creates the note, confirm that `new_condition_code` is on the patient's chart before you send the four fields. For example, check the patient's [Condition](/sdk/data-condition/#condition) records for a committed condition with that code.

Some edits change `new_condition_code` from a charted code to one that isn't on the chart and send none of the four fields. Such an edit clears any fields the command held. The new condition takes the original's categories.

Clinicians set the same fields on the Change Diagnosis card. The card shows them when the new diagnosis is a condition already on the chart. That holds whether a clinician picks the condition or a plugin's command names its code. When a clinician picks the condition, the onset date, the box, and the domain are filled in from it. Committing assesses that condition, even if another condition on the chart has the same code. Plugins can read what was entered in the command's data as `approximate_date_of_onset`, `status`, `show_in_problem_list`, and `category_domain`.

**Finding the condition and assessment a commit landed on**

After the command is committed, read [`assessed_condition`](/sdk/data-command/#update-diagnosis-results) and [`assessment`](/sdk/data-command/#update-diagnosis-results) on its [Command](/sdk/data-command/#command) record. They work on either path:

- `assessed_condition` is the [Condition](/sdk/data-condition/#condition) the commit assessed: the charted condition when the new code was already on the chart, or the new condition the commit recorded.
- `assessment` is the [Assessment](/sdk/data-assessment/#assessment) the commit recorded on that condition, which holds the `background`, `narrative`, and `status`.

Both stay available after the command is entered in error, and the assessment then has `entered_in_error` set. When the commit assesses a charted condition, the command records no condition of its own, so its [`anchor_object`](/sdk/data-command/#the-anchor-object) raises `Condition.DoesNotExist`. Read `assessed_condition` instead.

```python
from canvas_sdk.effects import Effect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.v1.data import Command


class ChangedDiagnosisHandler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.UPDATE_DIAGNOSIS_COMMAND__POST_COMMIT)

    def compute(self) -> list[Effect]:
        command = Command.objects.get(id=self.target)
        # The charted condition if the new code was already on the chart, else the new one.
        condition = command.assessed_condition
        assessment = command.assessment
        return []
```

Entering the command in error makes the original condition active again, unless it was resolved again after the change. If the command assessed a charted condition, entering it in error also withdraws that assessment and puts that condition back as it was:

- The commit's onset date and categories are undone.
- A condition the commit made active is resolved again.
- If another assessment has been committed against the condition since, its onset date, categories, and status stay as they are. Any of them changed another way since the commit also stays.

[Updating or removing a condition](#updating-or-removing-a-condition) compares UpdateDiagnosis with the other condition commands.

**Command-specific parameters**:

| Name                 | Type     | Required to commit | Description                                                       |
|----------------------|----------|----------|-------------------------------------------------------------------|
| `condition_code`     | _string_ | `true`   | The ICD-10 code of the existing diagnosis to update. Must match an active [Condition](/sdk/data-condition/#condition) on that patient's chart, including encounter diagnoses recorded with Assess's `show_in_problem_list=False`. Codes match regardless of dots and case, so `E11.9`, `e11.9`, and `E119` name the same condition. |
| `new_condition_code` | _string_ | `true`   | The new ICD-10 code to replace the existing diagnosis, looked up via [`GET /icd/condition/`](/sdk/utils/#get-icdcondition--icd-10-conditions).  |
| `approximate_date_of_onset` | _[ApproximateDate](#approximatedate)_ | `false` | The approximate date the condition began. Send only when `new_condition_code` is already on the chart. If you leave it unset, the charted condition's onset date doesn't change. |
| `show_in_problem_list` | _boolean_ | `false` | Whether the charted condition goes on the problem list (`True`) or becomes an encounter diagnosis for this visit only (`False`), as on [Assess](#assess). Send only when `new_condition_code` is already on the chart. If you leave it unset or pass `None`, the charted condition's problem list status doesn't change. |
| `category_domain` | _[CategoryDomain](#categorydomain)_ | `false` | The domain of the problem list item. Send only when `new_condition_code` is already on the chart. Can't be combined with `show_in_problem_list=False`. If you leave it unset or pass `None`, the charted condition keeps its domain, unless `show_in_problem_list` is `False`, which removes it. |
| `status` | _Status enum_ | `false` | The current status of the condition. Must be one of [`UpdateDiagnosisCommand.Status`](#assess-status), which is the same enum as `AssessCommand.Status`. Send only when `new_condition_code` is already on the chart. |
| `background`         | _string_ | `false`  | Background information or notes related to the updated diagnosis (max length: 2048 characters). |
| `narrative`          | _string_ | `false`  | A narrative or explanation about the update (max length: 2048 characters). |

---

**Example**

```python
from canvas_sdk.commands import UpdateDiagnosisCommand

UpdateDiagnosisCommand(
    condition_code="E119",
    new_condition_code="E109",
    background="Patient previously diagnosed with diabetes type 2; now updated to diabetes type 1.",
    narrative="Updating condition based on recent clinical findings."
)
```

Change to a code the patient already has, and set the Assess fields on that condition:

```python
from canvas_sdk.commands import UpdateDiagnosisCommand
from canvas_sdk.commands.constants import CategoryDomain

UpdateDiagnosisCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    condition_code="Z5986",
    new_condition_code="Z5900",
    approximate_date_of_onset="09/2026",
    show_in_problem_list=True,
    category_domain=CategoryDomain.SDOH,
    status=UpdateDiagnosisCommand.Status.STABLE,
    narrative="Patient is now without stable housing."
)
```

---

### UpdateGoal

**Command-specific parameters**:

| Name                 | Type                     | Required to commit | Description                                               |
|:---------------------|:-------------------------|:---------|:----------------------------------------------------------|
| `goal_id`            | _string_                 | `true`   | The `id` of the [Goal](/sdk/data-goal/#goal) being updated. Must be a goal on that patient's chart.        |
| `due_date`           | _datetime_               | `false`  | The date the goal is due.                                 |
| `achievement_status` | _[AchievementStatus](#updategoal-achievementstatus) enum_ | `false`  | The current achievement status of the goal.               |
| `priority`           | _[Priority](#updategoal-priority) enum_          | `false`  | The priority of the goal.                                 |
| `progress`           | _string_                 | `false`  | A narrative about the patient's progress toward the goal. |
| `assessment_id`      | _string_                 | `false`  | The id (a UUID) of the [Assessment](/sdk/data-assessment/#assessment) that an Assess command in the same note records as its [anchor object](/sdk/data-command/#the-anchor-object). Any other id is rejected on `originate` and `edit`, including an id from another note, the Assessment a Diagnose command creates, and the Assessment of an Assess command entered in error. The link clears automatically if that Assessment is deleted or entered in error, or if [a move puts the two in different notes](/sdk/data-assessment/#commands-linked-to-an-assessment). |

<a id="updategoal-achievementstatus"></a>

| `AchievementStatus` | Value              | Description                                |
|:--------------------|:-------------------|:-------------------------------------------|
| `IN_PROGRESS`       | `"in-progress"`    | The goal is being pursued.                 |
| `IMPROVING`         | `"improving"`      | Progress toward the goal is improving.     |
| `WORSENING`         | `"worsening"`      | Progress toward the goal is worsening.     |
| `NO_CHANGE`         | `"no-change"`      | No change in progress toward the goal.     |
| `ACHIEVED`          | `"achieved"`       | The goal has been achieved.                |
| `SUSTAINING`        | `"sustaining"`     | The achieved goal is being sustained.      |
| `NOT_ACHIEVED`      | `"not-achieved"`   | The goal was not achieved.                 |
| `NO_PROGRESS`       | `"no-progress"`    | No progress has been made toward the goal. |
| `NOT_ATTAINABLE`    | `"not-attainable"` | The goal is not attainable.                |

<a id="updategoal-priority"></a>

| `Priority` | Value               | Description      |
|:-----------|:--------------------|:-----------------|
| `HIGH`     | `"high-priority"`   | High priority.   |
| `MEDIUM`   | `"medium-priority"` | Medium priority. |
| `LOW`      | `"low-priority"`    | Low priority.    |

**Example**:

```python
from canvas_sdk.commands import UpdateGoalCommand, GoalCommand
from datetime import datetime

update_goal = UpdateGoalCommand(
    note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
    goal_id='b7c8d9e0-1a2b-4c3d-5e6f-7a8b9c0d1e2f',
    due_date=datetime(2025, 3, 31),
    achievement_status=GoalCommand.AchievementStatus.WORSENING,
    priority=GoalCommand.Priority.MEDIUM,
    progress='patient has slowed down progress and requesting to move due date out'
)
```

---

### VisualExamFinding

Records a titled image of a clinical observation, with a narrative, on a note. The Visual Exam Finding command must be enabled on the instance to attach an image.

**Command-specific parameters**:

| Name               | Type     | Description |
|:-------------------|:---------|:------------|
| `title`            | _string_ | The title of the finding. Up to 255 characters. |
| `narrative`        | _string_ | A description of the observation. |
| `image_upload_key` | _string_ | The upload key of a PNG or JPEG image, from a SimpleAPI route declared with `file_uploads="stored"`. See [Storing uploaded files](/sdk/handlers-simple-api-http/#storing-uploaded-files). Canvas copies the file to the finding and then deletes the upload, so each key works only once. A key of `None` attaches no image. Not allowed in a recommendation, such as one on a protocol card. |

The command supports `originate`, `edit`, `delete`, `commit`, and `enter_in_error`. To read findings, see [VisualExamFinding](/sdk/data-visual-exam-finding/).

**Example**:

```python
from canvas_sdk.commands import VisualExamFindingCommand

finding = VisualExamFindingCommand(
    note_uuid='8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47',
    title='Rash',
    narrative='Erythematous rash on the left forearm',
    image_upload_key='acme/plugin-uploads/my_plugin/20261014T120000Z-abc-rash.jpg',
)
effect = finding.originate()
```

In a SimpleAPI handler, set `image_upload_key` to the `key` of the uploaded `StoredFilePart` rather than a literal string.

**Example with an uploaded photo**:

This SimpleAPI route adds a Visual Exam Finding to a note from a `multipart/form-data` request that carries the note's id, a title, a narrative, and the photo. The route uses the [API key mixin](/sdk/handlers-simple-api-http/#api-key-1), so declare the `simpleapi-api-key` secret in your manifest and set it on your instance:

```python
from http import HTTPStatus

from canvas_sdk.commands import VisualExamFindingCommand
from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import APIKeyAuthMixin, SimpleAPI, api


class VisualExamFindingAPI(APIKeyAuthMixin, SimpleAPI):
    @api.post("/visual-exam-finding", file_uploads="stored")
    def visual_exam_finding(self) -> list[Response | Effect]:
        form = self.request.form_data()
        image = form["image"]
        if image.error:
            return [JSONResponse({"error": "upload failed"}, status_code=HTTPStatus.BAD_GATEWAY)]

        finding = VisualExamFindingCommand(
            note_uuid=form["note_id"].value,
            title=form["title"].value,
            narrative=form["narrative"].value,
            image_upload_key=image.key,
        )
        return [finding.originate(), JSONResponse({}, status_code=HTTPStatus.ACCEPTED)]
```

Call the route with a `multipart/form-data` POST, sending the photo as a file and the API key in the `Authorization` header:

```shell
curl --request POST \
     --url 'https://<instance-name>.canvasmedical.com/plugin-io/api/<plugin-name>/visual-exam-finding' \
     --header 'Authorization: <api-key>' \
     --form 'note_id=8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47' \
     --form 'title=Rash' \
     --form 'narrative=Erythematous rash on the left forearm' \
     --form 'image=@rash.jpg;type=image/jpeg'
```

The same request from a Python script, uploading a photo saved on disk, using the [`requests`](https://requests.readthedocs.io/) library:

```python
from pathlib import Path

import requests

url = "https://<instance-name>.canvasmedical.com/plugin-io/api/<plugin-name>/visual-exam-finding"
image_path = Path("rash.jpg")

with image_path.open("rb") as image:
    response = requests.post(
        url,
        headers={"Authorization": "<api-key>"},
        data={
            "note_id": "8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
            "title": "Rash",
            "narrative": "Erythematous rash on the left forearm",
        },
        files={"image": (image_path.name, image, "image/jpeg")},
        timeout=30,
    )

print(response.status_code)
```

---

### Vitals

**Command-specific parameters**:

| Name                               | Type      | Required to commit | Description                                      |
|------------------------------------|-----------|----------|--------------------------------------------------|
| `height`                           | _integer_ | `false`  | Height in inches.                                |
| `weight_lbs`                       | _integer_ | `false`  | Weight in pounds.                                |
| `weight_oz`                        | _integer_ | `false`  | Weight in ounces.                                |
| `waist_circumference`              | _integer_ | `false`  | Waist circumference in inches.                   |
| `body_temperature`                 | _float_   | `false`  | Body temperature in Fahrenheit.                  |
| `body_temperature_site`            | _[BodyTemperatureSite](#bodytemperaturesite)_    | `false`  | Site of body temperature measurement.            |
| `blood_pressure_systole`           | _integer_ | `false`  | Systolic blood pressure.                         |
| `blood_pressure_diastole`          | _integer_ | `false`  | Diastolic blood pressure.                        |
| `blood_pressure_position_and_site` | _[BloodPressureSite](#bloodpressuresite)_    | `false`  | Position and site of blood pressure measurement. |
| `pulse`                            | _integer_ | `false`  | Pulse rate in beats per minute.                  |
| `pulse_rhythm`                     | _[PulseRhythm](#pulserhythm)_    | `false`  | Rhythm of the pulse.                             |
| `respiration_rate`                 | _integer_ | `false`  | Respiration rate in breaths per minute.          |
| `oxygen_saturation`                | _integer_ | `false`  | Oxygen saturation in percentage.                 |
| `supplemental_oxygen`              | _[SupplementalOxygen](#supplementaloxygen)_    | `false`  | Type of supplemental oxygen the patient is receiving. |
| `note`                             | _string_  | `false`  | Additional notes (max length: 150 characters).   |

<!-- source: discussion #709 -->
<!-- REVIEW: clinical-accuracy sign-off required -->
For an example of how weight (`weight_lbs` / `weight_oz`) and other vitals values are stored and read back via the SDK, see the [vitals visualizer](https://github.com/canvas-medical/canvas-plugins/tree/main/example-plugins/vitals_visualizer_plugin) example plugin, which retrieves a patient's weight and displays it in a side modal.

**Enums and Types**:

<a id="bodytemperaturesite"></a>

| BodyTemperatureSite | Value | Description                          |
|---------------------|-------|--------------------------------------|
| `AXILLARY`          | `0`   | Measurement taken from the armpit.   |
| `ORAL`              | `1`   | Measurement taken from the mouth.    |
| `RECTAL`            | `2`   | Measurement taken from the rectum.   |
| `TEMPORAL`          | `3`   | Measurement taken from the forehead. |
| `TYMPANIC`          | `4`   | Measurement taken from the ear.      |


<a id="bloodpressuresite"></a>

| BloodPressureSite      | Value | Description                         |
|------------------------|-------|-------------------------------------|
| `SITTING_RIGHT_UPPER`  | `0`   | Sitting position, right upper arm.  |
| `SITTING_LEFT_UPPER`   | `1`   | Sitting position, left upper arm.   |
| `STANDING_RIGHT_UPPER` | `4`   | Standing position, right upper arm. |
| `SUPINE_LEFT_LOWER`    | `11`  | Supine position, left lower arm.    |


<a id="pulserhythm"></a>

| PulseRhythm             | Value | Description                  |
|-------------------------|-------|------------------------------|
| `REGULAR`               | `0`   | Regular rhythm.              |
| `IRREGULARLY_IRREGULAR` | `1`   | Completely irregular rhythm. |
| `REGULARLY_IRREGULAR`   | `2`   | Regularly irregular rhythm.  |


<a id="supplementaloxygen"></a>

| SupplementalOxygen     | Value           | Description                               |
|------------------------|-----------------|-------------------------------------------|
| `CONTINUOUS_HIGH_FLOW` | `"LA28684-1"`   | Continuous high-flow supplemental oxygen. |
| `CONTINUOUS_LOW_FLOW`  | `"LA28685-8"`   | Continuous low-flow supplemental oxygen.  |
| `INTERMITTENT`         | `"LA28686-6"`   | Intermittent supplemental oxygen.         |

**Example**:

```python
from canvas_sdk.commands import VitalsCommand

VitalsCommand(
    height=70,
    weight_lbs=150,
    body_temperature=98,
    body_temperature_site=VitalsCommand.BodyTemperatureSite.ORAL,
    blood_pressure_systole=120,
    blood_pressure_diastole=80,
    blood_pressure_position_and_site=VitalsCommand.BloodPressureSite.SITTING_RIGHT_UPPER,
    pulse=72,
    pulse_rhythm=VitalsCommand.PulseRhythm.REGULAR,
    oxygen_saturation=98,
    supplemental_oxygen=VitalsCommand.SupplementalOxygen.INTERMITTENT,
    note="Vitals are within normal range."
)
```

## Command Constants

The `canvas_sdk.commands.constants` module provides essential classes and enumerations used across various Canvas SDK command implementations. These constants ensure consistency and provide structured data types for common medical and administrative elements.

### ApproximateDate

`ApproximateDate` is the type of the command parameters Canvas records as approximate dates, such as the onset of a condition or the date of a past surgery. Use it when you know only the year or the month something happened: send `"2023"` rather than inventing January 1, 2023.

A parameter of this type accepts:

- A string in the form `YYYY` for a year, or `MM/YYYY` for a month, with a month from `01` to `12`. A one-digit month, as in `6/2025`, also works. These are the partial forms the chart's own date field takes.
- Any value a `date` parameter accepts, such as a `date`, a `datetime` at midnight, a Unix timestamp at midnight UTC, or a `YYYY-MM-DD` string.

A year or a month stays the string you sent, and a full date becomes a `date`. Any other value raises a validation error when you create the command. For example, `"2026-09"` puts the year first, `"13/2026"` names a month that doesn't exist, and the number `2023` isn't a string.

Canvas records the value the way the chart's own approximate-date field does: the chart shows the period you sent, and dates it to the first day of that period.

| Value sent     | Shown in the chart | Date recorded |
|:---------------|:-------------------|:--------------|
| `"2023"`       | 2023               | 2023-01-01    |
| `"09/2026"`    | 09/2026            | 2026-09-01    |
| `"6/2025"`     | 6/2025             | 2025-06-01    |
| `"2026-09-14"` or `date(2026, 9, 14)` | 2026-09-14 | 2026-09-14 |

The commands with `ApproximateDate` parameters are [AddCondition](#addcondition), [Allergy](#allergy), [Assess](#assess), [Diagnose](#diagnose), [FollowUp](#followup), [ImmunizationStatement](#immunizationstatement), [MedicalHistory](#medicalhistory), [SurgicalHistory](#surgicalhistory), and [UpdateDiagnosis](#updatediagnosis). Other date parameters, such as those on Goal, Task, and Immunize, take a full `date`. To annotate your own values with this type, import it from `canvas_sdk.commands.constants`.

**Usage Example**:

```python
from canvas_sdk.commands import MedicalHistoryCommand, PastSurgicalHistoryCommand

# Only the year of the surgery is known
surgical_history = PastSurgicalHistoryCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    past_surgical_history="Appendectomy",
    approximate_date="2023"
)

# The condition started in September 2026 and ended on a known day
medical_history = MedicalHistoryCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    past_medical_history="J0390",
    approximate_start_date="09/2026",
    approximate_end_date="2026-10-02"
)
```

### CategoryDomain

`CategoryDomain` is the domain a condition on the problem list belongs to. The [Assess](#assess) and [UpdateDiagnosis](#updatediagnosis) commands take it as `category_domain`. Each value is a US Core condition category, which the [FHIR Condition](/api/condition/) resource returns in `category`.

| `CategoryDomain`    | Value                 |
|:--------------------|:----------------------|
| `SDOH`              | `"sdoh"`              |
| `FUNCTIONAL_STATUS` | `"functional-status"` |
| `DISABILITY_STATUS` | `"disability-status"` |
| `COGNITIVE_STATUS`  | `"cognitive-status"`  |

**Usage Example**:

```python
from canvas_sdk.commands import AssessCommand
from canvas_sdk.commands.constants import CategoryDomain

assess = AssessCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    icd10_code="Z5900",
    show_in_problem_list=True,
    category_domain=CategoryDomain.SDOH
)
```

### ClinicalQuantity

`ClinicalQuantity` represents detailed information about the form or unit of medication, particularly for prescription-related commands.

| Field Name                      | Type     | Required | Description                                           |
|---------------------------------|----------|----------|-------------------------------------------------------|
| `representative_ndc`            | _string_ | `true`   | National Drug Code (NDC) representing the medication. |
| `ncpdp_quantity_qualifier_code` | _string_ | `true`   | NCPDP code indicating the quantity qualifier.         |
| `description`                   | _string_ | `false`  | The clinical quantity description to dispense (e.g. `"0.5 mL vial"`). Use this field to narrow the selection to the correct clinical quantity when multiple options are available for the same NDC and qualifier code. If omitted, the first available clinical quantity is used. |

These values come from the `clinical_quantities` array returned by the [medication search](/sdk/utils/#searching-for-medications): `representative_ndc` ← `representative_ndc`, `ncpdp_quantity_qualifier_code` ← `erx_ncpdp_script_quantity_qualifier_code`, and `description` ← `clinical_quantity_description`.

On a Prescribe, Refill, or AdjustPrescription command, Canvas uses the first of these dosage forms of the medication that applies:

- The form whose NDC and qualifier code both match. A Refill can send the NDC that the medication search lists today, even when the patient's record holds that form under an older NDC.
- The one form with the same qualifier code, and the same `description` when you send one.
- The medication's only form, even when its qualifier code differs from the one you sent.

**Usage Example**:

```python
from canvas_sdk.commands import PrescribeCommand
from canvas_sdk.commands.constants import ClinicalQuantity

# Without description — selects the first available clinical quantity
clinical_quantity = ClinicalQuantity(
    representative_ndc="12843016128",
    ncpdp_quantity_qualifier_code="C48542"
)

# With description — narrows to the correct clinical quantity when multiple options share the same NDC and qualifier code
clinical_quantity = ClinicalQuantity(
    representative_ndc="00002024304",
    ncpdp_quantity_qualifier_code="C28254",
    description="0.5 mL vial"
)

prescribe = PrescribeCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    fdb_code="216092",
    icd10_codes=["R51"],
    sig="Take one tablet daily after meals",
    days_supply=30,
    quantity_to_dispense=30,
    type_to_dispense=clinical_quantity,
    refills=3,
    substitutions=PrescribeCommand.Substitutions.ALLOWED
)
```

<!-- source: discussion #920 -->
<!-- REVIEW: clinical-accuracy sign-off required -->
**Looking up `representative_ndc` and `ncpdp_quantity_qualifier_code`:** When a Prescribe command uses an `fdb_code`, `type_to_dispense` requires a `ClinicalQuantity` with both `representative_ndc` and `ncpdp_quantity_qualifier_code`. You can obtain these values from the [ontologies service](/sdk/utils/#making-requests-to-the-ontologies-service). The FDB code is the `med_medication_id` returned by a medication search; query the grouped-medication endpoint directly by that ID to read its clinical quantities:

```python
from canvas_sdk.utils.http import ontologies_http

med_medication_id = 436095  # this is the fdb_code
response_json = ontologies_http.get_json(f"/fdb/grouped-medication/{med_medication_id}/").json()
```

A single FDB code can contain multiple `clinical_quantities`, so filter to the correct one by matching its `clinical_quantity_description` to your medication's form. The fields map to `ClinicalQuantity` as follows: `representative_ndc` → `representative_ndc`, and `erx_ncpdp_script_quantity_qualifier_code` → `ncpdp_quantity_qualifier_code`.

### ServiceProvider

`ServiceProvider` represents detailed information about healthcare service providers, used in referral, imaging order, and Order DME commands.

| Field Name       | Type               | Description                                            |
|------------------|--------------------|--------------------------------------------------------|
| `first_name`     | _string_           | Service provider's first name (max length 512)         |
| `last_name`      | _string_           | Service provider's last name (max length 512)          |
| `specialty`      | _string_           | Provider's specialty (max length 512)                  |
| `practice_name`  | _string_           | Name of the practice (max length 512)                  |
| `business_fax`   | _Optional[string]_ | Business fax number (optional, max length 512)         |
| `business_phone` | _Optional[string]_ | Business phone number (optional, max length 512)       |
| `business_address` | _Optional[string]_ | Business address (optional, max length 512)          |
| `notes`          | _Optional[string]_ | Additional notes (optional, max length 512)            |

**Usage Example**:

```python
from canvas_sdk.commands import ReferCommand
from canvas_sdk.commands.constants import ServiceProvider

# Creating a referral with service provider information
service_provider = ServiceProvider(
    first_name="John",
    last_name="Smith",
    specialty="Cardiology",
    practice_name="Heart Health Center",
    business_phone="555-0123",
    business_address="123 Medical Plaza, Suite 100"
)

refer = ReferCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    diagnosis_codes=["E119"],
    priority=ReferCommand.Priority.ROUTINE,
    clinical_question=ReferCommand.ClinicalQuestion.DIAGNOSTIC_UNCERTAINTY,
    notes_to_specialist="Patient needs cardiac evaluation",
    service_provider=service_provider
)
```

### CodeSystems

`CodeSystems` provides standardized medical coding system identifiers used throughout Canvas for consistent medical code classification.

**Available Code Systems**:

| Code System        | System URI                                          | Description                                                         |
|--------------------|-----------------------------------------------------|---------------------------------------------------------------------|
| `SNOMED`           | `http://snomed.info/sct`                            | Systematized Nomenclature of Medicine Clinical Terms                |
| `RXNORM`           | `http://www.nlm.nih.gov/research/umls/rxnorm`       | RxNorm — standardized nomenclature for medications                  |
| `LOINC`            | `http://loinc.org`                                  | Logical Observation Identifiers Names and Codes (labs/observations) |
| `FDB`              | `http://www.fdbhealth.com/`                         | First Databank drug knowledge base                                  |
| `ICD10`            | `ICD-10`                                            | International Classification of Diseases, 10th Revision             |
| `CVX`              | `http://hl7.org/fhir/sid/cvx`                       | CDC codes for administered vaccines                                 |
| `CPT`              | `http://www.ama-assn.org/go/cpt`                    | Current Procedural Terminology (AMA procedure codes)                |
| `NUCC`             | `http://www.nucc.org/`                              | National Uniform Claim Committee provider taxonomy codes            |
| `NDC`              | `http://hl7.org/fhir/sid/ndc`                       | National Drug Code                                                  |
| `HCPCS`            | `http://www.cms.gov/medicare/coding/medhcpcsgeninfo`| Healthcare Common Procedure Coding System                           |
| `UNITS_OF_MEASURE` | `http://unitsofmeasure.org`                         | Unified Code for Units of Measure (UCUM)                            |
| `FULLSCRIPT`       | `http://fullscript.com`                             | Fullscript supplement/dispensary code system                        |
| `UNSTRUCTURED`     | `UNSTRUCTURED`                                      | Canvas-specific system for unstructured or custom codes             |

**Usage Example**:

```python
from canvas_sdk.commands.constants import CodeSystems, Coding

# Using different code systems
icd10_coding = Coding(
    system=CodeSystems.ICD10, 
    code="E11.9", 
    display="Type 2 diabetes mellitus without complications"
)

snomed_coding = Coding(
    system=CodeSystems.SNOMED, 
    code="65921008", 
    display="Drink plenty of fluids"
)

unstructured_coding = Coding(
    system=CodeSystems.UNSTRUCTURED, 
    code="Custom instruction text"
)
```

### Coding

`Coding` represents a coded value from a medical terminology system, providing structured representation of medical concepts.

| Field Name | Type     | Description                                    |
|------------|----------|------------------------------------------------|
| `system`   | _string_ | The coding system identifier (e.g., ICD-10, SNOMED) |
| `code`     | _string_ | The specific code within the system            |
| `display`  | _Optional[string]_ | Human-readable description of the code   |

**Usage Example**:

```python
from canvas_sdk.commands import InstructCommand
from canvas_sdk.commands.constants import CodeSystems, Coding

# Using structured coding with SNOMED
instruct_snomed = InstructCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    coding=Coding(
        system=CodeSystems.SNOMED,
        code="65921008",
        display="Drink plenty of fluids"
    ),
    comment="To address mild dehydration symptoms"
)

# Using unstructured coding for custom instructions
instruct_custom = InstructCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    coding=Coding(
        system=CodeSystems.UNSTRUCTURED,
        code="Physical medicine neuromuscular training"
    )
)
```

### ReportReviewCommunicationMethod

The `communication_method` value shared by the review commands — [ImagingReview](#imagingreview), [LabReview](#labreview), [ReferralReview](#referralreview), and [UncategorizedDocumentReview](#uncategorizeddocumentreview).

```python
from canvas_sdk.commands.commands.review import ReportReviewCommunicationMethod
```

| Communication Method                | Value | Description                                                |
|:------------------------------------|:------|:-----------------------------------------------------------|
| `DELEGATED_CALL_CAN_LEAVE_MESSAGE`  | `"DM"`| Delegated call - can leave message                         |
| `DELEGATED_CALL_NEED_ANSWER`        | `"DA"`| Delegated call - need answer                               |
| `DELEGATED_LETTER`                  | `"DL"`| Delegated letter to be sent to patient                     |
| `ALREADY_LEFT_MESSAGE`              | `"AM"`| Already left message for patient                           |
| `ALREADY_REVIEWED_WITH_PATIENT`     | `"AR"`| Already reviewed with patient                              |

<br/>
<br/>
<br/>

