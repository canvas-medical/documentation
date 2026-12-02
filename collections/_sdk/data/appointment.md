---
title: "Appointment"
slug: "data-appointment"
excerpt: "Canvas SDK Appointment"
hidden: false
---

## Introduction

The `Appointment` model represents a single scheduled meeting from a patient, that may be in the future or past.

## Basic usage

To get an appointment by identifier, use the `get` method on the `Appointment` model manager:

```python
from canvas_sdk.v1.data.appointment import Appointment

appointment = Appointment.objects.get(id="f53626e4-0683-43ac-a1b7-c52815639ce2")
```

If you have a patient object, the appointments for a patient can be accessed with the `appointments` attribute on a `Patient` object:

```python
from canvas_sdk.v1.data.patient import Patient

patient = Patient.objects.get(id="1eed3ea2a8d546a1b681a2a45de1d790")
appointments = patient.appointments.all()
```

To get appointments part of a recurrence.
```python
from canvas_sdk.v1.data.appointment import Appointment

appointment = Appointment.objects.get(id="f53626e4-0683-43ac-a1b7-c52815639ce2")

# parent appointment
parent_appointment = appointment.parent_appointment

# children appointments
children = parent_appointment.children.all()
```

<!-- source: discussion #941 -->
## Getting the reason for visit

The reason for visit is recorded on the appointment's note, not on the `Appointment` itself. Read the note's [`ReasonForVisit`](/sdk/data-reason-for-visit/) records through its `reasons_for_visit` attribute. The Reason for Visit command has no commit step, so read the records directly rather than filtering for committed ones:

```python
from canvas_sdk.v1.data.appointment import Appointment

appointment = Appointment.objects.get(id="b80b1cdc-2e6a-4aca-90cc-ebc02e683f35")
if appointment.note:
    reasons = appointment.note.reasons_for_visit.all()
```

<!-- source: discussion #939 -->
## Detecting rescheduled appointments

What a reschedule looks like to a plugin depends on the operation used to move the appointment rather than on the surface the request came from. There are two shapes, and a plugin that needs to catch every reschedule has to handle both.

**Cancel and create** fires both [`APPOINTMENT_RESCHEDULED`](/sdk/events/#appointments) and `APPOINTMENT_CREATED`, each targeting the newly created appointment. The original appointment's status is set to cancelled, and the new appointment's `appointment_rescheduled_from` points back at it. This is what happens with:

- The reschedule flow in the provider UI.
- The reschedule flow in the patient portal.
- The [Appointment effect](/sdk/effect-notes/#reschedule-appointment)'s `reschedule()`.

Listen for `APPOINTMENT_RESCHEDULED` rather than handling `APPOINTMENT_CREATED` and filtering on `appointment_rescheduled_from`. The purpose-built event already draws that distinction.

**Update in place** fires only [`APPOINTMENT_UPDATED`](/sdk/events/#appointments). A single appointment record is modified, nothing is cancelled, no new appointment appears, and `APPOINTMENT_RESCHEDULED` does not fire even though the appointment moved to a different time. This is what happens with:

- The [Appointment effect](/sdk/effect-notes/#update-appointment)'s `update()` carrying a new `start_time`.
- A FHIR API appointment update, which changes the appointment's attributes to comply with FHIR.

The SDK can produce either shape, so which one your plugin sees depends on what the calling code chose. A plugin that has to catch every move of an appointment needs to handle both `APPOINTMENT_RESCHEDULED` and `APPOINTMENT_UPDATED`.

## Reading appointment reminders

Canvas records each reminder it sends, or tries to send, for an appointment as an [AppointmentReminder](#appointmentreminder). Read them through the appointment's `reminders` attribute, for example to find reminders that failed so your plugin can follow up another way:

```python
from canvas_sdk.v1.data.appointment import Appointment, AppointmentReminderStatus
from logger import log

appointment = Appointment.objects.get(id="f53626e4-0683-43ac-a1b7-c52815639ce2")

for reminder in appointment.reminders.filter(status=AppointmentReminderStatus.FAILED):
    log.info(f"Reminder to {reminder.phone_number or reminder.email} failed at {reminder.created}")
```

Canvas records one reminder for each channel it tries: `phone_number` is set for a text message, and `email` is set for an email. `status` is `None` while the send is in progress, and stays `None` if the attempt ended before Canvas recorded a result.

For telehealth appointments, Canvas also records the connection instructions it sends before the visit, and any resend from the note, as reminders. A reminder doesn't record which of these messages it was.

To find when and how far ahead Canvas sends reminders, and the text it adds to them, read the organization's [reminder settings](/sdk/data-organization/#organizationsetting).

## Filtering

Appointments can be filtered by any attribute that exists on the model.

Filtering for appointments is done with the `filter` method on the `Appointment` model manager.

### By attribute

Specify an attribute with `filter` to filter by that attribute:

```python
from canvas_sdk.v1.data.appointment import Appointment, AppointmentProgressStatus

appointments = Appointment.objects.filter(status=AppointmentProgressStatus.CONFIRMED)
```

### Filtering by External Identifiers

To query Appointments by external identifiers, the `external_identifiers` relation can be used with double-underscores to identify values stored on the [AppointmentExternalIdentifier](#appointmentexternalidentifier) model. For example:

```python
from canvas_sdk.v1.data.appointment import Appointment

appointment = Appointment.objects.filter(
    external_identifiers__system="COMPANY_IDENTIFIER",
    external_identifiers__value="ejNoTa5vKzoT9oSjg87MVB").first()
```

## Attributes

### Appointment

| Field Name                   | Type                                                              |
|------------------------------|-------------------------------------------------------------------|
| id                           | UUID                                                              |
| dbid                         | Integer                                                           |
| created                      | DateTime                                                          |
| modified                     | DateTime                                                          |
| entered_in_error             | [CanvasUser](/sdk/data-canvasuser)                                |
| patient                      | [Patient](/sdk/data-patient/#patient)                             |
| appointment_rescheduled_from | [Appointment](#appointment)                                       |
| parent_appointment           | [Appointment](#appointment)                                       |
| provider                     | [Staff](#/sdk/data-staff/#staff)                                  |
| start_time                   | DateTime                                                          |
| duration_minutes             | Integer                                                           |
| comment                      | String                                                            |
| note                         | [Note](/sdk/data-note/#note)                                      |
| note_type                    | [NoteType](/sdk/data-note/#notetype)                              |
| status                       | String                                                            |
| meeting_link                 | URL                                                               |
| telehealth_instructions_sent | Boolean                                                           |
| location                     | [PracticeLocation](#/sdk/data-practicelocation/#practicelocation) |
| description                  | String                                                            |
| external_identifiers         | [AppointmentExternalIdentifier](#appointmentexternalidentifier)[] |
| metadata                     | [AppointmentMetadata](#appointmentmetadata)[]                     |
| children                     | [Appointment](#appointment)[]                                     |
| appointment_rescheduled_to   | [Appointment](#appointment)[]                                     |
| labels                       | [TaskLabel](/sdk/data-task/#tasklabel)[]                          |
| scheduled_together           | [Appointment](#appointment)[]                                     |
| reminders                    | [AppointmentReminder](#appointmentreminder)[]                     |


### AppointmentExternalIdentifier

| Field Name      | Type                        |
|-----------------|-----------------------------|
| id              | UUID                        |
| dbid            | Integer                     |
| created         | DateTime                    |
| modified        | DateTime                    |
| use             | String                      |
| identifier_type | String                      |
| system          | String                      |
| value           | String                      |
| issued_date     | Date                        |
| expiration_date | Date                        |
| appointment     | [Appointment](#appointment) |

### AppointmentLabel

The join between an appointment and a [TaskLabel](/sdk/data-task/#tasklabel). Reach the labels on an appointment through its `labels` attribute rather than querying this model.

```python
from canvas_sdk.v1.data.appointment import Appointment

appointment = Appointment.objects.get(id="f53626e4-0683-43ac-a1b7-c52815639ce2")
label_names = [label.name for label in appointment.labels.all()]
```

| Field Name  | Type                                   |
|-------------|----------------------------------------|
| dbid        | Integer                                |
| appointment | [Appointment](#appointment)            |
| task_label  | [TaskLabel](/sdk/data-task/#tasklabel) |

### AppointmentScheduledTogether

An appointment's `scheduled_together` attribute holds the other appointments booked in the same request with the multi-provider scheduling workflow. Each appointment in the group lists all of the others, and it's empty for an appointment booked on its own:

```python
from canvas_sdk.v1.data.appointment import Appointment

appointment = Appointment.objects.get(id="f53626e4-0683-43ac-a1b7-c52815639ce2")
booked_with = appointment.scheduled_together.select_related("provider")
```

`AppointmentScheduledTogether` is the join behind it. Each row links one appointment to another appointment booked in the same request. Reach the group through the appointment's `scheduled_together` attribute rather than querying this model.

Canvas sets the group only when appointments are booked together with the multi-provider scheduling workflow, and nothing adds an appointment to an existing group later. The [Appointment effect](/sdk/effect-notes/#appointment-effect) and the FHIR [Appointment](/api/appointment/) create and update endpoints have no field for it. To put a second provider on a visit that's already booked, create another appointment for that provider with the same patient and time. The new appointment isn't linked to the first, and its `scheduled_together` is empty.

| Field Name       | Type                        |
|------------------|-----------------------------|
| dbid             | Integer                     |
| from_appointment | [Appointment](#appointment) |
| to_appointment   | [Appointment](#appointment) |

### AppointmentMetadata

| Field Name  | Type                        |
|-------------|-----------------------------|
| id          | UUID                        |
| dbid        | Integer                     |
| created     | DateTime                    |
| modified    | DateTime                    |
| appointment | [Appointment](#appointment) |
| key         | String                      |
| value       | String                      |

```python
from canvas_sdk.v1.data.appointment import Appointment
from logger import log

appointment_id = "f53626e4-0683-43ac-a1b7-c52815639ce2"
appointment = Appointment.objects.get(id=appointment_id)
appointment_metadata = appointment.metadata.all()

for metadata in appointment_metadata:
   log.info(f"Appointment metadata: {metadata.key}, {metadata.value}")
```

### AppointmentReminder

Unlike most models, `dbid` is a UUID rather than an integer. It holds the same value as `id`.

| Field Name   | Type                                                    |
|--------------|---------------------------------------------------------|
| dbid         | UUID                                                    |
| id           | UUID                                                    |
| created      | DateTime                                                |
| modified     | DateTime                                                |
| appointment  | [Appointment](#appointment)                             |
| phone_number | String                                                  |
| email        | String                                                  |
| status       | [AppointmentReminderStatus](#appointmentreminderstatus) |

## Enumeration types

### AppointmentReminderStatus

| Value  | Label             |
|--------|-------------------|
| sent   | Successfully sent |
| failed | Failed to send    |

<br/>
<br/>
<br/>
