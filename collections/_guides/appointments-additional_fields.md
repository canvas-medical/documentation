---
title: "How to add additional fields to the scheduling appointment fields"
guide_for:
- /sdk/events/
- /sdk/effects/
---

This guide explains how to add additional fields that will appear when scheduling an appointment. With this, you can define custom fields, and the information will be stored as appointments metadata.

## What you'll learn:

- Use the [`AppointmentMetadataCreateForm`](/sdk/appointment-metadata-create-form-effect) effect to display additional fields when scheduling an appointment.
- Use the [`FormField`](/sdk/appointment-metadata-create-form-effect/#formfield) class to create fields
- Block a booking based on the values entered in your fields

## Appointment Metadata Create form plugin

#### 1. FormField

To create the form, we need to specify which items will be included. For this, we use the [`FormField`](/sdk/appointment-metadata-create-form-effect/#formfield) class, where we can define our inputs and their attributes.

```python
from canvas_sdk.effects.appointments_metadata import FormField, InputType

FormField(
    key='state',
    label='State',
    type=InputType.TEXT,
    required=False,
    editable=True,
    value="CA"
),
```

#### 2. AppointmentMetadataCreateFormEffect

The next step is to add these fields to the effect so they can be used to build the form.

```python
from canvas_sdk.effects.appointments_metadata import AppointmentsMetadataCreateFormEffect, FormField, InputType

AppointmentsMetadataCreateFormEffect(form_fields=[
    FormField(
        key='state',
        label='State',
        type=InputType.TEXT,
        required=False,
        editable=True,
        value="CA"
    ),
    ...,
])
```

#### 3. The plugin

Here’s an example of a complete plugin showcasing the different input types.

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.appointments_metadata import AppointmentsMetadataCreateFormEffect, InputType, FormField
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler


# Inherit from BaseHandler to properly get registered for events
class Handler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.APPOINTMENT__FORM__GET_ADDITIONAL_FIELDS)

    def compute(self) -> list[Effect]:
        form = AppointmentsMetadataCreateFormEffect(form_fields=[
            FormField(
                key='state',
                label='State',
                type=InputType.TEXT,
                required=False,
                editable=True,
            ),
            FormField(
                key='occupation',
                label='Occupation',
                type=InputType.SELECT,
                required=False,
                editable=True,
                options=["Engineer", "Teacher", "Other"]
            )
        ])

        return [form.apply()]

```

#### 4. The Output

Below, you can see how it will appear in the app — these fields will be stored as appointments metadata.

<div style="max-width: 70%"><img style="max-width: 100%" src="/assets/images/appointments-additional-fields.png" alt="appointments-additional-fields" /></div>

#### 5. Validate field values before booking

To stop a booking based on what the user enters in your fields, add a handler for the [`APPOINTMENT__FORM__UPDATED`](/sdk/events/#appointment__form__updated) event. Canvas sends this event as the user fills in the scheduling form. The event's `selected_values["additional_fields"]` context holds one `{"key": ..., "values": ...}` entry for each of your fields. `key` is the `FormField` key, and `values` is the field's current value, or `""` when the field is empty.

Return an [`EventValidationError`](/sdk/effect-event-validation-error/) effect to disable the Book button. Its error messages appear as a tooltip on the button.

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.validation import EventValidationError
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler

SERVED_STATES = {"CA", "MI"}


class StateValidationHandler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.APPOINTMENT__FORM__UPDATED)

    def compute(self) -> list[Effect]:
        selected_values = self.event.context["selected_values"]
        fields = {
            field["key"]: field["values"]
            for field in selected_values["additional_fields"]
        }

        state = fields.get("state", "")
        # An empty field arrives as "", so wait until the user enters a state.
        if state and state not in SERVED_STATES:
            validation = EventValidationError()
            validation.add_error(f"We don't see patients in {state}.")
            return [validation.apply()]

        return []
```

If the user then enters a served state, your handler returns no error for the next `APPOINTMENT__FORM__UPDATED` event. The Book button is enabled again.
