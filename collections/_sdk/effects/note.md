---
title: "Note Effects"
slug: "effect-notes"
excerpt: "Effects for creating notes, appointments, and schedule events."
hidden: false
---

The Canvas SDK provides effects to facilitate creating, updating, and managing **visit notes**, **appointments**, and **schedule events**. Below you'll find detailed documentation for each effect type and their operations.

## Note Effect

The `Note` effect facilitates the creation and updating of visit notes for patients.

Build a `Note` with the attributes the operation needs, then return one of its methods from your handler. Each section below covers one method and lists its attributes: [`create()`](#create-note), [`update()`](#update-note), [`push_charges()`](#push-charges), [`lock()`](#lock), [`sign()`](#sign), [`unlock()`](#unlock), [`check_in()`](#check-in), [`no_show()`](#no-show), [`delete()`](#delete), [`undelete()`](#undelete), [`discharge()`](#discharge), and [`upsert_metadata()`](#upsert-metadata). Faxing a note uses a separate `FaxNoteEffect`, covered under [Fax Note](#fax-note).

### Create Note

`create() → Effect`

Creates a new note. Can be passed an optional UUID as `instance_id` from the `uuid.uuid4` library, or will be assigned one if not present. Passing a user-set UUID as the `instance_id` allows for [assigning commands to the note](/sdk/commands/#chaining-methods-with-a-user-set-uuid) in the same plugin action.

#### Attributes

| Attribute                  | Type                | Description                                    | Required |
|----------------------------|---------------------|------------------------------------------------|----------|
| `instance_id`              | `UUID` or `str`     | Identifier for the note                        | No       |
| `note_type_id`             | `UUID` or `str`     | Identifier for the note type                   | Yes      |
| `datetime_of_service`      | `datetime.datetime` | When the service was provided                  | Yes      |
| `patient_id`               | `str`               | Identifier for the patient                     | Yes      |
| `practice_location_id`     | `UUID` or `str`     | Identifier for the practice location           | Yes      |
| `provider_id`              | `str`               | Identifier for the provider                    | Yes      |
| `title`                    | `str` or `None`     | Optional title for the note                    | No       |
| `supervising_provider_id`  | `str` or `None`     | Staff identifier for the supervising provider  | No       |

#### Implementation Details

- Validates that the note type exists and has an appropriate category
- Ensures the patient exists in the system
- Verifies that the practice location and provider are valid
- If `supervising_provider_id` is provided, validates that the Staff record exists

<!-- source: discussion #1612 -->
{% include alert.html type="info" content="You can set a custom <code>title</code> on any non–Schedule Event note type, regardless of the note type's <code>allow_custom_title</code> value. The <code>allow_custom_title</code> field on <code>NoteType</code> only applies to Schedule Event (Event Type) note types — it controls whether a custom description can be set on those events (stored on <code>note.description</code>) and is only enforced by the <a href='#scheduleevent-effect'>ScheduleEvent effect</a>. It is not checked when the <code>Note</code> effect creates a chart note, so there is no need to gate the <code>title</code> on <code>allow_custom_title</code>." %}

#### Example Usage

```python
import datetime

from canvas_sdk.effects.note.note import Note
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        note_effect = Note(
            note_type_id="note-type-uuid",
            datetime_of_service=datetime.datetime.now(),
            patient_id="patient-uuid",
            practice_location_id="practice-location-uuid",
            provider_id="provider-uuid"
        )

        return [note_effect.create()]
```

<!-- source: discussion #742 -->
To create a note and add commands to it in the same `compute()`, give the note an `instance_id` you generate, use that same value as each command's `note_uuid`, and return the note's `create()` effect before the command effects. Canvas applies a handler's effects in the order they are returned, so the note exists by the time the commands are originated:

```python
import datetime
import uuid

from canvas_sdk.commands import PlanCommand
from canvas_sdk.effects.note.note import Note
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        note_id = str(uuid.uuid4())

        note_effect = Note(
            instance_id=note_id,
            note_type_id="note-type-uuid",
            datetime_of_service=datetime.datetime.now(),
            patient_id="patient-uuid",
            practice_location_id="practice-location-uuid",
            provider_id="provider-uuid",
        )
        plan = PlanCommand(note_uuid=note_id, narrative="Follow up in two weeks")

        return [note_effect.create(), plan.originate()]
```

### Update Note

`update() → Effect`

Updates an existing note. Only certain fields can be modified after creation.

#### Attributes

| Attribute                  | Type                | Description                                    | Required | Updatable |
|----------------------------|---------------------|------------------------------------------------|----------|-----------|
| `instance_id`              | `UUID` or `str`     | Identifier of the note to update               | Yes      | No        |
| `title`                    | `str` or `None`     | Updated title for the note                     | No       | Yes       |
| `datetime_of_service`      | `datetime.datetime` | Updated service date/time                      | No       | Yes       |
| `practice_location_id`     | `UUID` or `str`     | Updated practice location                      | No       | Yes       |
| `provider_id`              | `str`               | Updated provider                               | No       | Yes       |
| `supervising_provider_id`  | `str` or `None`     | Staff identifier for the supervising provider  | No       | Yes       |
| `note_type_id`             | `UUID` or `str`     | Identifier of the [note type](/sdk/data-note/#notetype) to change the note to. See [Change a note's type](#change-a-notes-type). | No | Yes |

**Note**: `patient_id` cannot be updated after creation.

Canvas records the staff member who triggered the effect as the note's [`last_modified_by_staff`](/sdk/data-note/#note), or Canvas Bot if no user triggered it. Setting `provider_id` doesn't change `last_modified_by_staff`.

#### Example Usage

```python
import datetime

from canvas_sdk.effects.note.note import Note
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        note_effect = Note(instance_id="existing-note-uuid")
        note_effect.title = "Updated Consultation Notes"
        note_effect.datetime_of_service = datetime.datetime.now()

        return [note_effect.update()]
```

#### Change a note's type

Set `note_type_id` to move a note to another note type, such as a telehealth visit that was booked as an office visit. The effect makes the same change as **Change note type** in the note header's menu.

A note's type can change when all of these hold:

- The note is in the `NEW`, `CVD` (checked in), `ULK` (unlocked), `UND` (undeleted), or `PSH` (charges pushed) [state](/sdk/data-note/#notestates).
- The note's current type and the new type both have the category `ENCOUNTER`.
- The new type is active. When the note has an appointment, the new type is also scheduleable.
- The new type is different from the note's current type.
- When the note's current type is billable, its claim hasn't been submitted. A submitted claim is in the `FiledAwaitingResponse`, `RejectedNeedsReview`, `AdjudicatedOpenBalance`, `PatientBalance`, or `ZeroBalance` [queue](/sdk/data-claim/#claimqueues).

Otherwise `update()` raises a `ValidationError` and returns no effect.

A billable note whose claim has been submitted keeps its type. To change it to a type that isn't billable, first move its claim to the `Trash` queue, for example with [`ClaimEffect.move_to_queue()`](/sdk/effect-claims/#move-to-queue).

When the type changes, Canvas keeps the note's appointment and claim consistent with the new type:

- The note moves to the latest version of the new type.
- Canvas sets the note's `place_of_service` for the new type and copies it to the line items of the note's claims.
- The note's appointment changes to the new type.
- When the new type isn't billable and the old one was, the claim moves to the `Trash` [queue](/sdk/data-claim/#claimqueues). When a non-billable note changes to a billable type, the claim moves to `NeedsClinicianReview`.
- Canvas adds a [comment](/sdk/data-claim/#claimcomment) to the note's claim that names the old and new note types. When the note's previous type isn't billable and its claim was submitted before it moved to `Trash`, the comment says so.
- Canvas records the change as a [`NoteTypeChange`](/sdk/data-note/#notetypechange), with the plugin's name in `plugin_name`.

```python
from canvas_sdk.effects.note.note import Note
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        note_effect = Note(instance_id="existing-note-uuid")
        note_effect.note_type_id = "telehealth-note-type-uuid"

        return [note_effect.update()]
```

#### Restricting a note's supervising provider

The supervising provider list in the note header's provider form shows all staff, and no plugin event can filter that list or stop the change from saving. The supervising provider search events (`PRESCRIBE__SUPERVISING_PROVIDER__PRE_SEARCH` and the matching Refill and Adjust Prescription events) apply only to those commands' fields.

A plugin can still enforce an approved list after the fact. [`NOTE_SUPERVISING_PROVIDER_CHANGED`](/sdk/events/#notes) fires once the new value is saved, and its context carries the previous value. When the new supervising provider isn't approved, return an update that restores the previous one if it's approved, or clears the field otherwise. The update fires the event again. This time the supervising provider is approved or empty, so the handler returns nothing. Don't restore a previous value that isn't approved: the two values would keep replacing each other.

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.note.note import Note as NoteEffect
from canvas_sdk.events import EventType
from canvas_sdk.handlers.base import BaseHandler
from canvas_sdk.v1.data import Note, Staff


class RestrictSupervisingProvider(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.NOTE_SUPERVISING_PROVIDER_CHANGED)

    def compute(self) -> list[Effect]:
        note = Note.objects.select_related("supervising_provider").get(id=self.event.target.id)
        current = note.supervising_provider
        if current is None or self.is_approved(current.id):
            return []

        previous_id = (self.event.context.get("previous") or {}).get("id")
        note_effect = NoteEffect(instance_id=str(note.id))
        if previous_id and self.is_approved(previous_id):
            note_effect.supervising_provider_id = previous_id
        else:
            note_effect.supervising_provider_id = None
        return [note_effect.update()]

    def is_approved(self, staff_id: str) -> bool:
        # Approved: anyone who is some staff member's default supervising provider.
        return Staff.objects.filter(id=staff_id, supervising_team__isnull=False).exists()
```

### Fax Note

`FaxNoteEffect.apply() → Effect`

Sends an existing note via fax to a specified recipient. This effect allows you to transmit patient notes to external healthcare providers or facilities.

To fax a referral, imaging order, lab order or letter without the rest of its note, use the [fax effects](/sdk/effect-fax/).

#### Attributes

| Attribute               | Type            | Description                                                      | Required |
|-------------------------|-----------------|------------------------------------------------------------------|----------|
| `note_id`               | `UUID` or `str` | Identifier of the note to fax                                    | Yes      |
| `recipient_name`        | `str`           | Name of the fax recipient                                        | Yes      |
| `recipient_fax_number`  | `str`           | Fax number of the recipient. Should include the country code     | Yes      |
| `include_coversheet`    | `bool`          | Whether to include a coversheet with the fax                     | No       |
| `subject`               | `str` or `None` | Subject line for the coversheet (required if coversheet used)    | No       |
| `comment`               | `str` or `None` | Additional comments for coversheet (required if coversheet used) | No    |
| `location_id`           | `UUID` or `str` or `None` | Practice location ID (required if coversheet used)               | No       |

#### Implementation Details

- Validates that the note exists in the system
- If `include_coversheet` is `True`, the following fields become required:
  - `subject`: The subject line for the coversheet
  - `comment`: Additional comments to include on the coversheet
  - `location_id`: The practice location identifier (must exist in the system)
- Validates that the practice location exists if provided
- The fax is recorded as a [NoteActionEvent](/sdk/data-fax/#noteactionevent) on the note, so a plugin reads whether it was delivered through `note.action_events`. See [Faxes sent by a plugin](/sdk/data-fax/#faxes-sent-by-a-plugin)

#### Example Usage

```python
from canvas_sdk.effects.fax.note import FaxNoteEffect
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        # Basic fax without coversheet
        fax_effect = FaxNoteEffect(
            note_id="existing-note-uuid",
            recipient_name="Dr. Jane Smith",
            recipient_fax_number="15551234567"
        )

        return [fax_effect.apply()]
```

#### Example with Coversheet

```python
from canvas_sdk.effects.fax.note import FaxNoteEffect
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        # Fax with coversheet
        fax_effect = FaxNoteEffect(
            note_id="existing-note-uuid",
            recipient_name="Dr. Jane Smith",
            recipient_fax_number="15551234567",
            include_coversheet=True,
            subject="Patient Referral - Follow-up Care",
            comment="Please review attached consultation notes for continuing care.",
            location_id="practice-location-uuid"
        )

        return [fax_effect.apply()]
```

### Note state transitions

The state change effects below (push charges, lock, sign, unlock, check in, no show, delete, undelete, and discharge) each move a note to a new [state](/sdk/data-note/#notestates), and each is accepted only from certain current states. Which transitions a note allows depends on its note type's category, and on whether the type is billable or requires a signature. An effect applied from any other state raises `ValueError: Invalid state transition`.

| Effect | Moves the note to | Allowed from |
| --- | --- | --- |
| `push_charges()` | `PSH` | `NEW`, `CVD`, `PSH`, `ULK`, `UND`. Billable encounter note types only, and only when the Push charges button is enabled. |
| `lock()` | `LKD` | `NEW`, `CVD`, `ULK`, `UND`, and also `PSH` for encounter notes. Appointment notes lock only from `NSW`. |
| `sign()` | `SGN` | `LKD`, or `SGN` to sign again. Note types with `is_sig_required` only. |
| `unlock()` | `ULK` | `LKD`, and also `SGN` for note types with `is_sig_required`. Appointment notes move from `LKD` or `SGN` back to `NSW` instead. This doesn't repeat the no-show's side effects, such as the no-show charge and the [`APPOINTMENT_NO_SHOWED`](/sdk/events/#appointments) event. |
| `check_in()` | `CVD` | `BKD`, `RVT`, `NSW`. Appointment notes only. |
| `no_show()` | `NSW` | `BKD`, `RVT`. Appointment notes only. |
| `delete()` | `DLT` | `NEW`, `CVD`, `ULK`, `UND`, and also `PSH` for encounter notes. Appointment notes delete only from `SCH`. |
| `undelete()` | `UND` | `DLT`. Not available for appointment notes. |
| `discharge()` | `DSC` | `NEW`, `CVD`, `ULK`, `UND`. Inpatient notes only. |

Notes in the remaining categories, such as message, letter, data, and search notes, accept none of these effects.

### Push Charges

`push_charges() → Effect`

Pushes the charges from the Note to its associated Claim in the Revenue module. Has the exact same effect as clicking on the `Push charges` button in the Note footer.

#### Attributes

| Attribute     | Type            | Description                      | Required |
| ------------- | --------------- | -------------------------------- | -------- |
| `instance_id` | `UUID` or `str` | Identifier of the note to update | Yes      |

**Note**: `instance_id` must be a valid, existing Note, and its NoteTypeVersion must have `is_billable` = True.

#### Example Usage

```python
import datetime

from canvas_sdk.effects.note.note import Note
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        note_effect = Note(instance_id="existing-note-uuid")
        return [note_effect.push_charges()]
```

{% include alert.html type="info" content="This effect will be originated by the current actor that triggered the event, with a fallback to Canvas Bot if no actor is found." %}

<!-- source: discussion #1107 -->
To change the charge amount on a claim that already exists, use the [`UpdateClaimLineItem`](/sdk/effect-claims/#updateclaimlineitem) effect. Alternatively, add [BillingLineItems](/sdk/effect-billing-line-items/) to the patient's note and then push charges so the claim is updated appropriately. The FHIR Claim API only supports changing the queue or adding a comment, so charge amounts cannot be edited there.

<!-- source: discussion #1251 -->
<!-- source: discussion #1201 -->
To move a claim into a specific revenue queue from a plugin — for example, to route contract-based claims that do not go through a clearinghouse into a queue your team works manually — use [`ClaimEffect.move_to_queue()`](/sdk/effect-claims/#move-to-queue).

### Lock

`lock() → Effect`

Locks an existing note, preventing further modifications. Has the exact same effect as clicking on the `Lock` button in the Note footer.

#### Attributes

| Attribute     | Type            | Description                      | Required |
| ------------- | --------------- | -------------------------------- | -------- |
| `instance_id` | `UUID` or `str` | Identifier of the note to lock   | Yes      |

**Note**: `instance_id` must be a valid, existing Note that is not already locked.

#### Example Usage

```python
from canvas_sdk.effects.note.note import Note
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        note_effect = Note(instance_id="existing-note-uuid")
        return [note_effect.lock()]
```

{% include alert.html type="info" content="This effect will be originated by the current actor that triggered the event, with a fallback to Canvas Bot if no actor is found." %}

{% include alert.html type="warning" content="When <code>RESTRICT_NOTE_SIGNING_TO_PROVIDER</code> is turned on in Settings, the actor must be the note's provider. With any other actor, including Canvas Bot, the effect fails with <code>This note can only be locked by the provider.</code> To run the effect as the provider from outside Canvas, see <a href='/sdk/handlers-simple-api-http/#acting-as-a-canvas-user'>Acting as a Canvas user</a>." %}

#### Validating before a note is locked or signed

<!-- source: discussion #786 -->
<!-- source: discussion #644 -->
To conditionally allow or block a note from being locked or signed — for example, requiring that a specific command or CPT code is present, that the signer is on the patient's care team, or that the signer holds a matching state license — use the [`NOTE_STATE_CHANGE_EVENT_PRE_CREATE`](/sdk/effect-event-validation-error/) validation-error effect. When the validation fails, the effect prevents the state change and surfaces an error to the user. See the [`pre-lock-validation` example plugin](https://github.com/Medical-Software-Foundation/canvas/tree/main/extensions/pre-lock-validation/pre_lock_validation).

<!-- source: discussion #1299 -->
For example, to block a lock until the note has a billing line item:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.validation import EventValidationError
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.v1.data.billing import BillingLineItem, BillingLineItemStatus


class RequireCptBeforeLock(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.NOTE_STATE_CHANGE_EVENT_PRE_CREATE)

    def compute(self) -> list[Effect]:
        if self.event.context.get("state") != "LKD":
            return []

        has_line_item = BillingLineItem.objects.filter(
            note__id=self.event.context["note_id"],
            status=BillingLineItemStatus.ACTIVE,
        ).exists()
        if has_line_item:
            return []

        error = EventValidationError()
        error.add_error("Add a CPT code before locking this note.")
        return [error.apply()]
```

### Sign

`sign() → Effect`

Signs an existing note, marking it as reviewed and approved by the provider. Has the exact same effect as clicking on the `Sign` button in the Note footer.

#### Attributes

| Attribute     | Type            | Description                      | Required |
| ------------- | --------------- | -------------------------------- | -------- |
| `instance_id` | `UUID` or `str` | Identifier of the note to sign   | Yes      |

**Note**: `instance_id` must be a valid, existing Note that is not already signed.

<!-- source: discussion #1428 -->
{% include alert.html type="warning" content="A note must be <b>locked before it can be signed</b>. Only certain note state transitions are allowed, and <code>SGN</code> is not reachable directly from <code>ULK</code> or <code>CVD</code> — calling <code>sign()</code> on an unlocked note raises <code>ValueError: Invalid state transition</code>. The Canvas UI combines both actions into the <code>Sign</code> button (which is why you'll see two note-state-change events in the audit history). A plugin must do the same and sequence a <code>lock()</code> effect before the <code>sign()</code> effect." %}

#### Example Usage

```python
from canvas_sdk.effects.note.note import Note
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        note_effect = Note(instance_id="existing-note-uuid")
        return [note_effect.sign()]
```

<!-- source: discussion #1428 -->
To lock and sign a note in a single plugin action, return the `lock()` effect before the `sign()` effect:

```python?partial=true
# inside compute()
note = Note(instance_id="existing-note-uuid")
return [note.lock(), note.sign()]
```

{% include alert.html type="info" content="This effect will be originated by the current actor that triggered the event, with a fallback to Canvas Bot if no actor is found." %}

{% include alert.html type="warning" content="When <code>RESTRICT_NOTE_SIGNING_TO_PROVIDER</code> is turned on in Settings, the actor must be the note's provider. With any other actor, including Canvas Bot, the effect fails with <code>This note can only be signed by the provider.</code> To run the effect as the provider from outside Canvas, see <a href='/sdk/handlers-simple-api-http/#acting-as-a-canvas-user'>Acting as a Canvas user</a>." %}

### Unlock

`unlock() → Effect`

Unlocks a previously locked/signed note, allowing modifications again. Has the exact same effect as clicking on the `Unlock/Amend` button in the Note footer.

#### Attributes

| Attribute     | Type            | Description                      | Required |
| ------------- | --------------- | -------------------------------- | -------- |
| `instance_id` | `UUID` or `str` | Identifier of the note to unlock | Yes      |

**Note**: `instance_id` must be a valid, existing Note that is currently locked.

#### Example Usage

```python
from canvas_sdk.effects.note.note import Note
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        note_effect = Note(instance_id="existing-note-uuid")
        return [note_effect.unlock()]
```

{% include alert.html type="info" content="This effect will be originated by the current actor that triggered the event, with a fallback to Canvas Bot if no actor is found." %}

{% include alert.html type="warning" content="When <code>RESTRICT_NOTE_SIGNING_TO_PROVIDER</code> is turned on in Settings, the actor must be the note's provider. With any other actor, including Canvas Bot, the effect fails with <code>This note can only be unlocked by the provider.</code> To run the effect as the provider from outside Canvas, see <a href='/sdk/handlers-simple-api-http/#acting-as-a-canvas-user'>Acting as a Canvas user</a>." %}

### Check In

`check_in() → Effect`

Marks a patient as checked in for their appointment. Has the exact same effect as clicking on the `Check In` button in the Appointment note.

#### Attributes

| Attribute     | Type            | Description                            | Required |
| ------------- | --------------- | -------------------------------------- | -------- |
| `instance_id` | `UUID` or `str` | Identifier of the note for check-in    | Yes      |

**Note**: `instance_id` must be a valid, existing Note associated with an appointment.

#### Example Usage

```python
from canvas_sdk.effects.note.note import Note
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        note_effect = Note(instance_id="existing-note-uuid")
        return [note_effect.check_in()]
```

{% include alert.html type="info" content="This effect will be originated by the current actor that triggered the event, with a fallback to Canvas Bot if no actor is found." %}

### No Show

`no_show() → Effect`

Marks an appointment as a no-show when the patient does not arrive. Has the exact same effect as marking an appointment as `No Show` in the Appointment note.

#### Attributes

| Attribute     | Type            | Description                            | Required |
| ------------- | --------------- | -------------------------------------- | -------- |
| `instance_id` | `UUID` or `str` | Identifier of the note to mark no-show | Yes      |

**Note**: `instance_id` must be a valid, existing Note associated with an appointment.

#### Example Usage

```python
from canvas_sdk.effects.note.note import Note
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        note_effect = Note(instance_id="existing-note-uuid")
        return [note_effect.no_show()]
```

{% include alert.html type="info" content="This effect will be originated by the current actor that triggered the event, with a fallback to Canvas Bot if no actor is found." %}

### Delete

`delete() → Effect`

Deletes an existing note. Has the exact same effect as clicking on the `Delete` button in the Note footer.

#### Attributes

| Attribute     | Type            | Description                      | Required |
| ------------- | --------------- | -------------------------------- | -------- |
| `instance_id` | `UUID` or `str` | Identifier of the note to delete | Yes      |

**Note**: `instance_id` must be a valid, existing Note whose current state allows deletion (e.g. `NEW`, `CONVERTED`, `UNLOCKED`, `PUSHED`, or `UNDELETED`).

#### Example Usage

```python
from canvas_sdk.effects.note.note import Note
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        note_effect = Note(instance_id="existing-note-uuid")
        return [note_effect.delete()]
```

{% include alert.html type="info" content="This effect will be originated by the current actor that triggered the event, with a fallback to Canvas Bot if no actor is found." %}

### Undelete

`undelete() → Effect`

Restores a previously deleted note. Has the exact same effect as clicking on the `Restore` button on a deleted note.

#### Attributes

| Attribute     | Type            | Description                       | Required |
| ------------- | --------------- | --------------------------------- | -------- |
| `instance_id` | `UUID` or `str` | Identifier of the note to restore | Yes      |

**Note**: `instance_id` must be a valid, existing Note that is currently in the `DELETED` state.

#### Example Usage

```python
from canvas_sdk.effects.note.note import Note
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        note_effect = Note(instance_id="existing-note-uuid")
        return [note_effect.undelete()]
```

{% include alert.html type="info" content="This effect will be originated by the current actor that triggered the event, with a fallback to Canvas Bot if no actor is found." %}

### Discharge

`discharge() → Effect`

Locks and discharges an inpatient note. Has the exact same effect as clicking on the `Lock and discharge` button in the Inpatient note footer.

#### Attributes

| Attribute     | Type            | Description                                  | Required |
| ------------- | --------------- | -------------------------------------------- | -------- |
| `instance_id` | `UUID` or `str` | Identifier of the inpatient note to discharge | Yes      |

**Note**: `instance_id` must be a valid, existing Note whose `NoteTypeVersion.category` is `INPATIENT`, and whose current state allows discharge (`NEW`, `CONVERTED`, `UNLOCKED`, or `UNDELETED`).

#### Example Usage

```python
from canvas_sdk.effects.note.note import Note
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        note_effect = Note(instance_id="existing-inpatient-note-uuid")
        return [note_effect.discharge()]
```

{% include alert.html type="info" content="This effect will be originated by the current actor that triggered the event, with a fallback to Canvas Bot if no actor is found." %}

### Upsert Metadata

`upsert_metadata(key: str, value: str) → Effect`

Creates or updates a metadata entry for the specified note. For detailed documentation on note metadata management, see [NoteMetadata Effect](/sdk/effect-note-metadata/).

#### Parameters

| Parameter     | Type            | Description                                                      | Required |
|---------------|-----------------|------------------------------------------------------------------|----------|
| `instance_id` | `UUID` or `str` | Identifier of the note (set on the `Note` effect)                | Yes      |
| `key`         | `str`           | Unique identifier for the metadata entry within the note context | Yes      |
| `value`       | `str`           | The metadata value to store                                      | Yes      |

#### Example Usage

```python
from canvas_sdk.effects.note.note import Note
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        note = Note(instance_id="existing-note-uuid")
        return [note.upsert_metadata(key="my_plugin:custom_key", value="custom_value")]
```

## ScheduleEvent Effect

The `ScheduleEvent` effect enables creating, updating, and deleting schedule events for providers, with optional patient association.

Build a `ScheduleEvent` with the attributes the operation needs, then return one of its methods from your handler: `create()`, covered here, or [`update()`](#update-schedule-event), [`reschedule()`](#reschedule-schedule-event), or [`delete()`](#delete-schedule-event).

`create() → Effect` creates a schedule event with the attributes below.

{% include alert.html type="info" content="Canvas doesn't check the provider's availability when a plugin creates, updates, or reschedules a schedule event. The double booking setting and <a href='/product-updates/google-calendar-sync/'>Google Calendar Sync</a> busy time don't block the effect, so check for conflicts in your plugin before booking." %}

### Attributes

| Attribute              | Type                                    | Description                                                         | Required    |
|------------------------|-----------------------------------------|---------------------------------------------------------------------|-------------|
| `note_type_id`         | `UUID` or `str`                         | Identifier for the note type (must be of category `SCHEDULE_EVENT`) | Yes         |
| `patient_id`           | `str` or `None`                         | Identifier for the patient (if applicable)                          | Conditional |
| `description`          | `str` or `None`                         | Custom description for the event                                    | Conditional |
| `start_time`           | `datetime.datetime`                     | Start time of the event                                             | Yes         |
| `duration_minutes`     | `int`                                   | Duration of the event in minutes                                    | Yes         |
| `practice_location_id` | `UUID` or `str`                         | Identifier for the practice location                                | Yes         |
| `provider_id`          | `str`                                   | Identifier for the provider                                         | Yes         |
| `status`               | `AppointmentProgressStatus` or `None`   | Status of the event                                                 | No          |
| `external_identifiers` | `list[AppointmentIdentifier]` or `None` | External system identifiers                                         | No          |

### Implementation Details

- Validates that the note type exists and is of category `SCHEDULE_EVENT`
- Ensures patient is provided if the note type requires it
- Verifies that custom descriptions are only used for note types that allow them
- Validates that the practice location and provider exist

### Example Usage

```python
import datetime

from canvas_sdk.effects.note.appointment import ScheduleEvent
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        schedule_event_effect = ScheduleEvent(
            note_type_id="schedule-event-note-type-uuid",
            patient_id="patient-uuid",  # Optional depending on note type
            description="Team meeting",  # Optional depending on note type
            start_time=datetime.datetime.now(),
            duration_minutes=30,
            practice_location_id="practice-location-uuid",
            provider_id="provider-uuid"
        )

        return [schedule_event_effect.create()]
```

### Update Schedule Event

`update() → Effect`

Updates an existing schedule event in place.

#### Attributes

| Attribute              | Type                                    | Description                          | Required |
|------------------------|-----------------------------------------|--------------------------------------|----------|
| `instance_id`          | `UUID` or `str`                         | Identifier of the event to update    | Yes      |
| `start_time`           | `datetime.datetime`                     | New start time                       | No       |
| `duration_minutes`     | `int`                                   | New duration in minutes              | No       |
| `description`          | `str` or `None`                         | Updated description                  | No       |
| `practice_location_id` | `UUID` or `str`                         | New practice location                | No       |
| `provider_id`          | `str`                                   | New provider                         | No       |
| `status`               | `AppointmentProgressStatus` or `None`   | Updated status                       | No       |

#### Example Usage

```python
import datetime

from canvas_sdk.effects.note import AppointmentIdentifier
from canvas_sdk.effects.note.appointment import ScheduleEvent
from canvas_sdk.effects.note.base import AppointmentIdentifier
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        schedule_event_effect = ScheduleEvent(instance_id="existing-event-uuid")
        schedule_event_effect.start_time = datetime.datetime.now() + datetime.timedelta(days=1)
        schedule_event_effect.duration_minutes = 60
        schedule_event_effect.description = "Rescheduled team meeting"
        schedule_event_effect.external_identifiers = [
            AppointmentIdentifier(system="test_system", value="123TEST")
        ]

        return [schedule_event_effect.update()]
```

### Reschedule Schedule Event

`reschedule() → Effect`

Reschedules an existing schedule event by creating a new event and cancelling the original. This maintains the event history and ensures proper tracking of rescheduled events.

#### Attributes

| Attribute              | Type                                    | Description                             | Required |
|------------------------|-----------------------------------------|-----------------------------------------|----------|
| `instance_id`          | `UUID` or `str`                         | Identifier of the event to reschedule   | Yes      |
| `start_time`           | `datetime.datetime`                     | New start time                          | No       |
| `duration_minutes`     | `int`                                   | New duration in minutes                 | No       |
| `description`          | `str` or `None`                         | Updated description                     | No       |
| `practice_location_id` | `UUID` or `str`                         | New practice location                   | No       |
| `provider_id`          | `str`                                   | New provider                            | No       |
| `status`               | `AppointmentProgressStatus` or `None`   | Updated status                          | No       |
| `external_identifiers` | `list[AppointmentIdentifier]` or `None` | Updated external identifiers            | No       |

**Note**: At least one field (besides `instance_id`) must be modified.

#### Example Usage

```python
import datetime

from canvas_sdk.effects.note.appointment import ScheduleEvent
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        schedule_event_effect = ScheduleEvent(instance_id="existing-event-uuid")
        schedule_event_effect.start_time = datetime.datetime.now() + datetime.timedelta(hours=3)
        schedule_event_effect.duration_minutes = 45

        return [schedule_event_effect.reschedule()]
```

### Delete Schedule Event

`delete() → Effect`

Marks a schedule event as cancelled.

#### Example Usage

```python
import datetime

from canvas_sdk.effects.note.appointment import ScheduleEvent
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        schedule_event_effect = ScheduleEvent(instance_id="existing-event-uuid")

        return [schedule_event_effect.delete()]
```

---

## Appointment Effect

The `Appointment` effect facilitates creating, updating, and cancelling patient appointments with providers.

Build an `Appointment` with the attributes the operation needs, then return one of its methods from your handler: `create()`, covered here, or [`update()`](#update-appointment), [`reschedule()`](#reschedule-appointment), [`cancel()`](#cancel-appointment), or [`revert()`](#revert-appointment).

`create() → Effect` creates an appointment with the attributes below.

{% include alert.html type="info" content="Canvas doesn't check the provider's availability when a plugin creates, updates, or reschedules an appointment. The double booking setting and <a href='/product-updates/google-calendar-sync/'>Google Calendar Sync</a> busy time don't block the effect, so check for conflicts in your plugin before booking." %}

### Attributes

| Attribute                  | Type                                    | Description                                                                                 | Required |
|----------------------------|-----------------------------------------|---------------------------------------------------------------------------------------------|----------|
| `appointment_note_type_id` | `UUID` or `str`                         | Identifier for the appointment note type (must be of category `ENCOUNTER` and scheduleable) | Yes      |
| `patient_id`               | `str`                                   | Identifier for the patient                                                                  | Yes      |
| `meeting_link`             | `str` or `None`                         | Link for virtual appointments                                                               | No       |
| `start_time`               | `datetime.datetime`                     | Start time of the appointment                                                               | Yes      |
| `duration_minutes`         | `int`                                   | Duration of the appointment in minutes                                                      | Yes      |
| `practice_location_id`     | `UUID` or `str`                         | Identifier for the practice location                                                        | Yes      |
| `provider_id`              | `str`                                   | Identifier for the provider                                                                 | Yes      |
| `status`                   | `AppointmentProgressStatus` or `None`   | Status of the appointment                                                                   | No       |
| `external_identifiers`     | `list[AppointmentIdentifier]` or `None` | External system identifiers                                                                 | No       |

### Implementation Details

- Validates that the appointment note type exists, is of category `ENCOUNTER`, and is scheduleable
- Ensures the patient exists in the system
- Verifies that the practice location and provider exist
- Records one `SCH` (Scheduling) and one `BKD` (Booked) entry in the appointment note's [state history](/sdk/data-note/#notestatechangeevent). Both entries have the user who triggered the effect as their `originator`, or Canvas Bot if no user triggered it. The note's own `originator` is the appointment's provider.

### Example Usage

```python
import datetime
from canvas_sdk.effects.note.appointment import Appointment
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        appointment_effect = Appointment(
            appointment_note_type_id="appointment-note-type-uuid",
            patient_id="patient-uuid",
            meeting_link="https://zoom.us/example-link",  # Optional
            start_time=datetime.datetime.now(),
            duration_minutes=60,
            practice_location_id="practice-location-uuid",
            provider_id="provider-uuid"
        )

        return appointment_effect.create()
```

### Update Appointment

`update() → Effect`

Updates an existing appointment in place.

#### Attributes

| Attribute                  | Type                                    | Description                          | Required |
|----------------------------|-----------------------------------------|--------------------------------------|----------|
| `instance_id`              | `UUID` or `str`                         | Identifier of appointment to update  | Yes      |
| `start_time`               | `datetime.datetime`                     | New start time                       | No       |
| `duration_minutes`         | `int`                                   | New duration in minutes              | No       |
| `meeting_link`             | `str` or `None`                         | Updated meeting link                 | No       |
| `practice_location_id`     | `UUID` or `str`                         | New practice location                | No       |
| `provider_id`              | `str`                                   | New provider                         | No       |
| `status`                   | `AppointmentProgressStatus` or `None`   | Updated status                       | No       |
| `external_identifiers`     | `list[AppointmentIdentifier]` or `None` | Updated external identifiers         | No       |
| `appointment_note_type_id` | `UUID` or `str`                         | New appointment note type            | No       |

**Note**: `patient_id` cannot be updated after creation.

After the patient checks in, change the visit's note type with [`Note.update()`](#change-a-notes-type) and its `note_type_id`, which changes the appointment's type too. On a checked-in appointment, `appointment_note_type_id` accepts only the appointment's current type.

#### Example Usage

<!-- source: discussion #1017 -->
```python
import datetime

from canvas_sdk.effects.note import AppointmentIdentifier
from canvas_sdk.effects.note.appointment import Appointment
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        appointment_effect = Appointment(instance_id="existing-appointment-uuid")
        appointment_effect.start_time = datetime.datetime.now() + datetime.timedelta(hours=2)
        appointment_effect.duration_minutes = 45
        appointment_effect.meeting_link = "https://new-meeting-link.com"
        appointment_effect.external_identifiers = [
            AppointmentIdentifier(system="my_external_system", value="appt-12345")
        ]

        return appointment_effect.update()
```

### Reschedule Appointment

`reschedule() → Effect`

Reschedules an existing appointment by creating a new appointment and cancelling the original. This maintains the appointment history and ensures proper tracking of rescheduled appointments.

#### Attributes

| Attribute                  | Type                                    | Description                          | Required |
|----------------------------|-----------------------------------------|--------------------------------------|----------|
| `instance_id`              | `UUID` or `str`                         | Identifier of appointment to reschedule | Yes   |
| `start_time`               | `datetime.datetime`                     | New start time                       | No       |
| `duration_minutes`         | `int`                                   | New duration in minutes              | No       |
| `meeting_link`             | `str` or `None`                         | Updated meeting link                 | No       |
| `practice_location_id`     | `UUID` or `str`                         | New practice location                | No       |
| `provider_id`              | `str`                                   | New provider                         | No       |
| `status`                   | `AppointmentProgressStatus` or `None`   | Updated status                       | No       |
| `external_identifiers`     | `list[AppointmentIdentifier]` or `None` | Updated external identifiers         | No       |

**Note**: At least one field (besides `instance_id`) must be modified. `patient_id` cannot be updated after creation.

`reschedule()` works only while the appointment's note is in the `BOOKED`, `REVERTED`, or `SCHEDULING` [state](/sdk/data-note/#notestates). In any other state, such as `CANCELLED`, `NOSHOW`, or `LOCKED`, `reschedule()` raises a `ValidationError` and returns no effect, and the appointment and note stay as they are. To book a cancelled or no-show visit again, [revert](#revert-appointment) the appointment first, then reschedule it.

`reschedule()` accepts only the note's current appointment, which is the appointment most recently created on the note, such as the one the latest reschedule made. For an appointment that has already been rescheduled, `reschedule()` raises a `ValidationError` that names the current appointment's ID. Reschedule that appointment instead.

`reschedule()` also works only while the note's note type has the category Appointment. Checking the patient in changes the note to the visit's note type, such as an office or telehealth visit, whose category is Encounter. From then on the appointment can't be rescheduled: `reschedule()` raises a `ValidationError` and returns no effect, and the appointment and note stay as they are.

To change the time of a checked-in visit, set `datetime_of_service` with [`Note.update()`](#update-note). It makes the same change as **Change date of service** in the note's menu, and moves the appointment's start time and the note's date of service together.

Rescheduling adds a `BKD` (Booked) entry to the appointment note's [state history](/sdk/data-note/#notestatechangeevent). The entry has the user who triggered the effect as its `originator`, or Canvas Bot if no user triggered it.

#### Example Usage

```python
import datetime

from canvas_sdk.effects.note.appointment import Appointment
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        appointment_effect = Appointment(instance_id="existing-appointment-uuid")
        appointment_effect.start_time = datetime.datetime.now() + datetime.timedelta(days=1)
        appointment_effect.duration_minutes = 60

        return appointment_effect.reschedule()
```

### Cancel Appointment

`cancel() → Effect`

Cancels an existing appointment and updates its status.

#### Attributes

| Attribute     | Type            | Description                             | Required |
| ------------- | --------------- | --------------------------------------- | -------- |
| `instance_id` | `UUID` or `str` | Identifier of the appointment to cancel | Yes      |

**Note**: `instance_id` must be a valid, existing Appointment whose current state allows cancellation. An appointment can only be cancelled when it is in the `BOOKED` or `REVERTED` state.

#### Example Usage

```python
from canvas_sdk.effects.note.appointment import Appointment
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        appointment_effect = Appointment(instance_id="existing-appointment-uuid")

        return appointment_effect.cancel()
```

### Revert Appointment

`revert() → Effect`

Reverts a cancelled, no-show, or checked-in appointment. The appointment's note returns to the `REVERTED` state, where the appointment can be checked in, cancelled, rescheduled, or marked as no-show.

#### Attributes

| Attribute     | Type            | Description                             | Required |
| ------------- | --------------- | --------------------------------------- | -------- |
| `instance_id` | `UUID` or `str` | Identifier of the appointment to revert | Yes      |

**Note**: `instance_id` must be a valid, existing Appointment whose current state allows reversion. An appointment can only be reverted when it is in the `CANCELLED`, `CONVERTED`, or `NOSHOW` state.

#### Example Usage

```python
from canvas_sdk.effects.note.appointment import Appointment
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        appointment_effect = Appointment(instance_id="existing-appointment-uuid")

        return appointment_effect.revert()
```

## Managing Appointment Labels

Canvas supports adding up to 3 labels per appointment for categorization and workflow automation. Labels can be managed programmatically using the appointment label effects.

For detailed documentation on appointment label management, see [Appointment Label Effects](/sdk/effect-appointment-labels/).

### Quick Example

```python?partial=true
from canvas_sdk.effects.note.appointment import AddAppointmentLabel, RemoveAppointmentLabel
from canvas_sdk.events import EventType
from canvas_sdk.handlers.base import BaseHandler

class MyHandler(BaseHandler):

    RESPONDS_TO = [EventType.Name(EventType.APPOINTMENT_LABEL_ADDED), EventType.Name(EventType.APPOINTMENT_LABEL_REMOVED)]

    def compute(self):
        # Add labels to an appointment
        add_effect = AddAppointmentLabel(
            appointment_id="appointment-uuid",
            labels={"URGENT", "FOLLOW_UP"}
        )
        
        # Remove labels from an appointment
        remove_effect = RemoveAppointmentLabel(
            appointment_id="appointment-uuid",
            labels={"CANCELLED"}
        )
        
        return [add_effect.apply(), remove_effect.apply()]
```

---

## Validation

All effects perform comprehensive validation before execution:

1. **Entity Existence**: Validates that referenced entities (patients, providers, practice locations, note types) exist in the system
2. **Type Compatibility**: Ensures note types are appropriate for the intended operation:
   - Visit notes cannot use `APPOINTMENT`, `SCHEDULE_EVENT`, `MESSAGE`, or `LETTER` note types
   - Schedule events must use `SCHEDULE_EVENT` note types
   - Appointments must use `ENCOUNTER` note types that are scheduleable
3. **Field Requirement Enforcement**: The system validates conditional field requirements based on note type configurations:
   - **Patient Association Requirements**: For note types with `is_patient_required=True`, the system enforces that a valid patient ID is provided. This is particularly important for schedule events that may or may not be associated with specific patients.
   - **Custom Description Validation**: When a note type has `allow_custom_title=False`, the system prevents custom descriptions from being added. This ensures adherence to standardized naming conventions for certain types of appointments and events.
   - **Required Field Validation**: All required fields are checked for proper values and formats before the effect is executed.
4. **Update Restrictions**: Certain fields cannot be modified after creation:
   - **Notes**: `patient_id` is immutable. `note_type_id` can change only as [Change a note's type](#change-a-notes-type) describes
   - **Appointments**: `patient_id` is immutable. After check-in, `appointment_note_type_id` accepts only the appointment's current type
   - **All Effects**: At least one field must be modified for an update operation to succeed

<br/>
<br/>
<br/>
