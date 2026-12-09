---
title: "Note"
slug: "data-note"
excerpt: "Canvas SDK Note"
hidden: false
---

## Introduction

The `Note` model represents clinical notes that appear on a patient's chart. A `Note` can contain multiple [commands](/sdk/data-command).

## Basic usage

### Retrieve a specific note

To get a note by identifier, use the `get` method on the `Note` model manager:

```python
from canvas_sdk.v1.data.note import Note

note = Note.objects.get(id="89992c23-c298-4118-864a-26cb3e1ae822")
```

### Find all notes for a patient

If you have a patient object, the notes for a patient can be found using the `notes` attribute on the `Patient` instance:

```python
from canvas_sdk.v1.data.patient import Patient

patient = Patient.objects.get(id="fd2ecd87c26044a6a755287f296dd17f")
patient_notes = patient.notes.all()
```

### Retrieve the content of commands in a note

If you have a note object, the [commands](/sdk/data-command) for that note can be found using the `commands` attribute on the `Note` instance:

```python
from canvas_sdk.v1.data.note import Note

note = Note.objects.get(id="89992c23-c298-4118-864a-26cb3e1ae822")
note_commands = note.commands.all()
```

You can also filter commands by their state or other attributes:

```python
from canvas_sdk.v1.data.note import Note

note = Note.objects.get(id="89992c23-c298-4118-864a-26cb3e1ae822")

# Get only committed commands
committed_commands = note.commands.filter(state="committed")

# Get commands by schema_key (e.g., prescriptions)
prescriptions = note.commands.filter(schema_key="prescribe")
```

To access the content of a command, use the `data` attribute which contains a JSON object with the command's data:

```python
import json
from canvas_sdk.v1.data.note import Note

note = Note.objects.get(id="89992c23-c298-4118-864a-26cb3e1ae822")

for command in note.commands.all():
    # Get the command type
    command_type = command.schema_key

    # Get the command data as a dictionary
    command_data = command.data

    # Pretty print the command data
    print(f"Command Type: {command_type}")
    print(json.dumps(command_data, indent=2))
```

For more information about command types and their data structure, see the [Command](/sdk/data-command/) documentation.

### Retrieve educational materials for a note

Educational material shared through the Educational Material command is recorded on the note. If you have a note object, those records can be found using the `education_material` reverse relation:

```python
from canvas_sdk.v1.data.note import Note

note = Note.objects.get(id="89992c23-c298-4118-864a-26cb3e1ae822")
educational_materials = note.education_material.all()
```

### Understanding the note body structure

The `body` of a note is a JSON array that represents the structure and layout of the note. It intermixes text content with references to commands:

```python
import json
from canvas_sdk.v1.data.note import Note

note = Note.objects.get(id="89992c23-c298-4118-864a-26cb3e1ae822")

# The body is an array of objects
print(json.dumps(note.body, indent=2))
```

The body array contains these types of objects:

1. **Text objects**: Represent free-form text content
   ```json
   {"type": "text", "value": "Patient reports feeling better"}
   ```

2. **Command objects**: Reference commands with their metadata
   ```json
   {
     "type": "command",
     "value": "reasonForVisit",
     "data": {
       "command_uuid": "691123c4-6c7d-415b-880b-2beefab9f64a"
     }
   }
   ```

   `command_uuid` identifies the command and is present on every command object.
   It matches the `id` of the [Command](/sdk/data-command/) model. A command
   object on a note that has not yet moved to the [refactored body
   structure](/release-notes/note-v2-2026-09-15/) can also carry an `id`, holding
   the integer identifier of the record the command created. A note on the
   refactored structure never carries one, so read the
   [Command](/sdk/data-command/) through `command_uuid` and take
   `anchor_object` from it instead.

3. **Imported text objects**: Represent free-form text that a data import
   brought into the note
   ```json
   {"type": "text_import", "value": "Imported history of present illness"}
   ```

   Only a note that has not yet moved to the refactored body structure returns
   `text_import` objects. On a note that has moved, `body` returns these lines
   as text objects.

#### Querying on the body

`body` is computed on each access rather than stored in a column, because Canvas
assembles it from more than one column. That does not change the value you read,
but it does limit which query operations can name it:

| Operation                                              | Supported | Notes                                                                                              |
|--------------------------------------------------------|-----------|----------------------------------------------------------------------------------------------------|
| `Note.objects.filter(body=...)`                        | Yes       | Also `exclude()` and `get()`, and lookups nested inside a `Q` object                               |
| `Note.objects.only("body")`                            | Yes       | Loads every column the property reads, so building a body costs no further queries                 |
| `Note.objects.defer("body")`                           | Yes       | Defers all of them                                                                                 |
| `Note.objects.values("body")`, `values_list("body")`   | No        | Raises a `FieldError` telling you to use `only("body")`. No single column holds the value to return |
| `Note.objects.order_by("body")`                        | No        | Raises a `FieldError`                                                                              |
| `body` named through a relation                        | No        | For example `Appointment.objects.defer("note__body")` or `filter(note__body=...)`. Query `Note` itself instead |

{% include alert.html type="warning" content="Naming <code>body</code> through a relation stopped working in the <a href=\"/release-notes/1-348-0/\">September 8, 2026 release</a>. A queryset on another model that defers or filters <code>note__body</code> now raises an error. If you were deferring it to keep a large body out of a joined scan, query the notes you need separately with <code>Note.objects.defer(\"body\")</code>." %}

A `body` filter reads the column holding that note's body, and the two columns hold
different shapes: a legacy note holds an ordered list of lines, while a note on the
refactored structure holds an object keyed by line identifier. A filter written against one
shape matches no notes on the other, and returns no rows instead of raising.

So read the body from a note you already have, or filter notes by it, rather than trying
to select it as a value:

```python
from canvas_sdk.v1.data.note import Note

# Load only the columns the body needs.
notes = Note.objects.only("body").filter(patient__id="b80b1cdc2e6a4aca90ccebc02e683f35")
for note in notes:
    print(note.body)
```

#### Reading a note's commands

To work with the commands in a note, use the note's `commands` relation rather than walking `body`. It returns the note's [Command](/sdk/data-command/) records in a single query, the same way for every note:

```python
from canvas_sdk.v1.data.note import Note

note = Note.objects.get(id="89992c23-c298-4118-864a-26cb3e1ae822")

for command in note.commands.all():
    print(f"Command type: {command.schema_key}")
    print(f"Command data: {command.data}")
```

`commands` includes commands that were entered in error; leave them out with `note.commands.exclude(state="entered_in_error")`. It never includes [Private Notes commands](/sdk/data-command/#introduction), which only their author can see. Its results are not in the order the commands appear in the note. When order matters, take the order from `body`, whose command lines carry a `command_uuid` matching each command's `id`, and still load the commands in one query:

```python
from canvas_sdk.v1.data.note import Note

note = Note.objects.get(id="89992c23-c298-4118-864a-26cb3e1ae822")

commands = {str(command.id): command for command in note.commands.all()}
commands_in_order = [
    commands[line["data"]["command_uuid"]]
    for line in note.body
    if line.get("type") == "command" and line["data"]["command_uuid"] in commands
]
```

<!-- source: discussion #1022 -->
### Fetch command details from a command lifecycle event

When a command lifecycle event such as `LAB_ORDER_COMMAND__POST_COMMIT` fires, `self.target` contains the command's `id`. Use that ID to load the [`Command`](/sdk/data-command/) data record and read its `data` JSON — either to act on it inside the listener, or to expose it through a [`SimpleAPIRoute`](/sdk/handlers-simple-api-http/#simpleapiroute) endpoint your application can query later by command ID:

```python
import json
from http import HTTPStatus

from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import APIKeyCredentials, SimpleAPIRoute
from canvas_sdk.v1.data.command import Command


class CommandAPI(SimpleAPIRoute):
    PATH = "/routes/commands/<id>"

    def authenticate(self, credentials: APIKeyCredentials) -> bool:
        ...

    def get(self) -> list[Response | Effect]:
        command_id = self.request.path_params["id"]
        command = Command.objects.get(id=command_id)

        return [
            JSONResponse(json.dumps(command.data), status_code=HTTPStatus.OK)
        ]
```

Your application would then GET `https://<your-instance>.canvasmedical.com/plugin-io/api/<plugin_name>/routes/commands/<id>`.

### Retrieve the audit history for a note

The audit history for a note can be found using the [`NoteStateChangeEvent`](/sdk/data-note/#notestatechangeevent)
model. You can access this model directly or through the `state_history`
relation on the note object.

```python
from canvas_sdk.v1.data.note import Note, NoteStateChangeEvent

note = Note.objects.first()

# Use the state_history relation
option_1 = note.state_history.all()

# Use the note object to filter the QuerySet
option_2 = NoteStateChangeEvent.objects.filter(note=note)

# Use the note's UUID to filter the QuerySet, which joins to the note table
# where the note's dbid column is equal to the note_id column of the note
# state change event and the note's id column is equal to the note's UUID.
option_3 = NoteStateChangeEvent.objects.filter(note__id=note.id)

# Use the note's auto-increment database id to filter the QuerySet by the
# foreign key column without joining to the notes table.
option_4 = NoteStateChangeEvent.objects.filter(note_id=note.dbid)
```

In the above code sample, options 1, 2, and 4 produce identical SQL queries.

### Determine if a note is locked

To see if a note is presently locked, you can use the [`CurrentNoteStateEvent`](/sdk/data-note/#currentnotestateevent)
model to check if the current note state is 'Locked'. (See:
[NoteState](/sdk/data-note/#notestates) for an explanation of the different
note states you might encounter)

```python
from canvas_sdk.v1.data.note import Note, CurrentNoteStateEvent, NoteStates

note = Note.objects.first()

# You can retrieve the CurrentNoteStateEvent record for the note and check its
# state attribute.
if CurrentNoteStateEvent.objects.get(note=note).state == NoteStates.LOCKED:
    # This note is locked!
    pass

# You can skip retrieving the record by just checking if a
# CurrentNoteStateEvent record exists for that note with the state 'Locked'.
if CurrentNoteStateEvent.objects.filter(note=note, state=NoteStates.LOCKED).exists():
    # This note is locked!
    pass
```

<!-- source: discussion #1021 -->
### Retrieve the PDF of a locked or signed note

Finalizing a note captures it as a PDF showing the note at that moment. A note type that does not require a signature is captured when the note is locked, and a note type with `is_sig_required` set is captured when the note is signed. The file is stored on a [DocumentReference](/sdk/data-document-reference/#the-related-object) pointing back at the [NoteStateChangeEvent](/sdk/data-note/#notestatechangeevent) that recorded the lock or signature, so you reach it through the note's state history rather than from the note itself.

{% include alert.html type="info" content="Only notes whose note type has a <a href='/sdk/data-note/#notetypecategories'>category</a> of <code>ENCOUNTER</code>, <code>INPATIENT</code>, or <code>REVIEW</code> are captured this way; notes in any other category have no PDF. A note can be finalized more than once. Each time captures its own PDF and Canvas supersedes the earlier ones, so filter on <code>CURRENT</code> for the version that is in force, or drop the status filter to see every captured version." %}

#### Look up a note's PDF

Resolve the [ContentType](/sdk/data-content-type/) at runtime from its stable `app_label` and `model` rather than hardcoding the per-environment `dbid`, and match `object_id` against the `dbid` of the note's lock and signature events:

```python
from canvas_sdk.v1.data import ContentType, DocumentReference, DocumentReferenceStatus
from canvas_sdk.v1.data.note import Note, NoteStates

note = Note.objects.get(id="d2194110-5c9a-4842-8733-ef09ea5ead11")

finalized_events = note.state_history.filter(state__in=[NoteStates.LOCKED, NoteStates.SIGNED])

content_type = ContentType.objects.filter(
    app_label="api", model="notestatechangeevent"
).first()

document = DocumentReference.objects.filter(
    content_type=content_type,
    object_id__in=[event.dbid for event in finalized_events],
    status=DocumentReferenceStatus.CURRENT,
).first()

url = document.document_url if document else None
```

#### React when a PDF is captured

The PDF is generated in the background after the note is locked or signed, so it does not exist yet when the state change itself fires. Listen for [`DOCUMENT_REFERENCE_CREATED`](/sdk/events/#document-references) instead. Canvas creates the note's DocumentReference once the PDF is ready, with `related_object` already pointing at the lock or signature event, so `document_url` can be read straight away:

```python
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.v1.data import DocumentReference
from canvas_sdk.v1.data.note import NoteStateChangeEvent
from logger import log


class NotePdfCaptured(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.DOCUMENT_REFERENCE_CREATED)

    def compute(self):
        document = DocumentReference.objects.get(id=self.event.target.id)
        state_change = document.related_object
        if not isinstance(state_change, NoteStateChangeEvent):
            return []  # a document reference that is not a note PDF

        log.info(f"Note {state_change.note.id} PDF: {document.document_url}")
        return []
```

`document_url` is a presigned link that expires after an hour. To export the PDF to an external system, either fetch the file within that window, or send only the note ID and let your application request a fresh link later through a [SimpleAPI](/sdk/handlers-simple-api-http/) endpoint you stand up in Canvas.

<!-- source: discussion #1533 -->
### Determine if a note is signed

For note types where `is_sig_required` is `True`, the terminal state is `SGN` (Signed) rather than `LKD` (Locked). To check whether a note is currently signed, retrieve its [`CurrentNoteStateEvent`](/sdk/data-note/#currentnotestateevent) and compare against `NoteStates.SIGNED`:

```python
from canvas_sdk.v1.data.note import Note, CurrentNoteStateEvent, NoteStates

note = Note.objects.get(id="89992c23-c298-4118-864a-26cb3e1ae822")
current_state = CurrentNoteStateEvent.objects.filter(note=note).first()
is_signed = current_state is not None and current_state.state == NoteStates.SIGNED
```

Because a note can be signed, amended, and re-signed, the full state history lives in [`NoteStateChangeEvent`](/sdk/data-note/#notestatechangeevent). To get the signer and the timestamp of the most recent signature, query for the latest `SGN` event and read its `originator` (the [`CanvasUser`](/sdk/data-canvasuser) who signed) and `created` timestamp:

```python?partial=true
from canvas_sdk.v1.data.note import NoteStateChangeEvent, NoteStates

# `note` is the Note from the previous example
sign_event = NoteStateChangeEvent.objects.filter(
    note=note,
    state=NoteStates.SIGNED,
).order_by("-created").first()

if sign_event:
    signed_at = sign_event.created
    signed_by = sign_event.originator  # CanvasUser who signed
```

#### Locked versus signed when counting finalized notes

When an export or report has to decide which notes count as signed, keep these points in mind:

- **Whether a note can be signed depends on its note type version.** Read [`is_sig_required`](/sdk/data-note/#notetype) from `note.note_type_version`, not from the current version of the note type. Canvas offers the `Sign` transition only when that version has `is_sig_required` set. A note that can be locked on a version without that requirement ends at `LKD` (Locked), and usually has no `SGN` events. The exception is the backfill described below. Message, letter, data, and search notes are never locked. C-CDA notes are locked when their import is confirmed, and are never signed.
- **Signing always follows a lock.** `SGN` is reachable only from `LKD` or `SGN`. Ordered by `created` and then `id`, a signed note's history shows an `LKD` event followed by an `SGN` event. Order by `id` as well as `created`, because a backfilled `SGN` event has the same `created` timestamp as its lock. A note whose type requires a signature can still be left at `LKD`, because locking and signing are separate transitions. That happens when someone locks it without signing, or when a plugin issues [`lock()`](/sdk/effect-notes/#lock) without [`sign()`](/sdk/effect-notes/#sign).
- **Discharging an inpatient note records several events.** Discharge records `DSC` (Discharged), then `LKD`, then `SGN` when the note type version requires a signature. Notes discharged before Canvas began recording that `SGN` event, in late August 2026, end at `LKD` unless someone signed them later.
- **The "only the note's provider" setting doesn't change what counts as signed.** With `RESTRICT_NOTE_SIGNING_TO_PROVIDER` on, the UI labels the Lock action "Sign Note", but that action still records `LKD`, not `SGN`. The setting doesn't turn a lock into a signature, and it doesn't require a sign after a lock.
- **Notes finalized before the Signed state existed are handled differently depending on that setting.** The release that added `SGN` and `is_sig_required` treated existing data like this:
  - On instances where `RESTRICT_NOTE_SIGNING_TO_PROVIDER` was on, every note type got `is_sig_required` based on its category, and schedule-event note types don't require a signature. Every earlier `LKD` event got a matching `SGN` event with the lock's originator and timestamp. Message, letter, C-CDA, data, and search notes were skipped. That includes schedule-event notes, so they can have `SGN` events even though their note type version doesn't require a signature.
  - On instances where it was off, each existing note type other than schedule events was retired and replaced with a new version. The new version has `is_sig_required` set to `True` when the note type is billable and isn't a letter, message, C-CDA, data, or search note type. Notes created before then still point to the retired version, which has `is_sig_required` set to null. Those notes end at `LKD` and can't be signed.
  - On instances where it was off and the `migrations:skip_notetype_sig_required` switch was on, the note types weren't retired or replaced. They kept `is_sig_required` set to null, so notes on them end at `LKD`.

So you can't treat `LKD` as a signature across the board, and you can't count `SGN` events either. Amending a signed note moves it back to `ULK` (Unlocked). A note that was amended and relocked but not signed again still has its earlier `SGN` event, and one note can have several `SGN` events. Count notes, not events: either notes whose current state is `SGN`, or notes with an `SGN` event after their latest `LKD` event. For older notes on a version without a signature requirement, `LKD` is the final state Canvas recorded.

{% include alert.html type="info" content="The PDF reached here through <code>DocumentReference</code> (<code>document_url</code>) is one of the consumer-read copies described under <a href=\"/sdk/data-note/#notestatechangeevent\">NoteStateChangeEvent</a>. On an instance with the exclusion setting enabled, the PDF omits entered-in-error commands — see that section." %}

### Find all open notes

You can find all open notes by retrieving the note records with a current
state which indicates it can be edited. (See list below)

```python
from canvas_sdk.v1.data.note import Note, CurrentNoteStateEvent, NoteStates

open_note_states = [
    NoteStates.NEW,
    NoteStates.PUSHED,
    NoteStates.CONVERTED,
    NoteStates.UNLOCKED,
    NoteStates.RESTORED,
    NoteStates.UNDELETED,
]

# This will execute one query per CurrentNoteStateEvent object returned
open_notes_via_list_comprehension = [event.note for event in CurrentNoteStateEvent.objects.filter(state__in=open_note_states)]

# This will always execute two queries: one to find the note ids of open
# notes, and a second query to fetch the note records by the ids returned in the
# first query
open_note_ids = CurrentNoteStateEvent.objects.filter(state__in=open_note_states).values_list('note_id', flat=True)
open_notes_via_multiple_queries = Note.objects.filter(dbid__in=open_note_ids)
```

### Get the current state of a given note

To get a note's current state, retrieve its
[`CurrentNoteStateEvent`](/sdk/data-note/#currentnotestateevent) and check the
`state` attribute. If you are trying to assess if the current note state represents
that note as being editable, you can call the `editable()` method on the
`CurrentNoteStateEvent` object.

```python
from canvas_sdk.v1.data.note import Note, CurrentNoteStateEvent

note = Note.objects.first()

current_note_state = CurrentNoteStateEvent.objects.get(note=note).state
is_editable = current_note_state.editable()
```

### Get the current claim of a given note

You can retrieve the current claim using the method `get_claim()` presented in the Note object.

```python
from canvas_sdk.v1.data.note import Note

note = Note.objects.first()
claim = note.get_claim()

```

### Get the NoteType of a given note

<!-- source: discussion #1150 -->
A note's type is available through its `note_type_version` attribute, which returns the related [NoteType](#notetype) object:

```python
from canvas_sdk.v1.data.note import Note

note = Note.objects.get(id="89992c23-c298-4118-864a-26cb3e1ae822")

# Get the note type name (e.g., "Office Visit")
note_type_name = note.note_type_version.name

# Access other note type attributes
note_type_display = note.note_type_version.display
note_type_code = note.note_type_version.code
note_type_system = note.note_type_version.system
```

### Find the contacts who took part in a note

A note's `participants` are the patient's contacts who took part in it. Each `NoteParticipant` links to one of the patient's current [contacts](/sdk/data-patient/#patientcontactperson):

```python
from canvas_sdk.v1.data.note import Note
from logger import log

note = Note.objects.get(id="89992c23-c298-4118-864a-26cb3e1ae822")

for participant in note.participants.select_related("patient_contact_person"):
    log.info(f"Participant: {participant.patient_contact_person.name}")
```

## Filtering

### By attribute

Notes can also be filtered by attribute. For example, to get all notes for a patient where the `datetime_of_service` is after a certain date, the following code can be used:

```python
import arrow

from canvas_sdk.v1.data.note import Note
from canvas_sdk.v1.data.patient import Patient

patient = Patient.objects.get(id="fd2ecd87c26044a6a755287f296dd17f")
recent_notes = Note.objects.filter(
    patient=patient,
    datetime_of_service__gte=arrow.now().shift(weeks=-3).datetime
)
```

The `NoteType` model can also be used to find notes by type.

```python
from canvas_sdk.v1.data.note import Note
from canvas_sdk.v1.data.note import NoteType
from canvas_sdk.v1.data.patient import Patient

note_type = NoteType.objects.get(name="Office visit")
patient = Patient.objects.get(id="fd2ecd87c26044a6a755287f296dd17f")
patient_office_visits = Note.objects.filter(patient=patient, note_type_version=note_type)
```

## Attributes

### Note

| Field Name          | Type                                   | Notes                                                                                                                                                                                                |
|---------------------|----------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| id                  | UUID                                   |                                                                                                                                                                                                      |
| dbid                | Integer                                |                                                                                                                                                                                                      |
| created             | DateTime                               |                                                                                                                                                                                                      |
| modified            | DateTime                               |                                                                                                                                                                                                      |
| patient             | [Patient](/sdk/data-patient/#patient)  |                                                                                                                                                                                                      |
| note_type_version   | [NoteType](#notetype)                  |                                                                                                                                                                                                      |
| title               | String                                 |                                                                                                                                                                                                      |
| body                | JSON (computed)                        | Array of objects representing the note structure. Each object has a `type` (either `"text"` or `"command"`) and a `value`. Command objects also carry a `data` field holding `command_uuid` (matching the Command `id`); older notes may additionally include an integer `id`. See [Understanding the note body structure](#understanding-the-note-body-structure). |
| originator          | [CanvasUser](/sdk/data-canvasuser)     |                                                                                                                                                                                                      |
| provider            | [Staff](/sdk/data-staff/#staff)        |                                                                                                                                                                                                      |
| supervising_provider | [Staff](/sdk/data-staff/#staff)       | The note's supervising provider, if one has been set                                                                                                                                                 |
| last_modified_by_staff | [Staff](/sdk/data-staff/#staff)      | The staff member who last edited the note or changed its state, such as locking or signing it. In the [revamped note](/product-updates/note-revamp/), editing a command doesn't change this field. When a plugin effect updates the note or changes its state, this is the staff member who triggered the effect, or Canvas Bot if no user triggered it. |
| checksum            | String                                 |                                                                                                                                                                                                      |
| billing_note        | String                                 |                                                                                                                                                                                                      |
| related_data        | JSON                                   | Can contain one key, `roomNumber`, if the Note is an inpatient stay.                                                                                                                                 |
| datetime_of_service | DateTime                               |                                                                                                                                                                                                      |
| place_of_service    | String                                 |                                                                                                                                                                                                      |
| encounter           | [Encounter](/sdk/data-encounter)       |                                                                                                                                                                                                      |
| inpatient_stay      | [InpatientStay](/sdk/data-inpatient-stay/#inpatientstay) | The inpatient stay the note was written during, as a rounding note (nullable) |
| location            | [PracticeLocation](/sdk/data-practicelocation/#practicelocation) | The practice location associated with the note                                                                                                                             |
| commands            | QuerySet[[Command](/sdk/data-command)] | All commands associated with this note                                                                                                                                                               |
| clipboards          | QuerySet[[Clipboard](/sdk/data-clipboard/#clipboard)] | All clipboard commands recorded on this note                                                                                                                                          |
| custom_commands     | QuerySet[[CustomCommand](/sdk/data-custom-command/#customcommand)] | All custom commands recorded on this note                                                                                                                  |
| note_tasks          | QuerySet[[NoteTask](/sdk/data-task)]   | All tasks associated with this note                                                                                                                                                                  |
| metadata            | QuerySet[[NoteMetadata](#notemetadata)] | All metadata key-value pairs associated with this note                                                                                                                                              |
| lab_reviews            | QuerySet[[LabReview](/sdk/data-labs/#labreview)] | All lab reviews associated with this note                                                                                                                                              |
| imaging_reviews            | QuerySet[[ImagingReview](/sdk/data-imaging/#imagingreview)] | All imaging reviews associated with this note                                                                                                                                              |
| referral_reviews            | QuerySet[[ReferralReview](/sdk/data-referral/#referralreview)] | All referral reviews associated with this note                                                                                                                                              |
| chart_section_reviews       | QuerySet[[ChartSectionReview](/sdk/data-chart-section-review/#chartsectionreview)] | All chart section reviews associated with this note                                                                                                                   |
| visual_exam_findings        | QuerySet[[VisualExamFinding](/sdk/data-visual-exam-finding/#visualexamfinding)] | All visual exam findings associated with this note                                                                                                                       |
| state_history       | QuerySet[[NoteStateChangeEvent](#notestatechangeevent)] | The note's state-change audit history                                                                                                                                       |
| action_events       | QuerySet[[NoteActionEvent](/sdk/data-fax/#noteactionevent)] | Faxes of this note, with their [delivery status](/sdk/data-fax/#delivery-status) |
| current_state       | [CurrentNoteStateEvent](#currentnotestateevent) | The note's current state event                                                                                                                                                      |
| assessments         | QuerySet[[Assessment](/sdk/data-assessment/#assessment)] | All assessments associated with this note                                                                                                                                  |
| goals               | QuerySet[[Goal](/sdk/data-goal/#goal)] | All goals associated with this note                                                                                                                                                          |
| updategoals         | QuerySet[[UpdateGoal](/sdk/data-goal/#updategoal)] | All goal updates and closures recorded on this note                                                                                                                          |
| instructions        | QuerySet[[Instruction](/sdk/data-instruction/#instruction)] | All instructions associated with this note                                                                                                                              |
| consolidated_immunizations | QuerySet[[ConsolidatedImmunization](/sdk/data-immunization/#consolidatedimmunization)] | All immunizations and immunization statements recorded on this note, in one list |
| participants        | QuerySet[[NoteParticipant](#noteparticipant)] | The patient's contacts who took part in this note |
| immunizations       | QuerySet[[Immunization](/sdk/data-immunization/#immunization)] | All immunizations associated with this note                                                                                                                           |
| claims              | QuerySet[[Claim](/sdk/data-claim/#claim)] | All claims associated with this note (see the `get_claim()` method)                                                                                                                       |
| letter              | [Letter](/sdk/data-letter/#letter) | The letter associated with this note, if any                                                                                                                                                        |
| referral_set        | QuerySet[[Referral](/sdk/data-referral/#referral)] | All referrals associated with this note                                                                                                                                            |
| laborder_set        | QuerySet[[LabOrder](/sdk/data-labs/#laborder)] | All lab orders associated with this note                                                                                                                                                |
| appointment_set     | QuerySet[[Appointment](/sdk/data-appointment/#appointment)] | All appointments associated with this note                                                                                                                              |
| education_material  | QuerySet[[EducationalMaterial](/sdk/data-educational-material/#educationalmaterial)] | All educational materials recorded on this note                                                                                                                        |
| procedures          | QuerySet[[Procedure](/sdk/data-procedure/#procedure)] | All procedures recorded on this note                                                                                                                                                 |
| family_histories    | QuerySet[[FamilyHistory](/sdk/data-family-history/#familyhistory)] | All family history records recorded on this note                                                                                                        |
| plans               | QuerySet[[Plan](/sdk/data-plan/#plan)] | All plans recorded on this note |
| dme_orders          | QuerySet[[DmeOrder](/sdk/data-dme/#dmeorder)] | All Order DME commands signed on this note |
| follow_ups          | QuerySet[[FollowUp](/sdk/data-follow-up/#followup)] | All follow-ups recorded on this note |
| reasons_for_visit   | QuerySet[[ReasonForVisit](/sdk/data-reason-for-visit/#reasonforvisit)] | All reasons for visit recorded on this note |
| assessed_coding_gaps | QuerySet[[AssessCodingGapEvent](/sdk/data-coding-gap-event/#assesscodinggapevent)] | All coding gaps assessed on this note |
| assessed_detected_issues | QuerySet[[ValidateCodingGapEvent](/sdk/data-coding-gap-event/#validatecodinggapevent)] | All coding gaps validated on this note |
| created_detected_issues | QuerySet[[CreateCodingGapEvent](/sdk/data-coding-gap-event/#createcodinggapevent)] | All coding gaps created on this note |
| deferred_detected_issues | QuerySet[[DeferCodingGapEvent](/sdk/data-coding-gap-event/#defercodinggapevent)] | All coding gaps deferred on this note |
| removed_allergies   | QuerySet[[RemoveAllergyEvent](/sdk/data-remove-allergy-event/#removeallergyevent)] | All allergies removed on this note |
| removed_past_medical_history | QuerySet[[RemovePastMedicalHistoryEvent](/sdk/data-remove-past-medical-history-event/#removepastmedicalhistoryevent)] | All past medical history entries removed on this note |
| resolved_conditions | QuerySet[[ResolveConditionEvent](/sdk/data-resolve-condition-event/#resolveconditionevent)] | All conditions resolved on this note |
| histories_of_present_illness | QuerySet[[HistoryOfPresentIllness](/sdk/data-history-present-illness/#historyofpresentillness)] | All histories of present illness recorded on this note                                                        |
| vital_sign_readings | QuerySet[[VitalSignReading](/sdk/data-vital-sign-reading/#vitalsignreading)] | All vital sign readings recorded on this note                                                                                             |
| cancel_prescriptions | QuerySet[[CancelPrescription](/sdk/data-cancel-prescription/#cancelprescription)] | All prescription cancellations recorded on this note |
| prescription_change_requests | QuerySet[[PrescriptionChangeRequest](/sdk/data-prescription-change-request/#prescriptionchangerequest)] | All pharmacy change requests recorded on this note |
| prescription_change_responses | QuerySet[[PrescriptionChangeResponse](/sdk/data-prescription-change-response/#prescriptionchangeresponse)] | All responses to change requests recorded on this note |

### NoteType

| Field Name                                  | Type                                               |
| ------------------------------------------- | -------------------------------------------------- |
| id                                          | UUID                                               |
| dbid                                        | Integer                                            |
| created                                     | DateTime                                           |
| modified                                    | DateTime                                           |
| system                                      | String                                             |
| version                                     | String                                             |
| code                                        | String                                             |
| display                                     | String                                             |
| user_selected                               | Boolean                                            |
| name                                        | String                                             |
| icon                                        | String                                             |
| category                                    | [NoteTypeCategories](#notetypecategories)          |
| rank                                        | Integer                                            |
| is_default_appointment_type                 | Boolean                                            |
| is_scheduleable                             | Boolean                                            |
| is_telehealth                               | Boolean                                            |
| is_billable                                 | Boolean                                            |
| defer_place_of_service_to_practice_location | Boolean                                            |
| available_places_of_service                 | Array[[PracticeLocationPOS](#practicelocationpos)] |
| default_place_of_service                    | [PracticeLocationPOS](#practicelocationpos)        |
| is_system_managed                           | Boolean                                            |
| is_visible                                  | Boolean                                            |
| is_active                                   | Boolean                                            |
| unique_identifier                           | UUID                                               |
| deprecated_at                               | DateTime                                           |
| is_patient_required                         | Boolean                                            |
| allow_custom_title                          | Boolean                                            |
| is_scheduleable_via_patient_portal          | Boolean                                            |
| online_duration                             | Integer                                            |
| is_sig_required                             | Boolean                                            |
| notes                                       | QuerySet[[Note](#note)]                            |
| appointments                                | QuerySet[[Appointment](/sdk/data-appointment/#appointment)] |
| possible_durations                          | QuerySet[[ScheduleDuration](#scheduleduration)]    |

`possible_durations` holds the durations an administrator configured for this note type. Canvas offers them as options when a user selects the note type while scheduling. Each `duration` is a `datetime.timedelta`:

```python
from canvas_sdk.v1.data import NoteType

note_type = NoteType.objects.get(id="5f8d3c2a-1b4e-4a7f-9c6d-2e8b0a1f3d57")
minutes = [
    int(option.duration.total_seconds() // 60)
    for option in note_type.possible_durations.order_by("duration")
]
```

### ScheduleDuration

A length of time offered when scheduling appointments or schedule events. Reach the note types that offer a duration through its `note_types` attribute.

| Field Name                     | Type                                  |
| ------------------------------ | ------------------------------------- |
| dbid                           | Integer                               |
| created                        | DateTime                              |
| modified                       | DateTime                              |
| duration                       | Duration (`datetime.timedelta`)       |
| is_appointment_duration_option | Boolean                               |
| note_types                     | QuerySet[[NoteType](#notetype)]       |

### NoteTypePossibleDuration

The join between a [NoteType](#notetype) and a [ScheduleDuration](#scheduleduration). Reach the durations through the note type's `possible_durations` attribute rather than querying this model.

```python
from canvas_sdk.v1.data.note import NoteType

note_type = NoteType.objects.get(id="b5a0c1d2-e3f4-5678-9abc-def012345678")
durations = [option.duration for option in note_type.possible_durations.order_by("duration")]
```

| Field Name        | Type                                  |
| ----------------- | ------------------------------------- |
| dbid              | Integer                               |
| note_type         | [NoteType](#notetype)                 |
| schedule_duration | [ScheduleDuration](#scheduleduration) |

### NoteMetadata

| Field Name | Type              |
|------------|-------------------|
| id         | UUID              |
| dbid       | Integer           |
| created    | DateTime          |
| modified   | DateTime          |
| note       | [Note](#note)     |
| key        | String            |
| value      | String            |

```python
from canvas_sdk.v1.data.note import Note
from logger import log

note_id = "89992c23-c298-4118-864a-26cb3e1ae822"
note = Note.objects.get(id=note_id)
note_metadata = note.metadata.all()

for metadata in note_metadata:
   log.info(f"Note metadata: {metadata.key}, {metadata.value}")
```

### NoteStateChangeEvent

| Field Name          | Type                                    |
| ------------------- | --------------------------------------- |
| id                  | UUID                                    |
| dbid                | Integer                                 |
| created             | DateTime                                |
| modified            | DateTime                                |
| note                | [Note](/sdk/data-note/)                 |
| originator          | [CanvasUser](/sdk/data-canvasuser)      |
| state               | [NoteState](/sdk/data-note/#notestates) |
| note_state_document | String                                  |
| note_state_html     | String                                  |

{% include alert.html type="info" content="The <code>note_state_document</code> and <code>note_state_html</code> fields hold the snapshot captured when a note is locked. The FHIR <code>DocumentReference</code> PDF content is copied from <code>note_state_document</code> at that same time, so all three are the copies consumers read. By default they include commands that were entered in error, which appear struck through in <code>note_state_html</code> as <code>Entered in Error/Removed on …</code> entries. When Canvas Support enables the opt-in setting (<code>EXCLUDE_ENTERED_IN_ERROR_FROM_NOTE_DOCUMENTS</code>, off by default) on an instance, these read copies instead omit entered-in-error commands — the field names and the <code>DocumentReference</code> schema are unchanged, only each copy's content differs. The full audit copy that keeps entered-in-error commands remains available from the note-footer PDF link served by <code>/api/NoteStateChangeEventDocument/{id}.pdf</code>." %}

### CurrentNoteStateEvent

| Field Name | Type                                    |
| ---------- | --------------------------------------- |
| id         | UUID                                    |
| dbid       | Integer                                 |
| state      | [NoteState](/sdk/data-note/#notestates) |
| note       | [Note](/sdk/data-note/)                 |

### NoteParticipant

| Field Name             | Type                                                          |
| ---------------------- | ------------------------------------------------------------- |
| id                     | UUID                                                          |
| dbid                   | Integer                                                       |
| note                   | [Note](#note)                                                 |
| patient_contact_person | [PatientContactPerson](/sdk/data-patient/#patientcontactperson) |

## Enumeration types

### NoteStates

| Value | Description            | Notes                      |
| ----- | ---------------------- | -------------------------- |
| NEW   | Created                |                            |
| PSH   | Pushed the charges for |                            |
| LKD   | Locked                 |                            |
| ULK   | Unlocked               |                            |
| DLT   | Deleted                |                            |
| RLK   | Relocked               |                            |
| RST   | Restored               |                            |
| RCL   | Recalled               |                            |
| UND   | Undeleted              |                            |
| DSC   | Discharged             |                            |
| SGN   | Signed                 | Used when the note type's `is_sig_required` is True |
| SCH   | Scheduling             | Used in appointment notes  |
| BKD   | Booked                 | Used in appointment notes  |
| CVD   | Converted              | Used in appointment notes  |
| CLD   | Canceled               | Used in appointment notes  |
| NSW   | No show                | Used in appointment notes  |
| RVT   | Reverted               | Used in appointment notes  |
| CNF   | Confirmed              | Used for CCDA import notes |

### NoteTypeCategories

| Value          | Description          |
| -------------- | -------------------- |
| message        | Message              |
| letter         | Letter               |
| inpatient      | Inpatient Visit Note |
| review         | Chart Review Note    |
| encounter      | Encounter Note       |
| appointment    | Appointment Note     |
| task           | Task                 |
| data           | Data                 |
| ccda           | C-CDA                |
| schedule_event | Schedule Event       |

### PracticeLocationPOS

| Value | Description                                              |
| ----- | -------------------------------------------------------- |
| 01    | Pharmacy                                                 |
| 02    | Telehealth                                               |
| 03    | Education Facility                                       |
| 04    | Homeless Shelter                                         |
| 09    | Prison                                                   |
| 10    | Telehealth in Patient's Home                             |
| 11    | Office                                                   |
| 12    | Home                                                     |
| 13    | Asssisted Living Facility                                |
| 14    | Group Home                                               |
| 15    | Mobile Unit                                              |
| 17    | Walk-In Retail Health Clinic                             |
| 19    | Off-Campus Outpatient Hospital                           |
| 20    | Urgent Care Facility                                     |
| 21    | Inpatient Hospital                                       |
| 22    | On-Campus Outpatient Hospital                            |
| 23    | Emergency Room Hospital                                  |
| 24    | Ambulatory Surgery Center                                |
| 25    | Birthing Center                                          |
| 26    | Military Treatment Facility                              |
| 27    | Outreach Site / Street                                   |
| 31    | Skilled Nursing Facility                                 |
| 32    | Nursing Facility                                         |
| 33    | Custodial Care Facility                                  |
| 34    | Hospice                                                  |
| 41    | Ambulance Land                                           |
| 42    | Ambulance Air or Water                                   |
| 49    | Independent Clinic                                       |
| 50    | Federally Qualified Health Center                        |
| 51    | Inpatient Psychiatric Facility                           |
| 52    | Inpatient Psychiatric Facility - Partial Hospitalization |
| 53    | Community Mental Health Center                           |
| 54    | Intermediate Care Facility for Mentally Retarded         |
| 55    | Residential Substance Abuse Treatment Facility           |
| 56    | Psychiatric Residential Treatment Center                 |
| 57    | Non-Residential Substance Abuse Treatment Facility       |
| 60    | Mass Immunization Center                                 |
| 61    | Inpatient Rehabilitation Facility                        |
| 62    | Outpatient Rehabilitation Facility                       |
| 65    | End-Stage Renal Disease Treatment Facility               |
| 71    | State or Local Public Health Clinic                      |
| 72    | Rural Health Clinic                                      |
| 81    | Independent Laboratory                                   |
| 99    | Other Place of Service                                   |
