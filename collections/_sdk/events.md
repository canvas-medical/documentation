---
title: "Events"
---

**What is an Event?**

An event is an occurrence of an action that happens within Canvas. For example, a patient being prescribed a medication, a user searching for a condition or an appointment being created are all examples of events.

**Why should I use them?**

By writing plugins that respond to events, plugin code is notified and can react to events that occur in Canvas. This enables plugin authors to create custom workflows whenever a relevant event takes place, such as making a POST request to a webhook.

**How do I use them?**

To make plugin code react to an event, you can add the event types listed below into the `RESPONDS_TO` list of a plugin that inherits from `BaseHandler`. For example:

```python
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler

class MyHandler(BaseHandler):
    RESPONDS_TO = [EventType.Name(EventType.ALLERGY_INTOLERANCE_CREATED)]

    def compute(self):
        ...
```

The plugin author can enter custom workflow code into the `compute` method that will execute every time an Allergy Intolerance is created in Canvas.

For more information on writing plugins, see the guide [here](/guides/your-first-plugin/).

<!-- source: discussion #1420 -->
{% include alert.html type="info" content="A handler's <code>compute</code> method runs only for the events listed in its <code>RESPONDS_TO</code>, which can be a single event name or a list. A handler with no <code>RESPONDS_TO</code>, or one that leaves out the event you expect, installs and enables without error but never runs. If <code>compute</code> never fires, check that <code>RESPONDS_TO</code> names the right event." %}

<!-- source: discussion #433 -->
### Sending outbound webhooks

A common pattern is to send an outbound webhook to a third-party system when something changes in Canvas. To do this, write a handler that responds to the relevant events, builds a custom payload, and sends it to your external URL (see [making HTTP requests](/sdk/utils/#post)). You have full control over the payload shape. The event itself typically gives you the entity id and patient id; use the [data modules](/sdk/data/) to enrich the payload with additional details — for example, retrieve a patient's email address from a [`PatientContactPoint`](/sdk/data-patient/#patientcontactpoint). Store the destination URL as a plugin [secret](/sdk/secrets/) rather than hard-coding it.

<!-- source: discussion #1561 -->
For firewall allowlisting, outbound events (such as note state change webhooks) are sent from one of three static source IP addresses:

- `52.70.89.15`
- `54.86.133.235`
- `34.197.78.70`

## Event Actor

The actor is the user that initiated the event. It can be accessed within the compute method of the plugin by `self.event.actor`.
For side-effect events or automated events where the action cannot be attributed to a specific user, the actor may be absent.

The actor is available in the following contexts:

- [**SimpleAPI**](/sdk/handlers-simple-api/) handlers — HTTP and WebSocket requests
- [**Action button**](/sdk/handlers-action-buttons/) handlers — button display and click events
- [**Application**](/sdk/handlers-applications/) handlers
- **Note state change events** — `NOTE_STATE_CHANGE_EVENT_PRE_CREATE`, `NOTE_STATE_CHANGE_EVENT_CREATED`, `NOTE_STATE_CHANGE_EVENT_UPDATED`
- **Note UI events** — `NOTE_OPENED`, `NOTE_CLOSED`
- **Note restrictions events** — `GET_NOTE_RESTRICTIONS`
- **Note footer events** — `NOTE_FOOTER__GET_CONFIGURATION`
- **Phone dial events** — `PHONE_DIAL__GET_CONFIGURATION`, `PHONE_NUMBER_CLICKED`
- **Appointment scheduling events** — all `APPOINTMENT__*` events
- **Patient chart and profile events** — all `PATIENT_CHART__*` events (conditions, medications, detected issues, etc.), chart summary configuration, panel sections, and patient metadata
- **Patient timeline events** — `PATIENT_TIMELINE__GET_CONFIGURATION`
- **Homepage events** — `GET_HOMEPAGE_CONFIGURATION`
- **Command additional-fields events** — `COMMAND__FORM__GET_ADDITIONAL_FIELDS`
- **Lab order command events** — `LAB_ORDER_COMMAND__PRE_SEND`, `HEALTH_GORILLA_LAB_ORDER_PREPARED`
- **Claim events** — `CLAIM__CONDITIONS`
- **SSO events** — `SSO__PROCESS_ADDITIONAL_REQUEST_DATA`, `SSO__GET_POST_LOGIN_REDIRECT`
- **Payment processor events** — all `REVENUE__PAYMENT_PROCESSOR__*` events
- **Stored card charge events** — `REVENUE__STORED_CARD__CHARGE_RESPONSE`, carrying the actor of the effect that requested the charge
- **Card refund events** — `REVENUE__CARD_PAYMENT__REFUND_RESPONSE`, carrying the actor of the effect that requested the refund, and `REVENUE__CARD_REFUND__CREATED` and `REVENUE__CARD_REFUND__UPDATED`, carrying the user who started the refund
- **Patient portal events** — all `PATIENT_PORTAL__*` events
- **Receipt events**: `PATIENT_RECEIPT_CREATED`, carrying the user who took or made the payment

```python
from canvas_sdk.effects import Effect
from canvas_sdk.handlers import BaseHandler
from logger import log

class CustomHandler(BaseHandler):
    RESPONDS_TO = []

    def compute(self) -> list[Effect]:
        actor = self.event.actor
        log.info(actor.dbid)        # The database ID of the actor, if available
        log.info(actor.instance)  # The corresponding CanvasUser instance
        log.info(actor.instance.person_subclass) # The corresponding Staff or Patient instance

        return []
```

## Event Types and Context

The event `target` object can be accessed within the compute method of the plugin by `self.event.target`. If `self.event.target.type` exists, it provides the same type that would be imported from the Data module. For example, a type of `Condition` would be the same as what you can import from `canvas_sdk.v1.data.condition`.

The event `context` object can be accessed via `self.event.context`. The
content present in each event's context depends on the event type. The table
below shows what you can expect for each event type, or you could take a look
yourself by logging it out.

### Common Context Patterns

Many events include common contextual information to help you understand the scope and origin of the event:

- **Patient context**: Most patient-related events include `"patient": {"id": pt_id}` in the context, allowing you to identify which patient the event relates to.
- **Note context**: Command lifecycle events (PRE_COMMIT, POST_COMMIT, etc.) include `"note": {"uuid": note_id}` in the context, indicating the note where the command was executed.
- **User context**: All command-related PRE_SEARCH and POST_SEARCH events include `"user": {"staff": staff_key}` in the context, containing the staff key of the user performing the search. This allows you to customize search results based on user-specific preferences, roles, or permissions.
- **Search results context**: Command POST_SEARCH events include `"results"`, the list the search returned. Command PRE_SEARCH events fire before the search runs, so their context holds only `search_term` and `user`. To modify the results a search returns, respond to the POST_SEARCH event. When several handlers respond to the same PRE_SEARCH event, a handler that runs after one that returned an `AUTOCOMPLETE_SEARCH_RESULTS` effect finds those results in `"results"`.

```python
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from logger import log

class MyHandler(BaseHandler):
    RESPONDS_TO = [EventType.Name(EventType.ALLERGY_INTOLERANCE_CREATED)]

    def compute(self):
        log.info(self.event.context)
        return []
```

### Record lifecycle events

These events fire as a result of records being created, updated, or deleted.

#### Patients

<table>
  <thead>
    <tr><th colspan="2">PATIENT_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a patient is created.</td></tr>
  </thead>
  <tbody>
  <tr>
    <td>Target object</td>
    <td>Context object</td>
  </tr>
  <tr>
    <td><pre>"id": pt_id
"type": <a href='/sdk/data-patient/'>Patient</a></pre></td>
    <td><pre>empty</pre></td>
  </tr>
  </tbody>
</table>

<!-- source: discussion #947 -->
{% include alert.html type="info" content="When a patient is created through the FHIR API, Canvas saves the patient and fires <code>PATIENT_CREATED</code> before it saves the patient's external identifiers. It then fires <code>PATIENT_EXTERNAL_IDENTIFIER_CREATED</code> for each identifier, and only then does the FHIR create finish. So a <code>PATIENT_CREATED</code> handler can't see the identifiers yet. To act on them, for example to recognize a patient your own FHIR POST created, listen for <code>PATIENT_EXTERNAL_IDENTIFIER_CREATED</code> instead." %}

<table>
  <thead>
    <tr><th colspan="2">PATIENT_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a patient's data is updated.</td></tr>
  </thead>
  <tbody>
  <tr>
    <td>Target object</td>
    <td>Context object</td>
  </tr>
  <tr>
    <td><pre>"id": pt_id
"type": <a href='/sdk/data-patient/'>Patient</a></pre></td>
    <td><pre>empty</pre></td>
  </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_PREFERRED_PHARMACY_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a patient's preferred pharmacy is created or updated.</td></tr>
  </thead>
  <tbody>
  <tr>
    <td>Target object</td>
    <td>Context object</td>
  </tr>
  <tr>
    <td><pre>"id": pt_id
"type": <a href='/sdk/data-patient/'>Patient</a></pre></td>
    <td><pre>"patient":
    "id": pt_id</pre></td>
  </tr>
  </tbody>
</table>

<a id="care_team_membership_created"></a>
<table>
  <thead>
    <tr><th colspan="2">CARE_TEAM_MEMBERSHIP_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a new care team member is added for a patient.</td></tr>
  </thead>
  <tbody>
  <tr>
    <td>Target object</td>
    <td>Context object</td>
  </tr>
  <tr>
    <td><pre>"id": care_team_membership_id
"type": <a href='/sdk/data-care-team/#careteammembership'>CareTeamMembership</a></pre></td>
    <td><pre>"patient":
    "id": pt_id</pre></td>
  </tr>
  </tbody>
</table>

<a id="care_team_membership_updated"></a>
<table>
  <thead>
    <tr><th colspan="2">CARE_TEAM_MEMBERSHIP_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a care team member is adjusted for a patient.</td></tr>
  </thead>
  <tbody>
  <tr>
    <td>Target object</td>
    <td>Context object</td>
  </tr>
  <tr>
    <td><pre>"id": care_team_membership_id
"type": <a href='/sdk/data-care-team/#careteammembership'>CareTeamMembership</a></pre></td>
    <td><pre>"patient":
    "id": pt_id</pre></td>
  </tr>
  </tbody>
</table>

<a id="care_team_membership_deleted"></a>
<table>
  <thead>
    <tr><th colspan="2">CARE_TEAM_MEMBERSHIP_DELETED</th></tr>
    <tr><td colspan="2">Occurs when a care team member is removed for a patient.</td></tr>
  </thead>
  <tbody>
  <tr>
    <td>Target object</td>
    <td>Context object</td>
  </tr>
  <tr>
    <td><pre>"id": care_team_membership_id
"type": <a href='/sdk/data-care-team/#careteammembership'>CareTeamMembership</a></pre></td>
    <td><pre>"patient":
    "id": pt_id</pre></td>
  </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_ADDRESS_CREATED</th></tr>
    <tr><td colspan="2">Occurs when an address is added for a patient.</td></tr>
  </thead>
  <tbody>
  <tr>
    <td>Target object</td>
    <td>Context object</td>
  </tr>
  <tr>
    <td><pre>"id": address_id
"type": <a href='/sdk/data-patient/#patientaddress'>PatientAddress</a></pre></td>
    <td><pre>"patient":
    "id": pt_id</pre></td>
  </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_ADDRESS_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when one of a patient's addresses is updated.</td></tr>
  </thead>
  <tbody>
  <tr>
    <td>Target object</td>
    <td>Context object</td>
  </tr>
  <tr>
    <td><pre>"id": address_id
"type": <a href='/sdk/data-patient/#patientaddress'>PatientAddress</a></pre></td>
    <td><pre>"patient":
    "id": pt_id</pre></td>
  </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_ADDRESS_DELETED</th></tr>
    <tr><td colspan="2">Occurs when one of a patient's addresses is removed.</td></tr>
  </thead>
  <tbody>
  <tr>
    <td>Target object</td>
    <td>Context object</td>
  </tr>
  <tr>
    <td><pre>"id": address_id
"type": <a href='/sdk/data-patient/#patientaddress'>PatientAddress</a></pre></td>
    <td><pre>"patient":
    "id": pt_id</pre></td>
  </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_CONTACT_PERSON_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a contact is added for a patient.</td></tr>
  </thead>
  <tbody>
  <tr>
    <td>Target object</td>
    <td>Context object</td>
  </tr>
  <tr>
    <td><pre>"id": contact_person_id
"type": None</pre></td>
    <td><pre>"patient":
    "id": pt_id</pre></td>
  </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_CONTACT_PERSON_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when one of a patient's contacts is updated: a change to its name, phone number, email, comments, or linked patient. Adding or removing one of the contact's categories, including its relationship and emergency contact or release-of-information designations, doesn't send this event.</td></tr>
  </thead>
  <tbody>
  <tr>
    <td>Target object</td>
    <td>Context object</td>
  </tr>
  <tr>
    <td><pre>"id": contact_person_id
"type": None</pre></td>
    <td><pre>"patient":
    "id": pt_id</pre></td>
  </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_CONTACT_PERSON_DELETED</th></tr>
    <tr><td colspan="2">Occurs when one of a patient's contacts is removed.</td></tr>
  </thead>
  <tbody>
  <tr>
    <td>Target object</td>
    <td>Context object</td>
  </tr>
  <tr>
    <td><pre>"id": contact_person_id
"type": None</pre></td>
    <td><pre>"patient":
    "id": pt_id</pre></td>
  </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_CONTACT_POINT_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a contact method for a patient is added.</td></tr>
  </thead>
  <tbody>
  <tr>
    <td>Target object</td>
    <td>Context object</td>
  </tr>
  <tr>
    <td><pre>"id": contact_point_id
"type": <a href='/sdk/data-patient/#patientcontactpoint'>PatientContactPoint</a></pre></td>
    <td><pre>"patient":
    "id": pt_id</pre></td>
  </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_CONTACT_POINT_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a contact method for a patient is updated.</td></tr>
  </thead>
  <tbody>
  <tr>
    <td>Target object</td>
    <td>Context object</td>
  </tr>
  <tr>
    <td><pre>"id": contact_point_id
"type": <a href='/sdk/data-patient/#patientcontactpoint'>PatientContactPoint</a></pre></td>
    <td><pre>"patient":
    "id": pt_id</pre></td>
  </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_CONTACT_POINT_DELETED</th></tr>
    <tr><td colspan="2">Occurs when a contact method for a patient is removed.</td></tr>
  </thead>
  <tbody>
  <tr>
    <td>Target object</td>
    <td>Context object</td>
  </tr>
  <tr>
    <td><pre>"id": contact_point_id
"type": <a href='/sdk/data-patient/#patientcontactpoint'>PatientContactPoint</a></pre></td>
    <td><pre>"patient":
    "id": pt_id</pre></td>
  </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_EXTERNAL_IDENTIFIER_CREATED</th></tr>
    <tr><td colspan="2">Occurs when an external identifier is created for a patient.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": patientexternalidentifier_id
"type": <a href='/sdk/data-patient/#patientexternalidentifier'>PatientExternalIdentifier</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_EXTERNAL_IDENTIFIER_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when an external identifier for a patient is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": patientexternalidentifier_id
"type": <a href='/sdk/data-patient/#patientexternalidentifier'>PatientExternalIdentifier</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_EXTERNAL_IDENTIFIER_DELETED</th></tr>
    <tr><td colspan="2">Occurs when an external identifier for a patient is deleted.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": patientexternalidentifier_id
"type": <a href='/sdk/data-patient/#patientexternalidentifier'>PatientExternalIdentifier</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Patient Facility Address

<table>
  <thead>
    <tr><th colspan="2">PATIENT_FACILITY_ADDRESS_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a patient facility address is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": patientfacilityaddress_id
"type": <a href='/sdk/data-patient/#patientfacilityaddress'>PatientFacilityAddress</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_FACILITY_ADDRESS_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a patient facility address is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": patientfacilityaddress_id
"type": <a href='/sdk/data-patient/#patientfacilityaddress'>PatientFacilityAddress</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_FACILITY_ADDRESS_DELETED</th></tr>
    <tr><td colspan="2">Occurs when a patient facility address is deleted. Deleting a facility address also fires <code>PATIENT_ADDRESS_DELETED</code> (see note below).</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": patientfacilityaddress_id
"type": <a href='/sdk/data-patient/#patientfacilityaddress'>PatientFacilityAddress</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<!-- source: discussion #1627 -->
{% include alert.html type="info" content="Facility addresses have their own <code>PATIENT_FACILITY_ADDRESS_*</code> events. Assigning a facility to a patient fires <code>PATIENT_FACILITY_ADDRESS_CREATED</code> only, not <code>PATIENT_ADDRESS_CREATED</code>. Deleting one fires both <code>PATIENT_FACILITY_ADDRESS_DELETED</code> and <code>PATIENT_ADDRESS_DELETED</code>. Listen for the <code>PATIENT_FACILITY_ADDRESS_*</code> events for every facility address change." %}

#### Patient Metadata

<table>
  <thead>
    <tr><th colspan="2">PATIENT_METADATA_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a patient's metadata is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": patientmetadata_id
"type": <a href='/sdk/data-patient/#patientmetadata'>PatientMetadata</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_METADATA_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a patient's metadata is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": patientmetadata_id
"type": <a href='/sdk/data-patient/#patientmetadata'>PatientMetadata</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Allergy Intolerances

<table>
  <thead>
    <tr><th colspan="2">ALLERGY_INTOLERANCE_CREATED</th></tr>
    <tr><td colspan="2">Occurs when an allergy is created for a patient. Additional details for the allergy may become available with subsequent ALLERGY_INTOLERANCE_UPDATED events.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": allergy_id
"type": <a href='/sdk/data-allergy-intolerance/#allergyintolerance'>AllergyIntolerance</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ALLERGY_INTOLERANCE_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when an allergy is updated for a patient.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": allergy_id
"type": <a href='/sdk/data-allergy-intolerance/#allergyintolerance'>AllergyIntolerance</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Appointments

<!-- source: discussion #1290 -->
To keep an external system in sync with appointment changes made in the Canvas UI (for example, an onboarding flow that tracks whether a patient has scheduled their intake), listen for the appointment lifecycle events and post a webhook to your system. The <a href="https://github.com/Medical-Software-Foundation/canvas/tree/main/extensions/appointment-sync-webhook">appointment-sync-webhook</a> reference plugin demonstrates this: it responds to `APPOINTMENT_CREATED`, `APPOINTMENT_CANCELED`, and `APPOINTMENT_NO_SHOWED`, fetches the full appointment details, builds a payload with appointment and patient information, and sends an HTTP POST to a webhook URL configured as a plugin <a href="/sdk/secrets/">secret</a>.

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT_CREATED</th></tr>
    <tr><td colspan="2">Occurs when an appointment is first created/booked.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when details of an appointment are updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT_CHECKED_IN</th></tr>
    <tr><td colspan="2">Occurs when a patient has arrived and been checked in for their appointment.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT_RESTORED</th></tr>
    <tr><td colspan="2">Occurs when a cancelled appointment is restored to a non-cancelled status.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT_CANCELED</th></tr>
    <tr><td colspan="2">Occurs when an appointment is cancelled.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT_NO_SHOWED</th></tr>
    <tr><td colspan="2">Occurs when an appointment is marked as a no-show. Unlocking or amending a no-show appointment note moves it back to No show without firing this event again.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT_RESCHEDULED</th></tr>
    <tr><td colspan="2">Occurs when an appointment is rescheduled by cancelling it and creating a replacement, which is what the provider UI, the patient portal, and the Appointment effect's <code>reschedule()</code> all do. The target is the new appointment, and <code>APPOINTMENT_CREATED</code> fires for it as well. Moving an appointment by updating it in place instead, through the Appointment effect's <code>update()</code> or the FHIR API, fires only <code>APPOINTMENT_UPDATED</code>. See <a href='/sdk/data-appointment/#detecting-rescheduled-appointments'>Detecting rescheduled appointments</a>.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT_LABEL_ADDED</th></tr>
    <tr><td colspan="2">Occurs when a label is added to an appointment. Adding several labels at once fires one event per label. <strong>Note:</strong> the target of this event is the <code>TaskLabel</code> that was added, <em>not</em> the appointment. Read the appointment's ID from the context object as <code>appointment.id</code> (for example, <code>Appointment.objects.get(id=self.event.context["appointment"]["id"])</code>). The <code>appointment</code> and <code>patient</code> keys are present only when the appointment has a patient.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": task_label_id
"type": <a href='/sdk/data-task/#tasklabel'>TaskLabel</a></pre></td>
      <td><pre>"label": label_name
"appointment":  # present only when the appointment has a patient
    "id": appointment_id
"patient":  # present only when the appointment has a patient
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT_LABEL_REMOVED</th></tr>
    <tr><td colspan="2">Occurs when a label is removed from an appointment. Removing several labels at once fires one event per label. As with <code>APPOINTMENT_LABEL_ADDED</code>, the target is the <code>TaskLabel</code> that was removed, and the appointment's ID is in the context object as <code>appointment.id</code>.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": task_label_id
"type": <a href='/sdk/data-task/#tasklabel'>TaskLabel</a></pre></td>
      <td><pre>"label": label_name
"appointment":  # present only when the appointment has a patient
    "id": appointment_id
"patient":  # present only when the appointment has a patient
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT__SLOTS__POST_SEARCH</th></tr>
    <tr><td colspan="2">Occurs when requesting slot availability when scheduling an appointment.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre></pre></td>
       <td>
        <pre>"slots_by_provider": list[dict]</pre>
        <pre>"selected_values": dict</pre>
      </td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT__FORM__PROVIDERS__PRE_SEARCH</th></tr>
    <tr><td colspan="2">Occurs when a schedule appointment form is loaded.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
      <td><pre>"category": <a href='/sdk/data-note/#notetypecategories'>NoteTypeCategories</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT__FORM__PROVIDERS__POST_SEARCH</th></tr>
    <tr><td colspan="2">Occurs when a schedule appointment form is loaded.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
       <td><pre>"providers": list[dict]
"selected_values": dict
"category": <a href='/sdk/data-note/#notetypecategories'>NoteTypeCategories</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT__FORM__LOCATIONS__PRE_SEARCH</th></tr>
    <tr><td colspan="2">Occurs when a schedule appointment form is loaded.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
       <td><pre>"category": <a href='/sdk/data-note/#notetypecategories'>NoteTypeCategories</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT__FORM__LOCATIONS__POST_SEARCH</th></tr>
    <tr><td colspan="2">Occurs when a schedule appointment form is loaded.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
       <td><pre>"locations": list[dict]
"selected_values": dict
"category": <a href='/sdk/data-note/#notetypecategories'>NoteTypeCategories</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT__FORM__VISIT_TYPES__PRE_SEARCH</th></tr>
    <tr><td colspan="2">Occurs when a schedule appointment form is loaded.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
       <td><pre>"category": <a href='/sdk/data-note/#notetypecategories'>NoteTypeCategories</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT__FORM__VISIT_TYPES__POST_SEARCH</th></tr>
    <tr><td colspan="2">Occurs when a schedule appointment form is loaded.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
       <td><pre>"visit_types": list[dict]
"selected_values": dict
"category": <a href='/sdk/data-note/#notetypecategories'>NoteTypeCategories</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT__FORM__DURATIONS__PRE_SEARCH</th></tr>
    <tr><td colspan="2">Occurs when a schedule appointment form is loaded.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
       <td><pre>"category": <a href='/sdk/data-note/#notetypecategories'>NoteTypeCategories</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT__FORM__DURATIONS__POST_SEARCH</th></tr>
    <tr><td colspan="2">Occurs when a schedule appointment form is loaded.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
       <td><pre>"durations": list[dict]
"selected_values": dict
"category": <a href='/sdk/data-note/#notetypecategories'>NoteTypeCategories</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT__FORM__REASON_FOR_VISIT__PRE_SEARCH</th></tr>
    <tr><td colspan="2">Occurs when a schedule appointment form is loaded.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
       <td><pre>"category": <a href='/sdk/data-note/#notetypecategories'>NoteTypeCategories</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT__FORM__REASON_FOR_VISIT__POST_SEARCH</th></tr>
    <tr><td colspan="2">Occurs when a schedule appointment form is loaded.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
       <td><pre>"reason_for_visit": list[dict]
"selected_values": dict
"category": <a href='/sdk/data-note/#notetypecategories'>NoteTypeCategories</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT__FORM__GET_ADDITIONAL_FIELDS</th></tr>
    <tr><td colspan="2">Occurs when a schedule appointment form is loaded.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
       <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
       <td><pre>"category": <a href='/sdk/data-note/#notetypecategories'>NoteTypeCategories</a></pre></td>
    </tr>
  </tbody>
</table>

<a id="appointment__form__updated"></a>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT__FORM__UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a schedule appointment form is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": appointment_id
"type": <a href='/sdk/data-appointment/#appointment'>Appointment</a></pre></td>
       <td><pre>"patient_id": int
"selected_values": {
  "provider": list[str],
  "location": str,
  "visit_type": str,
  "reason_for_visit": str,
  "duration": str,
  "additional_fields": [
    {"key": str, "values": str}
  ]
}
"category": <a href='/sdk/data-note/#notetypecategories'>NoteTypeCategories</a></pre></td>
    </tr>
  </tbody>
</table>

`additional_fields` holds one entry for each field that a plugin adds with the [`APPOINTMENT__FORM__GET_ADDITIONAL_FIELDS`](#appointments) event. `key` is the field's `FormField` key, and `values` is what the user entered or selected, or `""` when the field is empty. To block the booking based on those values, return an [`EventValidationError`](/sdk/effect-event-validation-error/) effect, as the [additional fields guide shows](/guides/appointments-additional_fields/#5-validate-field-values-before-booking).

#### Command Metadata

<table>
  <thead>
    <tr><th colspan="2">COMMAND_METADATA_CREATED</th></tr>
    <tr><td colspan="2">Occurs when metadata is created on a command.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": commandmetadata_id
"type": <a href='/sdk/data-command/#commandmetadata'>CommandMetadata</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">COMMAND_METADATA_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when metadata on a command is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": commandmetadata_id
"type": <a href='/sdk/data-command/#commandmetadata'>CommandMetadata</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

#### Appointment Metadata

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT_METADATA_CREATED</th></tr>
    <tr><td colspan="2">Occurs when an appointment's metadata is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": appointmentmetadata_id
"type": <a href='/sdk/data-appointment/#appointmentmetadata'>AppointmentMetadata</a></pre></td>
      <td><pre>"appointment":
    "id": appointment_id
"patient":  # present only when the appointment has a patient
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPOINTMENT_METADATA_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when an appointment's metadata is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": appointmentmetadata_id
"type": <a href='/sdk/data-appointment/#appointmentmetadata'>AppointmentMetadata</a></pre></td>
      <td><pre>"appointment":
    "id": appointment_id
"patient":  # present only when the appointment has a patient
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Claims

<table>
  <thead>
    <tr><th colspan="2">CLAIM_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a claim is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
  <td><pre>"id": claim_id
"type": <a href='/sdk/data-claim/#claim'>Claim</a></pre></td>
      <td><pre>"patient":
  "id": pt_id
"note":
  "id": note_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLAIM_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a claim is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": claim_id
"type": <a href='/sdk/data-claim/#claim'>Claim</a></pre></td>
      <td><pre>"patient":
  "id": pt_id
"note":
  "id": note_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLAIM_QUEUE_MOVED</th></tr>
    <tr><td colspan="2">Occurs when a claim moves from one queue to another.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": claim_id
"type": <a href='/sdk/data-claim/#claim'>Claim</a></pre></td>
      <td><pre>"patient":
  "id": pt_id
"note":
  "id": note_id
"queue_entered":
  "id": queue_id
"queue_exited":
  "id": queue_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLAIM__CONDITIONS</th></tr>
    <tr><td colspan="2">Fires when the conditions list is loaded inside the claim summary view. Plugins can use this event to surface plugin-specific diagnosis information alongside the existing diagnosis codes on the claim.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": claim_id
"type": <a href='/sdk/data-claim/#claim'>Claim</a></pre></td>
      <td><pre>[
  "id": str,
  "codings": [
    "code": str,
    "system": str,
    "display": str
  ]
]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLAIM_SUPERVISING_PROVIDER_CHANGED</th></tr>
    <tr><td colspan="2">Occurs when a claim's supervising provider snapshot is created or updated. The context includes the previous value(s) of any changed fields.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": claim_id
"type": <a href='/sdk/data-claim/#claim'>Claim</a></pre></td>
      <td><pre>"previous": null | {
  "first_name": str,
  "last_name": str,
  ...
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLAIM_INCIDENT_TO_CHANGED</th></tr>
    <tr><td colspan="2">Occurs when a claim's <code>incident_to</code> billing flag is changed. The context includes the previous boolean value.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": claim_id
"type": <a href='/sdk/data-claim/#claim'>Claim</a></pre></td>
      <td><pre>"previous": bool</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLAIM_ASSIGNEE_CHANGED</th></tr>
    <tr><td colspan="2">Occurs when a claim is assigned to a staff member or team, reassigned, or unassigned, including through <a href="/sdk/effect-claims/#assign"><code>ClaimEffect.assign</code></a> and <a href="/sdk/effect-claims/#unassign"><code>ClaimEffect.unassign</code></a>. It also fires when a claim is created with an owner, with both <code>previous</code> values <code>null</code>. The context holds the assignment from before the change. A claim has one owner at a time, so at most one of <code>assignee</code> and <code>team</code> is set, and both are <code>null</code> when the claim was unassigned. To read the new assignment, get the claim and check its <a href="/sdk/data-claim/#claim"><code>assignee</code> and <code>team</code></a> attributes.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": claim_id
"type": <a href='/sdk/data-claim/#claim'>Claim</a></pre></td>
      <td><pre>"previous":
  "assignee": <a href='/sdk/data-staff/#staff'>staff_id</a> | null
  "team": <a href='/sdk/data-team/#team'>team_id</a> | null</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLAIM_BALANCE_CHANGED</th></tr>
    <tr><td colspan="2">Occurs when a claim's patient balance or aggregate coverage balance changes. Use it to follow payments as they post and to see when the amount the patient or their insurance owes changes. A balance can change from:
<ul>
<li>Payments collected in Canvas, from the claim, from the patient's billing, or by the patient in the patient portal</li>
<li>Insurance payments and adjustments from remittances (ERAs) and manual remits</li>
<li>Payments recorded through the FHIR <a href="/api/paymentnotice/">PaymentNotice</a> API, including copays</li>
<li>Payments posted by plugins, with <a href="/sdk/effect-claims/#post-payment"><code>ClaimEffect.post_payment</code></a> or a <a href="/sdk/effect-charge-stored-card/">stored card charge</a></li>
<li>Adjustments, write-offs, and transfers of a balance between payers or to the patient</li>
<li>Changes to the claim's charges or coverages</li>
</ul>
The event fires once per claim after the transaction commits, so the context holds the final balances. If a claim's balances end the transaction where they started, the event doesn't fire. <code>previous</code> holds the balances from before the transaction's first change, so <code>previous</code> and <code>current</code> show the net change. Balances are strings with two decimal places, such as <code>"150.00"</code> or <code>"-12.50"</code>. To react to balance changes, use this event instead of <code>CLAIM_UPDATED</code>, which fires on every claim save and doesn't include balances.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": <a href='/sdk/data-claim/#claim'>claim_id</a>
"type": <a href='/sdk/data-claim/#claim'>Claim</a></pre></td>
      <td><pre>"patient":  # present only when the claim's note has a patient
  "id": <a href='/sdk/data-patient/#patient'>pt_id</a>
"note":  # present only when the claim has a note
  "id": <a href='/sdk/data-note/#note'>note_id</a>
"previous":
  "patient_balance": str
  "aggregate_coverage_balance": str
"current":
  "patient_balance": str
  "aggregate_coverage_balance": str</pre></td>
    </tr>
  </tbody>
</table>

#### Billing Line Items

<table>
  <thead>
    <tr><th colspan="2">BILLING_LINE_ITEM_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a billing line item is created from adding a CPT code to a note.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": billing_line_item_id
"type": <a href='/sdk/data-billing-line-item/#billinglineitem'>BillingLineItem</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">BILLING_LINE_ITEM_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a billing line item is modified.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": billing_line_item_id
"type": <a href='/sdk/data-billing-line-item/#billinglineitem'>BillingLineItem</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Calendars

<table>
  <thead>
    <tr><th colspan="2">CALENDAR_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a calendar is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": calendar_id
"type": <a href='/sdk/data-calendar/#calendar'>Calendar</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CALENDAR_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a calendar is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": calendar_id
"type": <a href='/sdk/data-calendar/#calendar'>Calendar</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CALENDAR_DELETED</th></tr>
    <tr><td colspan="2">Occurs when a calendar is deleted.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": calendar_id
"type": <a href='/sdk/data-calendar/#calendar'>Calendar</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

#### Calendar Events

<table>
  <thead>
    <tr><th colspan="2">CALENDAR_EVENT_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a calendar event is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": event_id
"type": <a href='/sdk/data-calendar/#event'>Event</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CALENDAR_EVENT_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a calendar event is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": event_id
"type": <a href='/sdk/data-calendar/#event'>Event</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CALENDAR_EVENT_DELETED</th></tr>
    <tr><td colspan="2">Occurs when a calendar event is deleted.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": event_id
"type": <a href='/sdk/data-calendar/#event'>Event</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

#### Patient Payments

<table>
  <thead>
    <tr><th colspan="2">PATIENT_PAYMENT_PROCESSED</th></tr>
    <tr><td colspan="2">Occurs when a patient payment is processed in Canvas.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": pt_id
"type": <a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>"patient_id": str
"total_amount_cents": str
"timestamp": str
"payment_method_and_description": str
"claim_payments": [
    {
        "claim_id": str,
        "allocated_cents": str
    }
]</pre></td>
    </tr>
  </tbody>
</table>

<a id="patient_receipt_created"></a>
<table>
  <thead>
    <tr><th colspan="2">PATIENT_RECEIPT_CREATED</th></tr>
    <tr><td colspan="2">Occurs once Canvas has created the PDF of a new payment receipt. A receipt for $0, or for a refund, by card or recorded as a negative payment, doesn't send it. Handle it to send the receipt to the patient portal with the <a href="/sdk/effect-share-receipt-to-portal/">Share Receipt to Portal</a> effect.
<br/><br/>
<code>patient_id</code> is <code>null</code> when the receipt isn't for a single patient, such as a claim payment that covers more than one patient's claims.
<br/><br/>
<code>source</code> names the workflow that took the payment:
<ul>
<li><code>profile_collection</code>: a staff member collected the payment from the patient's profile</li>
<li><code>claims_queue</code>: a staff member posted the patient payment from the claims queue</li>
<li><code>portal</code>: the payment was made in the patient portal</li>
<li><code>data_integration</code>: the payment came in through a data integration</li>
<li><code>plugin_card_charge</code>: a plugin's <a href="/sdk/effect-charge-stored-card/">Charge Stored Card</a> effect</li>
<li><code>plugin_claim_payment</code>: a plugin's <a href="/sdk/effect-claims/#post-payment"><code>ClaimEffect.post_payment</code></a></li>
</ul>
<code>originator</code> names who triggered it, by <code>type</code> and <code>id</code>:
<ul>
<li><code>staff</code>: the <a href="/sdk/data-staff/#staff">Staff</a> id</li>
<li><code>patient</code>: the <a href="/sdk/data-patient/#patient">Patient</a> id, for a patient paying on their own chart in the portal</li>
<li><code>representative</code>: the <code>dbid</code> of the <a href="/sdk/data-canvasuser/#user">CanvasUser</a> login, for anyone paying in the portal on a chart that isn't their own. This holds even when they have a chart of their own.</li>
<li><code>plugin</code>: the plugin's name</li>
<li><code>integration</code>: <code>null</code></li>
</ul>
The event's <a href="#event-actor">actor</a> is the user who took or made the payment, also when a plugin collected the payment for them.
<br/><br/>
Canvas drops everything a plugin returns for this event when that includes a <a href="/sdk/effect-charge-stored-card/">Charge Stored Card</a> effect or a <a href="/sdk/effect-claims/#post-payment"><code>ClaimEffect.post_payment</code></a>, since either creates a receipt and would send the event again.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": <a href='/sdk/data-receipt/#receipt'>receipt_id</a>
"type": <a href='/sdk/data-receipt/#receipt'>Receipt</a></pre></td>
      <td><pre>"receipt_id": <a href='/sdk/data-receipt/#receipt'>receipt_id</a>
"patient_id": <a href='/sdk/data-patient/#patient'>pt_id</a> | null
"payment_collection_id": <a href='/sdk/data-posting/#paymentcollection'>pc_id</a>
"source": str
"originator":
  "type": str
  "id": str | int | null</pre></td>
    </tr>
  </tbody>
</table>

#### Clinical Documents

These events fire during the lifecycle of documents in the <a href="https://canvas-medical.help.usepylon.com/articles/4617508394-data-integration">Data Integration</a> module — including inbound faxes, uploaded documents, and electronic transmissions. Each event's context includes document metadata from the underlying <a href="/sdk/data-integration-task/">IntegrationTask</a>.

<!-- source: discussion #1662 -->
Use `DOCUMENT_RECEIVED` to automate inbound-document intake, such as inbound faxes. It fires when a new `IntegrationTask` is created, from any channel (fax, document upload, lab, and so on).

- **Getting the file:** the event context carries the file URL as `document["content_url"]`. The `IntegrationTask` data class doesn't include the file, so this event is where you get it. Fetch it with `requests.get(document["content_url"], timeout=30)`, and check `document["channel"]` first if you only want one channel.
- **Following one document:** every event in this family uses the `IntegrationTask` UUID as its `target` and `document["id"]`, so you can match one document across `DOCUMENT_RECEIVED`, `DOCUMENT_LINKED_TO_PATIENT`, `DOCUMENT_CATEGORIZED`, `DOCUMENT_REVIEWER_ASSIGNED`, `DOCUMENT_REVIEWED`, and `DOCUMENT_DELETED`.
- **After it's filed to a chart:** use the <a href="/sdk/data-document-reference/">DocumentReference</a> data class, which has a presigned `document_url`.

<table>
  <thead>
    <tr><th colspan="2">DOCUMENT_RECEIVED</th></tr>
    <tr><td colspan="2">Occurs when a new clinical document is received via fax, upload, or electronic transmission.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": document_id
"type": <a href="/sdk/data-integration-task/">IntegrationTask</a></pre></td>
      <td><pre>"document":
  "id": document_id
  "channel": str
  "status": str
  "title": str
  "type": str
  "content_url": str
  "content_type": str
  "created_at": datetime str
"patient":
  "id": pt_id
"available_document_types":
    "key": str
    "name": str
    "report_type": str
    "template_type": str
    "template_fields":
        "name": str
        "label": str
        "type": str
        "required": bool</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DOCUMENT_LINKED_TO_PATIENT</th></tr>
    <tr><td colspan="2">Occurs when a clinical document is linked to a patient.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": document_id
"type": <a href="/sdk/data-integration-task/">IntegrationTask</a></pre></td>
      <td><pre>"document":
  "id": document_id
  "channel": str
  "status": str
  "title": str
  "type": str
  "content_url": str
  "content_type": str
  "created_at": datetime str
"patient":
  "id": pt_id
"previous_patient":
  "id": pt_id
"linked_at": datetime str
"available_document_types":
    "key": str
    "name": str
    "report_type": str
    "template_type": str
    "template_fields":
        "name": str
        "label": str
        "type": str
        "required": bool</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DOCUMENT_CATEGORIZED</th></tr>
    <tr><td colspan="2">Occurs when a clinical document is categorized.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": document_id
"type": <a href="/sdk/data-integration-task/">IntegrationTask</a></pre></td>
      <td><pre>"document":
  "id": document_id
  "channel": str
  "status": str
  "title": str
  "type": str
  "content_url": str
  "content_type": str
  "created_at": datetime str
"document_type":
  "key": str
  "name": str
  "report_type": str
  "template_type": str
"previous_document_type":
  "key": str
  "name": str
  "report_type": str
  "template_type": str
"categorized_at": datetime str
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DOCUMENT_REVIEWER_ASSIGNED</th></tr>
    <tr><td colspan="2">Occurs when a reviewer (Staff or Team) is assigned or reassigned on the Data Integration document review panel. This does not fire when a reviewer is assigned on a LabReport or ImagingReport — only when the <a href="/sdk/data-integration-task/">IntegrationTaskReview</a> reviewer changes.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": document_id
"type": <a href="/sdk/data-integration-task/">IntegrationTask</a></pre></td>
      <td><pre>"document":
  "id": document_id
  "channel": str
  "status": str
  "title": str
  "type": str
  "content_url": str
  "content_type": str
  "created_at": datetime str
"assigned_at": datetime str
"reviewer":
  "type": str
  "id": reviewer_id
  "name": str
"previous_reviewer":
  "type": str
  "id": reviewer_id
  "name": str
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DOCUMENT_REVIEWED</th></tr>
    <tr><td colspan="2">Occurs when a clinical document is marked as reviewed. This fires when the Data Integration task status changes to reviewed, or when a Lab Results Review, Imaging Report Review, Consult Report Review, or Uncategorized Document Review command is committed.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": document_id
"type": <a href="/sdk/data-integration-task/">IntegrationTask</a></pre></td>
      <td><pre>"document":
  "id": document_id
  "channel": str
  "status": str
  "title": str
  "type": str
  "content_url": str
  "content_type": str
  "created_at": datetime str
"review":
  "reviewer":
    "type": str
    "id": reviewer_id
    "name": str
  "status": str
  "patient_communication_method": str
  "internal_comment": str
  "message_to_patient": str
"reviewed_at": datetime str
"document_type":
  "key": str
  "name": str
  "report_type": str
  "template_type": str
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DOCUMENT_DELETED</th></tr>
    <tr><td colspan="2">Occurs when a document is junked/deleted from the Data Integration panel. This does not fire when a report is junked from the patient chart.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": document_id
"type": <a href="/sdk/data-integration-task/">IntegrationTask</a></pre></td>
      <td><pre>"document":
  "id": document_id
  "channel": str
  "status": str
  "title": str
  "type": str
  "content_url": str
  "content_type": str
  "created_at": datetime str
"deleted_at": datetime str
"patient":
  "id": pt_id
"document_type":
  "key": str
  "name": str
  "report_type": str
  "template_type": str
"deleted_by":
  "id": user_id
  "name": str</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DOCUMENT_FIELDS_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a clinical document's fields are updated. This fires when a Lab Report, Imaging Report, or Specialist Consult Report is parsed and its values are saved. The <code>updated_fields</code> list contains each changed field with its new and previous values.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": document_id
"type": <a href="/sdk/data-integration-task/">IntegrationTask</a></pre></td>
      <td><pre>"document":
  "id": document_id
  "channel": str
  "status": str
  "title": str
  "type": str
  "content_url": str
  "content_type": str
  "created_at": datetime str
"patient":
  "id": pt_id
"updated_fields":
    "name": str
    "value": str | int | float | bool
    "previous_value": str | int | float | bool | None
"document_type":
  "key": str
  "name": str
  "report_type": str
  "template_type": str
"updated_at": datetime str</pre></td>
    </tr>
  </tbody>
</table>

<a id="document-review-delegation"></a>

#### Document Hand-off

These events fire when staff hand off a Lab, Imaging, Consult/Referral, or Uncategorized review from the document review screen or the document's card. They are review-workflow events, separate from the Data Integration document-lifecycle events above. They fire for documents created in the chart as well as for inbound documents. Each hand-off is also recorded as a [DocumentHistoryEvent](/sdk/data-document-history-event/).

<table>
  <thead>
    <tr><th colspan="2">DOCUMENT_REASSIGNED</th></tr>
    <tr><td colspan="2">Occurs when a reviewable document's reviewer or team changes, whether through the Reassign modal or the card's reviewer and team dropdowns. This is distinct from DOCUMENT_REVIEWER_ASSIGNED, which fires only for Data Integration reviewer changes. <code>reviewer</code> and <code>team</code> hold the new assignment, and either can be null. <code>reassigned_by</code> is null when the change came from outside a staff session, such as an API client or a plugin. It also fires when staff send a form to a provider for signature, with <code>sent_for_signature</code> set to true, and when Canvas returns a signed form. Both of those hand-offs also fire DOCUMENT_DELEGATED.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": report_id
"type": one of
  <a href="/sdk/data-labs/#labreport">LabReport</a>
  <a href="/sdk/data-imaging/#imagingreport">ImagingReport</a>
  <a href="/sdk/data-referral/#referralreport">ReferralReport</a>
  <a href="/sdk/data-uncategorized-clinical-document/">UncategorizedClinicalDocument</a></pre></td>
      <td><pre>"report":
  "id": report_id
  "type": str, one of
    "LabReport"
    "ImagingReport"
    "ReferralReport"
    "UncategorizedClinicalDocument"
"reassigned_at": datetime str
"reassigned_by": <a href="/sdk/data-staff/#staff">Staff</a>
  "type": str ("STAFF")
  "id": staff_id
  "name": str
"reviewer": <a href="/sdk/data-staff/#staff">Staff</a>
  "type": str ("STAFF")
  "id": staff_id
  "name": str
"team": <a href="/sdk/data-team/#team">Team</a>
  "type": str ("TEAM")
  "id": team_id
  "name": str
"previous_reviewer": <a href="/sdk/data-staff/#staff">Staff</a>
  "type": str ("STAFF")
  "id": staff_id
  "name": str
"previous_team": <a href="/sdk/data-team/#team">Team</a>
  "type": str ("TEAM")
  "id": team_id
  "name": str
"comment": str
"sent_for_signature": bool
"patient": <a href="/sdk/data-patient/#patient">Patient</a>
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DOCUMENT_COMMENT_ADDED</th></tr>
    <tr><td colspan="2">Occurs when staff add a comment to a reviewable document without changing who holds it.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": report_id
"type": one of
  <a href="/sdk/data-labs/#labreport">LabReport</a>
  <a href="/sdk/data-imaging/#imagingreport">ImagingReport</a>
  <a href="/sdk/data-referral/#referralreport">ReferralReport</a>
  <a href="/sdk/data-uncategorized-clinical-document/">UncategorizedClinicalDocument</a></pre></td>
      <td><pre>"report":
  "id": report_id
  "type": str, one of
    "LabReport"
    "ImagingReport"
    "ReferralReport"
    "UncategorizedClinicalDocument"
"commented_at": datetime str
"commented_by": <a href="/sdk/data-staff/#staff">Staff</a>
  "type": str ("STAFF")
  "id": staff_id
  "name": str
"comment": str
"patient": <a href="/sdk/data-patient/#patient">Patient</a>
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DOCUMENT_DELEGATED</th></tr>
    <tr><td colspan="2">Occurs when staff select <b>SEND FOR SIGNATURE</b> to send a reviewable document to a provider, and again when the provider selects <b>SIGN FORM</b> and Canvas returns the signed form. It does not fire for <b>REASSIGN</b> or the card's reviewer and team dropdowns; those fire DOCUMENT_REASSIGNED. A signed form goes back to whoever sent it for signature. When that person can't take it, because they're the provider, are inactive, or can no longer see the patient, it goes to the staff member who created the document. When no one can take it, the form stays with the provider and this event doesn't fire. A DOCUMENT_REASSIGNED event fires for the same hand-off. The target is always the report. <code>document</code> holds the inbound document metadata when the report came in through Data Integration, and is null otherwise, such as for a document created in the chart or an electronic lab report. <code>delegated_by</code> is the sender, or the provider returning the signed form. <code>delegated_to</code> is the provider asked to sign, or the staff member the signed form returns to. <code>on_behalf_of</code> is the staff member who sent the form for signature, or, on a route-back, the staff member it returns to. <code>routed_back</code> is true when the signed form went back to its sender or creator. <code>comment</code> carries the comment left with the request. <code>signature_consent</code> is always false, because each staff member places only their own signature. <code>delegated_to_team</code> is null for these hand-offs.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": report_id
"type": one of
  <a href="/sdk/data-labs/#labreport">LabReport</a>
  <a href="/sdk/data-imaging/#imagingreport">ImagingReport</a>
  <a href="/sdk/data-referral/#referralreport">ReferralReport</a>
  <a href="/sdk/data-uncategorized-clinical-document/">UncategorizedClinicalDocument</a></pre></td>
      <td><pre>"report":
  "id": report_id
  "type": str, one of
    "LabReport"
    "ImagingReport"
    "ReferralReport"
    "UncategorizedClinicalDocument"
"document":
  "id": document_id
  "channel": str
  "status": str
  "title": str
  "type": str
  "content_url": str
  "content_type": str
  "created_at": datetime str
"delegated_at": datetime str
"delegated_by": <a href="/sdk/data-staff/#staff">Staff</a>
  "type": str ("STAFF")
  "id": staff_id
  "name": str
"delegated_to": <a href="/sdk/data-staff/#staff">Staff</a> or <a href="/sdk/data-team/#team">Team</a>
  "type": str ("STAFF" or "TEAM")
  "id": staff_or_team_id
  "name": str
"delegated_to_team": <a href="/sdk/data-team/#team">Team</a>
  "type": str ("TEAM")
  "id": team_id
  "name": str
"on_behalf_of": <a href="/sdk/data-staff/#staff">Staff</a>
  "type": str ("STAFF")
  "id": staff_id
  "name": str
"signature_consent": bool
"routed_back": bool
"comment": str
"patient": <a href="/sdk/data-patient/#patient">Patient</a>
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Conditions

<table>
  <thead>
    <tr><th colspan="2">CONDITION_ASSESSED</th></tr>
    <tr><td colspan="2">Occurs when a condition is assessed through the Assess Condition command.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": condition_id
"type": <a href='/sdk/data-condition/#condition'>Condition</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CONDITION_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a condition is diagnosed for a patient. Additional details for the condition may become available with subsequent CONDITION_UPDATED events.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": condition_id
"type": <a href='/sdk/data-condition/#condition'>Condition</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CONDITION_RESOLVED</th></tr>
    <tr><td colspan="2">Occurs when a condition is resolved through the Resolve Condition command.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": condition_id
"type": <a href='/sdk/data-condition/#condition'>Condition</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<a id="condition_updated"></a>
<table>
  <thead>
    <tr><th colspan="2">CONDITION_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a condition is updated for a patient, including when committing an <a href="/sdk/commands/#assess">Assess</a> command moves it onto or off the problem list.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": condition_id
"type": <a href='/sdk/data-condition/#condition'>Condition</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Consents

<table>
  <thead>
    <tr><th colspan="2">CONSENT_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a patient consent is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": consent_id
"type": None</pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CONSENT_DELETED</th></tr>
    <tr><td colspan="2">Occurs when a patient consent is removed/deleted.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": consent_id
"type": None</pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CONSENT_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a patient consent is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": consent_id
"type": None</pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Coverages

<table>
  <thead>
    <tr><th colspan="2">COVERAGE_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a coverage for a patient is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": coverage_id
"type": <a href='/sdk/data-coverage/#coverage'>Coverage</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">COVERAGE_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a coverage for a patient is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": coverage_id
"type": <a href='/sdk/data-coverage/#coverage'>Coverage</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Eligibility responses

A `COVERAGE_ELIGIBILITY_RESPONSE_CREATED` or `COVERAGE_ELIGIBILITY_RESPONSE_UPDATED` event fires on every eligibility response save. When the response resolves to a definite status, a matching `COVERAGE_ELIGIBILITY_RESPONSE_ACTIVE`, `COVERAGE_ELIGIBILITY_RESPONSE_INACTIVE`, or `COVERAGE_ELIGIBILITY_RESPONSE_FAILED` event fires alongside it. For example, when a failed eligibility check is first recorded, both `COVERAGE_ELIGIBILITY_RESPONSE_CREATED` and `COVERAGE_ELIGIBILITY_RESPONSE_FAILED` fire. Each event's context carries the derived `status` string and the associated `coverage`; `_FAILED` events also include the payer `errors`.

<table>
  <thead>
    <tr><th colspan="2">COVERAGE_ELIGIBILITY_RESPONSE_CREATED</th></tr>
    <tr><td colspan="2">Occurs when an eligibility response is created for a coverage.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": eligibility_response_id
"type": <a href='/sdk/data-eligibility-response/#eligibilityresponse'>EligibilityResponse</a></pre></td>
      <td><pre>"coverage":
  "id": coverage_id
"patient":
  "id": pt_id
"status": str</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">COVERAGE_ELIGIBILITY_RESPONSE_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when an eligibility response is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": eligibility_response_id
"type": <a href='/sdk/data-eligibility-response/#eligibilityresponse'>EligibilityResponse</a></pre></td>
      <td><pre>"coverage":
  "id": coverage_id
"patient":
  "id": pt_id
"status": str</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">COVERAGE_ELIGIBILITY_RESPONSE_ACTIVE</th></tr>
    <tr><td colspan="2">Occurs when an eligibility response resolves to an active status.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": eligibility_response_id
"type": <a href='/sdk/data-eligibility-response/#eligibilityresponse'>EligibilityResponse</a></pre></td>
      <td><pre>"coverage":
  "id": coverage_id
"patient":
  "id": pt_id
"status": str</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">COVERAGE_ELIGIBILITY_RESPONSE_INACTIVE</th></tr>
    <tr><td colspan="2">Occurs when an eligibility response resolves to an inactive status.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": eligibility_response_id
"type": <a href='/sdk/data-eligibility-response/#eligibilityresponse'>EligibilityResponse</a></pre></td>
      <td><pre>"coverage":
  "id": coverage_id
"patient":
  "id": pt_id
"status": str</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">COVERAGE_ELIGIBILITY_RESPONSE_FAILED</th></tr>
    <tr><td colspan="2">Occurs when an eligibility response check fails to complete (the payer response errored).</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": eligibility_response_id
"type": <a href='/sdk/data-eligibility-response/#eligibilityresponse'>EligibilityResponse</a></pre></td>
      <td><pre>"coverage":
  "id": coverage_id
"patient":
  "id": pt_id
"status": str
"errors": list[str]</pre></td>
    </tr>
  </tbody>
</table>

#### Detected Issues

<table>
  <thead>
    <tr><th colspan="2">DETECTED_ISSUE_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a detected issue is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": detected_issue_id
"type": <a href='/sdk/data-detected-issue/#detectedissue'>DetectedIssue</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DETECTED_ISSUE_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a detected issue is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": detected_issue_id
"type": <a href='/sdk/data-detected-issue/#detectedissue'>DetectedIssue</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DETECTED_ISSUE_EVIDENCE_CREATED</th></tr>
    <tr><td colspan="2">Occurs when detected issue evidence is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": detected_issue_evidence_id
"type": <a href='/sdk/data-detected-issue/#detectedissueevidence'>DetectedIssueEvidence</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DETECTED_ISSUE_EVIDENCE_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a detected issue evidence is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": detected_issue_evidence_id
"type": <a href='/sdk/data-detected-issue/#detectedissueevidence'>DetectedIssueEvidence</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

#### Devices

<table>
  <thead>
    <tr><th colspan="2">DEVICE_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a device is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": device_id
"type": <a href='/sdk/data-device/#device'>Device</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DEVICE_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a device is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": device_id
"type": <a href='/sdk/data-device/#device'>Device</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Document References

<table>
  <thead>
    <tr><th colspan="2">DOCUMENT_REFERENCE_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a document reference is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": document_reference_id
"type": None</pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DOCUMENT_REFERENCE_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a document reference is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": document_reference_id
"type": None</pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DOCUMENT_REFERENCE_DELETED</th></tr>
    <tr><td colspan="2">Occurs when a document reference is deleted.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": document_reference_id
"type": None</pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Encounters

<table>
  <thead>
    <tr><th colspan="2">ENCOUNTER_CREATED</th></tr>
    <tr><td colspan="2">Occurs when an encounter is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": encounter_id
"type": <a href='/sdk/data-encounter/#encounter'>Encounter</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ENCOUNTER_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when an encounter is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": encounter_id
"type": <a href='/sdk/data-encounter/#encounter'>Encounter</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

#### Imaging Reports

<table>
  <thead>
    <tr><th colspan="2">IMAGING_REPORT_CREATED</th></tr>
    <tr><td colspan="2">Occurs when an imaging report is entered into the data integration section of canvas.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": report_id
"type": <a href='/sdk/data-imaging/#imagingreport'>ImagingReport</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_REPORT_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when an imaging report is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": report_id
"type": <a href='/sdk/data-imaging/#imagingreport'>ImagingReport</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Immunizations

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_CREATED</th></tr>
    <tr><td colspan="2">Occurs when an immunization is created. Additional details for the immunization may become available with subsequent IMMUNIZATION_STATEMENT_UPDATED events.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": immunization_id
"type": <a href='/sdk/data-immunization/#immunization'>Immunization</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when an immunization is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": immunization_id
"type": <a href='/sdk/data-immunization/#immunization'>Immunization</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT_CREATED</th></tr>
    <tr><td colspan="2">Occurs when an immunization statement is created. Additional details for the immunization statement may become available with subsequent IMMUNIZATION_STATEMENT_UPDATED events.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": immunization_id
"type": <a href='/sdk/data-immunization/#immunization'>Immunization</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when an immunization statement is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": immunization_id
"type": <a href='/sdk/data-immunization/#immunization'>Immunization</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Instructions

<table>
  <thead>
    <tr><th colspan="2">INSTRUCTION_CREATED</th></tr>
    <tr><td colspan="2">Occurs when an instruction is created using the Instruct command. Additional details for the instruction may become available with subsequent INSTRUCTION_UPDATED events.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": instruction_id
"type": None</pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INSTRUCTION_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when an instruction is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": instruction_id
"type": None</pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Interviews

<table>
  <thead>
    <tr><th colspan="2">INTERVIEW_CREATED</th></tr>
    <tr><td colspan="2">Occurs when an interview is created using the Questionnaire command or through the Questionnaire endpoint in the FHIR API. Additional details for the interview may become available with subsequent INTERVIEW_UPDATED events.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": interview_id
"type": <a href='/sdk/data-questionnaire/#interview'>Interview</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INTERVIEW_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when an interview is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": interview_id
"type": <a href='/sdk/data-questionnaire/#interview'>Interview</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Labs

<!-- source: discussion #607 -->
<!-- REVIEW: clinical-accuracy sign-off required -->
To be notified when lab results (documents and individual records) are added to Canvas, use the lab order and report events in this section. Pair them with the <a href="/sdk/data-labs/">LabReport</a> data module to read the result details.

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a lab order is created via the Lab Order command. Additional details for the lab order may become available with subsequent LAB_ORDER_UPDATED events.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": laborder_id
"type": <a href='/sdk/data-labs/#laborder'>LabOrder</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a lab order is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": laborder_id
"type": <a href='/sdk/data-labs/#laborder'>LabOrder</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_REPORT_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a lab report is created either through Data Integration, electronic ingestion or the FHIR API.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": labreport_id
"type": <a href='/sdk/data-labs/#labreport'>LabReport</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_REPORT_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a lab report is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": labreport_id
"type": <a href='/sdk/data-labs/#labreport'>LabReport</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Medications

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_LIST_ITEM_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a medication is added for a patient.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": medication_id
"type": <a href='/sdk/data-medication/#medication'>Medication</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_LIST_ITEM_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a medication is updated for a patient.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": medication_id
"type": <a href='/sdk/data-medication/#medication'>Medication</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIPTION_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a prescription is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": prescription_id
"type": <a href='/sdk/data-prescription'>Prescription</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIPTION_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a prescription is created for a patient using the Prescribe command. Additional details for the prescription become available with subsequent PRESCRIPTION_UPDATED events.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": prescription_id
"type": <a href='/sdk/data-prescription'>Prescription</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

##### Prescription status events

The following events fire when a prescription's status changes during the e-prescribing lifecycle. These events always fire alongside a `PRESCRIPTION_CREATED` or `PRESCRIPTION_UPDATED` event. For example, when a prescription is first created, both `PRESCRIPTION_CREATED` and `PRESCRIPTION_OPENED` will fire. When a prescription's status is updated to "transmitted", both `PRESCRIPTION_UPDATED` and `PRESCRIPTION_TRANSMITTED` will fire.

These events don't form one sequence that every prescription passes through. Which ones fire depends on how the prescription is sent:

- Non-controlled prescriptions move from open to pending to ultimately accepted, or to error, firing `PRESCRIPTION_OPENED`, `PRESCRIPTION_PENDING`, and then `PRESCRIPTION_ACCEPTED` or `PRESCRIPTION_ERRORED`.
  - An error that arrives before the pharmacy accepts the prescription moves it to error. If the pharmacy accepts it later, it moves to ultimately accepted, Canvas clears its [`error_message`](/sdk/data-prescription/#prescription), and `PRESCRIPTION_ACCEPTED` fires.
  - An error that arrives after the pharmacy accepts the prescription doesn't change its status, so `PRESCRIPTION_ERRORED` doesn't fire. These errors come from Surescripts' delivery bookkeeping, such as a pharmacy refusing a second copy of a prescription it already has.
- `PRESCRIPTION_RECEIVED`, `PRESCRIPTION_SIGNED`, `PRESCRIPTION_INQUEUE`, `PRESCRIPTION_TRANSMITTED`, and `PRESCRIPTION_DELIVERED` fire only for controlled-substance prescriptions, which Canvas sends through DrFirst for electronic prescribing of controlled substances (EPCS). Each time Canvas updates one of these prescriptions from DrFirst, it records only the most recent status DrFirst reports, so a prescription can skip some of these events. Don't rely on them arriving in a fixed order.

<table>
  <thead>
    <tr><th colspan="2">PRESCRIPTION_OPENED</th></tr>
    <tr><td colspan="2">Occurs when a prescription's status is set to open. This is the default status when a prescription is first created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": prescription_id
"type": <a href='/sdk/data-prescription'>Prescription</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIPTION_PENDING</th></tr>
    <tr><td colspan="2">Occurs when a prescription's status changes to pending.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": prescription_id
"type": <a href='/sdk/data-prescription'>Prescription</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIPTION_ACCEPTED</th></tr>
    <tr><td colspan="2">Occurs when a prescription has been ultimately accepted.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": prescription_id
"type": <a href='/sdk/data-prescription'>Prescription</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIPTION_ERRORED</th></tr>
    <tr><td colspan="2">Occurs when an error occurs during prescription processing.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": prescription_id
"type": <a href='/sdk/data-prescription'>Prescription</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIPTION_CANCEL_REQUESTED</th></tr>
    <tr><td colspan="2">Occurs when a cancellation has been requested for a prescription.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": prescription_id
"type": <a href='/sdk/data-prescription'>Prescription</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIPTION_CANCELED</th></tr>
    <tr><td colspan="2">Occurs when a prescription has been successfully canceled.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": prescription_id
"type": <a href='/sdk/data-prescription'>Prescription</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIPTION_CANCEL_DENIED</th></tr>
    <tr><td colspan="2">Occurs when a cancellation request for a prescription has been denied.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": prescription_id
"type": <a href='/sdk/data-prescription'>Prescription</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIPTION_RECEIVED</th></tr>
    <tr><td colspan="2">Occurs when DrFirst has received a controlled-substance prescription.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": prescription_id
"type": <a href='/sdk/data-prescription'>Prescription</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIPTION_SIGNED</th></tr>
    <tr><td colspan="2">Occurs when DrFirst reports a controlled-substance prescription was signed.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": prescription_id
"type": <a href='/sdk/data-prescription'>Prescription</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIPTION_INQUEUE</th></tr>
    <tr><td colspan="2">Occurs when DrFirst reports a controlled-substance prescription is in queue for transmission.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": prescription_id
"type": <a href='/sdk/data-prescription'>Prescription</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIPTION_TRANSMITTED</th></tr>
    <tr><td colspan="2">Occurs when DrFirst reports a controlled-substance prescription was transmitted to the pharmacy.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": prescription_id
"type": <a href='/sdk/data-prescription'>Prescription</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIPTION_DELIVERED</th></tr>
    <tr><td colspan="2">Occurs when DrFirst reports a controlled-substance prescription was delivered to the pharmacy. Non-controlled prescriptions reach ultimately accepted instead, which fires <code>PRESCRIPTION_ACCEPTED</code>.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": prescription_id
"type": <a href='/sdk/data-prescription'>Prescription</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Refill requests

<table>
  <thead>
    <tr><th colspan="2">REFILL_REQUEST_CREATED</th></tr>
    <tr><td colspan="2">Occurs when Canvas receives a refill request from a pharmacy.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": refill_request_id
"type": <a href='/sdk/data-refill-request/#refillrequest'>RefillRequest</a></pre></td>
      <td><pre>"patient":  # present only when the request is filed on a chart
   "id": <a href='/sdk/data-patient/#patient'>pt_id</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL_REQUEST_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a refill request is updated, such as when it's reassigned or ignored.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": refill_request_id
"type": <a href='/sdk/data-refill-request/#refillrequest'>RefillRequest</a></pre></td>
      <td><pre>"patient":  # present only when the request is filed on a chart
   "id": <a href='/sdk/data-patient/#patient'>pt_id</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL_REQUEST_ASSIGNEE_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a refill request is assigned to a different staff member, including through the <a href="/sdk/effect-update-refill-request/"><code>UpdateRefillRequest</code></a> effect. It fires only when the assignee changes, not when a request is first received. The context holds the assignee from before the change. Its <code>id</code> is <code>null</code> when the request had no assignee. To read the new assignee, get the refill request and check its <a href="/sdk/data-refill-request/#refillrequest"><code>staff</code></a> attribute.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": refill_request_id
"type": <a href='/sdk/data-refill-request/#refillrequest'>RefillRequest</a></pre></td>
      <td><pre>"previous":
  "id": <a href='/sdk/data-staff/#staff'>staff_id</a> | null</pre></td>
    </tr>
  </tbody>
</table>

#### Surescripts

Surescripts response events fire when the platform receives a response from Surescripts after a corresponding request effect is executed. These events let plugins react to insurance eligibility checks and other Surescripts services.

<table>
  <thead>
    <tr><th colspan="2">SURESCRIPTS_ELIGIBILITY_RESPONSE</th></tr>
    <tr><td colspan="2">Occurs when Surescripts returns an eligibility response after a <code>SendSurescriptsEligibilityRequestEffect</code> is executed. The response contains the patient's insurance plan information and coverage details. See <a href='/sdk/effect-surescripts/#handling-eligibility-responses'>Handling Eligibility Responses</a> for the typed response data classes and an example handler.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>empty</pre></td>
      <td><pre>"correlation_id": str
"patient_id": str
"plans": list[dict]
"error": str or None</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SURESCRIPTS_BENEFITS_RESPONSE</th></tr>
    <tr><td colspan="2">Occurs when Surescripts returns a benefits response after a <code>SendSurescriptsBenefitsRequestEffect</code> is executed. The response contains formulary and coverage details for the requested medication, including copays, quantity limits, and therapeutic alternatives. See <a href='/sdk/effect-surescripts/#handling-benefits-responses'>Handling Benefits Responses</a> for the typed response data classes and an example handler.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>empty</pre></td>
      <td><pre>"correlation_id": str
"patient_id": str
"medication_ndc": str
"coverages": list[dict]
"error": str or None</pre></td>
    </tr>
  </tbody>
</table>

#### Messaging

<table>
  <thead>
    <tr><th colspan="2">MESSAGE_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a message (patient/practitioner communication) is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": message_id
"type": <a href='/sdk/data-message/#message'>Message</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MESSAGE_TEAM_ASSIGNED</th></tr>
    <tr><td colspan="2">Occurs when a message is created with a team, and each time a message's team is assigned, changed, or cleared, including by the <a href='/sdk/effect-messages/#assignmessageteam'><code>AssignMessageTeam</code></a> effect. Deleting a team emits this event for each of its messages, with <code>team</code> set to null. A save that leaves the team unchanged does not emit it. <code>team</code> is null when the message was unassigned, and <code>previous_team</code> is null when it had no team before. <code>patient</code> is the chart the message is filed on. For a message a family member sent through <a href='/sdk/patient-portal/#family-portal-access'>family portal access</a>, <code>sender</code> is the family member's own patient id, or null when they have no chart of their own.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": message_id
"type": <a href='/sdk/data-message/#message'>Message</a></pre></td>
      <td><pre>"message": <a href='/sdk/data-message/#message'>Message</a>
  "id": message_id
  "sender": str | null, the id of the <a href='/sdk/data-patient/'>Patient</a> or <a href='/sdk/data-staff/'>Staff</a> who sent it
  "recipient": str | null, the id of the <a href='/sdk/data-patient/'>Patient</a> or <a href='/sdk/data-staff/'>Staff</a> it was sent to
  "read": datetime str | null
"team": <a href='/sdk/data-team/'>Team</a> | null
  "id": team_id
  "name": str
"previous_team": <a href='/sdk/data-team/'>Team</a> | null
  "id": team_id
  "name": str
"patient": <a href='/sdk/data-patient/'>Patient</a>
  "id": pt_id
"assigned_at": datetime str</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MESSAGE_TRANSMISSION_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a message transmission record is created. Message transmissions track delivery attempts and status for messages sent through various channels (SMS, email, etc.).</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": message_transmission_id
"type": <a href='/sdk/data-message/#messagetransmission'>MessageTransmission</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MESSAGE_TRANSMISSION_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a message transmission record is updated (e.g., when delivery status changes).</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": message_transmission_id
"type": <a href='/sdk/data-message/#messagetransmission'>MessageTransmission</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

#### Notes

<table>
  <thead>
    <tr><th colspan="2">NOTE_STATE_CHANGE_EVENT_CREATED</th></tr>
    <tr><td colspan="2">Occurs as a note traverses through its state machine. This event can be used when looking at any changes to the <a href="/sdk/data-note/#notestates">note state</a>, including locking and unlocking.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": nsce_id
"type": NoteStateChangeEvent</pre></td>
      <td><pre>"note_id": note_id,
"patient_id": pt_id,
"state": <a href="/sdk/data-note/#notestates">str</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">NOTE_STATE_CHANGE_EVENT_PRE_CREATE</th></tr>
    <tr><td colspan="2">Occurs <b>before</b> a note state change event is created. This event allows protocols to perform validation and block the note state change if needed. If an <a href="/sdk/effect-event-validation-error"><code>EventValidationError</code></a> effect is returned, the note state change event is aborted and the error message is surfaced to the user.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": nsce_id
"type": NoteStateChangeEvent</pre></td>
      <td><pre>"note_id": note_id,
"patient_id": pt_id,
"state": <a href="/sdk/data-note/#notestates">str</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">NOTE_STATE_CHANGE_EVENT_UPDATED</th></tr>
    <!-- source: discussion #1233 -->
    <tr><td colspan="2">Occurs when a note state change event is updated. After a note is locked, or signed for note types that require a signature, Canvas generates an archived PDF of the note in the background and saves it on that lock or sign event. That fires this event <b>twice</b>: once when the note's snapshot is saved and once when the PDF is saved.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": nsce_id
"type": NoteStateChangeEvent</pre></td>
      <td><pre>"note_id": note_id,
"patient_id": pt_id,
"state": <a href="/sdk/data-note/#notestates">str</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">NOTE_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a note is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": note_id
"type": <a href='/sdk/data-note/'>Note</a></pre></td>
      <td><pre>"patient":
    "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<a id="note_updated"></a>
<table>
  <thead>
    <tr><th colspan="2">NOTE_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a note is updated, including changes to fields, commands, or body content, and when a staff member changes its state, such as locking or signing it. <code>user.id</code> is the id of the note's <a href="/sdk/data-note/#note"><code>last_modified_by_staff</code></a>, so after a state change it identifies the staff member who made it. The context has no <code>user</code> when the note has no last editor.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": note_id
"type": <a href='/sdk/data-note/'>Note</a></pre></td>
      <td><pre>"patient":
    "id": pt_id
"user":
    "id": staff_key</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">NOTE_OPENED</th></tr>
    <tr><td colspan="2">Fires when a provider expands a note in the patient chart. The context includes the note's ID.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": patient_key
"type": Patient</pre></td>
      <td><pre>"note": {"id": note_uuid},
"user": {
  "type": str,
  "id": user_id
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">NOTE_CLOSED</th></tr>
    <tr><td colspan="2">Fires when a provider collapses a note that was previously open. The context includes the note's ID.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": patient_key
"type": Patient</pre></td>
      <td><pre>"note": {"id": note_uuid},
"user": {
  "type": str,
  "id": user_id
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">NOTE_SUPERVISING_PROVIDER_CHANGED</th></tr>
    <tr><td colspan="2">Occurs when a note's supervising provider is changed, including changes made in the note header's provider form and by a <a href="/sdk/effect-notes/#update-note">Note update effect</a>. The context includes the previous supervising provider's Staff ID, or <code>null</code> if the note previously had no supervising provider. The event fires after the change is saved, and the note header's supervising provider list has no search hook, so a plugin can't filter that list or block the change. To keep notes to an approved set of supervisors, respond with a Note update effect that sets the value back; see <a href="/sdk/effect-notes/#restricting-a-notes-supervising-provider">Restricting a note's supervising provider</a>.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": note_id
"type": <a href='/sdk/data-note/'>Note</a></pre></td>
      <td><pre>"previous": null | {
  "id": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">GET_NOTE_RESTRICTIONS</th></tr>
    <tr><td colspan="2">Fires every time a note is opened or its restrictions are refetched. Plugins respond with a <a href="/sdk/effect-note-restrictions/"><code>NoteRestrictionsEffect</code></a> to control whether the user can edit the note, whether the content is blurred, and what banner message is displayed. If no plugin responds, the note is unrestricted by default.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": note.id
"type": <a href="/sdk/data-note/">Note</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

#### Note Metadata

<table>
  <thead>
    <tr><th colspan="2">NOTE_METADATA_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a note's metadata is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": notemetadata_id
"type": <a href='/sdk/data-note/#notemetadata'>NoteMetadata</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">NOTE_METADATA_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a note's metadata is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": notemetadata_id
"type": <a href='/sdk/data-note/#notemetadata'>NoteMetadata</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

#### Letters

<table>
  <thead>
    <tr><th colspan="2">LETTER_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a letter is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": letter_id
"type": <a href='/sdk/data-letter/'>Letter</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LETTER_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a letter is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": letter_id
"type": <a href='/sdk/data-letter/'>Letter</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LETTER_ACTION_EVENT_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a letter is printed or faxed. A print fires it only after the letter's PDF renders, so a print that fails to render fires nothing. For a fax, <code>delivered_by_fax</code> on the target is still <code>None</code>.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": letter_action_event_id
"type": <a href='/sdk/data-letter-action-event/'>LetterActionEvent</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LETTER_ACTION_EVENT_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when the faxing service reports whether a letter fax was delivered, and again if a later report changes the outcome or its message. See <a href="/sdk/data-fax/#delivery-status">delivery status</a>.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": letter_action_event_id
"type": <a href='/sdk/data-letter-action-event/'>LetterActionEvent</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

#### Faxed Documents

Canvas records an action event each time a note, referral, imaging order, lab order, or integration task is faxed, including faxes a plugin sends with the [Fax Note effect](/sdk/effect-notes/#fax-note). Letters have their own [letter action events](#letters).

- The `_CREATED` event fires when the fax is submitted. `delivered_by_fax` on the target is still `None`.
- The `_UPDATED` event fires when the faxing service reports the outcome. Read `delivered_by_fax` and `fax_result_msg` on the target; see [delivery status](/sdk/data-fax/#delivery-status).

A later report that changes the outcome or its message fires `_UPDATED` again, so a plugin that retries failed faxes should retry each action event only once.

<table>
  <thead>
    <tr><th colspan="2">NOTE_ACTION_EVENT_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a note is faxed.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": note_action_event_id
"type": <a href='/sdk/data-fax/#noteactionevent'>NoteActionEvent</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">NOTE_ACTION_EVENT_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when the faxing service reports whether a note fax was delivered.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": note_action_event_id
"type": <a href='/sdk/data-fax/#noteactionevent'>NoteActionEvent</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_ACTION_EVENT_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a referral is faxed.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": referral_action_event_id
"type": <a href='/sdk/data-fax/#referralactionevent'>ReferralActionEvent</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_ACTION_EVENT_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when the faxing service reports whether a referral fax was delivered.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": referral_action_event_id
"type": <a href='/sdk/data-fax/#referralactionevent'>ReferralActionEvent</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER_ACTION_EVENT_CREATED</th></tr>
    <tr><td colspan="2">Occurs when an imaging order is faxed.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": imaging_order_action_event_id
"type": <a href='/sdk/data-fax/#imagingorderactionevent'>ImagingOrderActionEvent</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER_ACTION_EVENT_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when the faxing service reports whether an imaging order fax was delivered.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": imaging_order_action_event_id
"type": <a href='/sdk/data-fax/#imagingorderactionevent'>ImagingOrderActionEvent</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_ACTION_EVENT_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a lab order is faxed.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": lab_order_action_event_id
"type": <a href='/sdk/data-fax/#laborderactionevent'>LabOrderActionEvent</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_ACTION_EVENT_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when the faxing service reports whether a lab order fax was delivered.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": lab_order_action_event_id
"type": <a href='/sdk/data-fax/#laborderactionevent'>LabOrderActionEvent</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INTEGRATION_TASK_ACTION_EVENT_CREATED</th></tr>
    <tr><td colspan="2">Occurs when an integration task is faxed.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": integration_task_action_event_id
"type": <a href='/sdk/data-fax/#integrationtaskactionevent'>IntegrationTaskActionEvent</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INTEGRATION_TASK_ACTION_EVENT_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when the faxing service reports whether an integration task fax was delivered.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": integration_task_action_event_id
"type": <a href='/sdk/data-fax/#integrationtaskactionevent'>IntegrationTaskActionEvent</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

#### Observations

<table>
  <thead>
    <tr><th colspan="2">OBSERVATION_CREATED</th></tr>
    <tr><td colspan="2">Occurs when an observation is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": observation_id
"type": <a href='/sdk/data-observation/#observation'>Observation</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">OBSERVATION_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when an observation is updated. An <a href='/sdk/effect-observation/#update--effect'>Observation <code>update()</code> effect</a> that changes nothing doesn't send this event.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": observation_id
"type": <a href='/sdk/data-observation/#observation'>Observation</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Portal Invitations

These events follow a patient portal invite or password reset link through its life. Each one targets the link's <a href='/sdk/data-portal-invitation/#portalinvitation'>PortalInvitation</a> record. They don't fire for portal notification links.

<table>
  <thead>
    <tr><th colspan="2">PORTAL_INVITATION_CREATED</th></tr>
    <tr><td colspan="2">Occurs when Canvas sends a portal invite or password reset link, or when a plugin mints one with <a href='/sdk/utils/#getting-a-patient-portal-login-link'><code>patient_portal_http.get_login_url()</code></a>. Canvas fires the event for a link it sends only after the text or email is accepted for delivery. If the send fails, or the patient has no phone number or email, the link's PortalInvitation record still exists but no event fires. A family member's or representative's invite or reset link goes to each email address and phone number Canvas has for them, and the event fires once for the link when at least one send is accepted. A minted link fires the event right away, because Canvas doesn't know whether the plugin delivers it.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": portal_invitation_id
"type": <a href='/sdk/data-portal-invitation/#portalinvitation'>PortalInvitation</a></pre></td>
      <td><pre>"user_dbid": int, the dbid of the <a href='/sdk/data-canvasuser/'>CanvasUser</a> the link signs in
"patient_id": str | null, the id of the <a href='/sdk/data-patient/'>Patient</a> whose login it is, or null for a representative's login
"origin": str, <code>native</code> when Canvas sent the link by SMS or email, or <code>utility</code> when it was minted for someone else to deliver</pre></td>
    </tr>
  </tbody>
</table>

{% include alert.html type="warning" content="A handler for <code>PORTAL_INVITATION_CREATED</code> can't return <code>SendInviteEffect</code>. Sending an invite creates a new link, which would fire the event again. When a plugin returns that effect for this event, Canvas drops all the effects the plugin returned for it." %}

<table>
  <thead>
    <tr><th colspan="2">PORTAL_INVITATION_OPENED</th></tr>
    <tr><td colspan="2">Occurs the first time the link is opened successfully. Later opens of the same link don't send it again.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": portal_invitation_id
"type": <a href='/sdk/data-portal-invitation/#portalinvitation'>PortalInvitation</a></pre></td>
      <td><pre>"user_dbid": int, the dbid of the <a href='/sdk/data-canvasuser/'>CanvasUser</a> the link signs in
"patient_id": str | null, the id of the <a href='/sdk/data-patient/'>Patient</a> whose login it is, or null for a representative's login</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PORTAL_INVITATION_CLAIMED</th></tr>
    <tr><td colspan="2">Occurs when the link is used to set a password.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": portal_invitation_id
"type": <a href='/sdk/data-portal-invitation/#portalinvitation'>PortalInvitation</a></pre></td>
      <td><pre>"user_dbid": int, the dbid of the <a href='/sdk/data-canvasuser/'>CanvasUser</a> the link signs in
"patient_id": str | null, the id of the <a href='/sdk/data-patient/'>Patient</a> whose login it is, or null for a representative's login</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PORTAL_INVITATION_REJECTED</th></tr>
    <tr><td colspan="2">Occurs when someone opens the link and Canvas can't use it. <code>reason</code> says why, and is also stored on the invitation's <code>last_rejection_reason</code>. Reopening a link that was already used to set a password sends <code>already_claimed</code>, and a link that lapsed without being claimed sends <code>expired</code>. Either way, the patient sees the same expired-link screen.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": portal_invitation_id
"type": <a href='/sdk/data-portal-invitation/#portalinvitation'>PortalInvitation</a></pre></td>
      <td><pre>"user_dbid": int, the dbid of the <a href='/sdk/data-canvasuser/'>CanvasUser</a> the link signs in
"patient_id": str | null, the id of the <a href='/sdk/data-patient/'>Patient</a> whose login it is, or null for a representative's login
"reason": str, a <a href='/sdk/data-portal-invitation/#portalinvitationrejectionreason'>PortalInvitationRejectionReason</a> value: <code>expired</code>, <code>different_account</code>, or <code>already_claimed</code></pre></td>
    </tr>
  </tbody>
</table>

#### Protocol Overrides

<table>
  <thead>
    <tr><th colspan="2">PROTOCOL_OVERRIDE_CREATED</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": protocoloverride_id
"type": <a href='/sdk/data-protocol-override/#protocoloverride'>ProtocolOverride</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PROTOCOL_OVERRIDE_UPDATED</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": protocoloverride_id
"type": <a href='/sdk/data-protocol-override/#protocoloverride'>ProtocolOverride</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PROTOCOL_OVERRIDE_DELETED</th></tr>
    <tr><td colspan="2">This event does not fire. When a protocol override is removed, Canvas sends <code>PROTOCOL_OVERRIDE_UPDATED</code> instead, and the override's <code>deleted</code> field is <code>true</code>.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": protocoloverride_id
"type": <a href='/sdk/data-protocol-override/#protocoloverride'>ProtocolOverride</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Referral Reports

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_REPORT_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a specialist consult report is created in Data Integration.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": referralreport_id
"type": <a href='/sdk/data-referral/#referralreport'>ReferralReport</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_REPORT_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a specialist consult report is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": referralreport_id
"type": <a href='/sdk/data-referral/#referralreport'>ReferralReport</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Tasks

<table>
  <thead>
    <tr><th colspan="2">TASK_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a task is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": task_id
"type": <a href='/sdk/data-task/#task'>Task</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a task is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": task_id
"type": <a href='/sdk/data-task/#task'>Task</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_COMMENT_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a comment is added to a task.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": taskcomment_id
"type": <a href='/sdk/data-task/#taskcomment'>TaskComment</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_COMMENT_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a comment for a task is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": taskcomment_id
"type": <a href='/sdk/data-task/#taskcomment'>TaskComment</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_COMMENT_DELETED</th></tr>
    <tr><td colspan="2">Occurs when a comment for a task is removed.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": taskcomment_id
"type": <a href='/sdk/data-task/#taskcomment'>TaskComment</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_LABELS_ADJUSTED</th></tr>
    <!-- source: discussion #640 -->
    <tr><td colspan="2">Occurs when a label is added to or removed from a task, including from the task panel. <strong>Note:</strong> unlike the other <code>TASK_*</code> events, the target of this event is the <code>TaskLabel</code> that changed — <em>not</em> the task. The affected task's ID is available in the context object as <code>task.id</code> (use that to load the task, e.g. <code>Task.objects.get(id=self.event.context["task"]["id"])</code>), and <code>action</code> tells you whether the label was <code>add</code>ed or <code>remove</code>d.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": task_label_id
"type": <a href='/sdk/data-task/#tasklabel'>TaskLabel</a></pre></td>
      <td><pre>"patient":
   "id": pt_id
"task":
    "id": task_id
"action": literal["add", "remove"]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_COMPLETED</th></tr>
    <tr><td colspan="2">Occurs when a task is set to completed.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": task_id
"type": <a href='/sdk/data-task/#task'>Task</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_CLOSED</th></tr>
    <tr><td colspan="2">Occurs when a task is set to closed.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": task_id
"type": <a href='/sdk/data-task/#task'>Task</a></pre></td>
      <td><pre>"patient":
   "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Task Metadata

<table>
  <thead>
    <tr><th colspan="2">TASK_METADATA_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a task's metadata is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": taskmetadata_id
"type": <a href='/sdk/data-task/#taskmetadata'>TaskMetadata</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_METADATA_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a task's metadata is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": taskmetadata_id
"type": <a href='/sdk/data-task/#taskmetadata'>TaskMetadata</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

#### Staff

<table>
  <thead>
    <tr><th colspan="2">STAFF_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a staff is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": staff_id
"type": <a href='/sdk/data-staff/#staff'>Staff</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STAFF_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a field on a staff member's <a href='/sdk/data-staff/#staff'>Staff</a> record changes, and when one of their <a href='/sdk/data-staff/#stafflicense'>licenses</a> is added, changed, or removed. A save that changes no field on the record doesn't emit it. Adding or removing a role doesn't emit it, and neither does changing an address or contact point. To read a staff member's current roles, query <a href='/sdk/data-staff/#staffrole'><code>Staff.roles</code></a>.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": staff_id
"type": <a href='/sdk/data-staff/#staff'>Staff</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STAFF_ACTIVATED</th></tr>
    <tr><td colspan="2">Occurs when a staff record is created with active=True, or a staff record's active field is updated from False to True.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": staff_id
"type": <a href='/sdk/data-staff/#staff'>Staff</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STAFF_DEACTIVATED</th></tr>
    <tr><td colspan="2">Occurs when a staff record's active field is updated from True to False.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": staff_id
"type": <a href='/sdk/data-staff/#staff'>Staff</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

#### Staff External Identifier

<table>
  <thead>
    <tr><th colspan="2">STAFF_EXTERNAL_IDENTIFIER_CREATED</th></tr>
    <tr><td colspan="2">Occurs when an external identifier is created for a staff member.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": staffexternalidentifier_id
"type": <a href='/sdk/data-staff/#staffexternalidentifier'>StaffExternalIdentifier</a></pre></td>
      <td><pre>"staff":
    "id": staff_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STAFF_EXTERNAL_IDENTIFIER_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when an external identifier for a staff member is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": staffexternalidentifier_id
"type": <a href='/sdk/data-staff/#staffexternalidentifier'>StaffExternalIdentifier</a></pre></td>
      <td><pre>"staff":
    "id": staff_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STAFF_EXTERNAL_IDENTIFIER_DELETED</th></tr>
    <tr><td colspan="2">Occurs when an external identifier for a staff member is deleted.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": staffexternalidentifier_id
"type": <a href='/sdk/data-staff/#staffexternalidentifier'>StaffExternalIdentifier</a></pre></td>
      <td><pre>"staff":
    "id": staff_id</pre></td>
    </tr>
  </tbody>
</table>

#### Staff Metadata

<table>
  <thead>
    <tr><th colspan="2">STAFF_METADATA_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a staff member's metadata is created.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": staffmetadata_id
"type": <a href='/sdk/data-staff/#staffmetadata'>StaffMetadata</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STAFF_METADATA_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a staff member's metadata is updated.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": staffmetadata_id
"type": <a href='/sdk/data-staff/#staffmetadata'>StaffMetadata</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STAFF_METADATA_DELETED</th></tr>
    <tr><td colspan="2">Occurs when a staff member's metadata is deleted.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": staffmetadata_id
"type": <a href='/sdk/data-staff/#staffmetadata'>StaffMetadata</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

#### Vital Signs

<table>
  <thead>
    <tr><th colspan="2">VITAL_SIGN_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a vitals entry is created for a patient using the vitals command. Additional details for the vitals become available with subsequent VITAL_SIGN_UPDATED events.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": vitalsign_id
"type": None</pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VITAL_SIGN_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a vitals entry is updated for a patient.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": vitalsign_id
"type": None</pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

### Command lifecycle events

These events fire during the command lifecycle.

#### Generic events

<table>
  <colgroup>
    <col width="40%"/>
    <col width="60%"/>
  </colgroup>
  <thead>
    <th>Event</th>
    <th>Occurs when</th>
  </thead>
  <tbody>
    <tr>
      <td>PRE_COMMAND_ORIGINATE</td>
      <td>Before any command is entered into a note.</td>
    </tr>
    <tr>
      <td>POST_COMMAND_ORIGINATE</td>
      <td>After any command is entered into a note.</td>
    </tr>
    <tr>
      <td>PRE_COMMAND_UPDATE</td>
      <td>Before the data in any command is updated.</td>
    </tr>
    <tr>
      <td>POST_COMMAND_UPDATE</td>
      <td>After the data in any command is updated.</td>
    </tr>
    <tr>
      <td>PRE_COMMAND_COMMIT</td>
      <td>Before any command is committed.</td>
    </tr>
    <tr>
      <td>POST_COMMAND_COMMIT</td>
      <td>After any command is committed.</td>
    </tr>
    <tr>
      <td>PRE_COMMAND_DELETE</td>
      <td>Before any command is deleted.</td>
    </tr>
    <tr>
      <td>POST_COMMAND_DELETE</td>
      <td>After any command is deleted.</td>
    </tr>
    <tr>
      <td>PRE_COMMAND_ENTER_IN_ERROR</td>
      <td>Before any command is marked as entered in error.</td>
    </tr>
    <tr>
      <td>POST_COMMAND_ENTER_IN_ERROR</td>
      <td>After any command is marked as entered in error.</td>
    </tr>
    <tr>
      <td>PRE_COMMAND_EXECUTE_ACTION</td>
      <td>Before an action is executed on any command.</td>
    </tr>
    <tr>
      <td>POST_COMMAND_EXECUTE_ACTION</td>
      <td>After an action is executed on any command.</td>
    </tr>
    <tr>
      <td>POST_COMMAND_INSERTED_INTO_NOTE</td>
      <td>After a user adds a command to a note in the Canvas UI. Commands added by a plugin effect or through the FHIR API do not fire this event.</td>
    </tr>
    <tr>
      <td>AVAILABLE_ACTIONS</td>
      <td>When a command is rendered in the UI, after any update to data, state, or other changes</td>
    </tr>
  </tbody>
</table>

##### Transaction Behavior

Pre-event handlers (`PRE_COMMAND_ORIGINATE`, `PRE_COMMAND_COMMIT`, `PRE_COMMAND_UPDATE`) run synchronously inside the same database transaction as the command operation. Your handler can perform validation or modify data, and if it raises an exception, both your changes and the command operation roll back together.

Post-event handlers (`POST_COMMAND_ORIGINATE`, `POST_COMMAND_COMMIT`, `POST_COMMAND_UPDATE`) use Django's `on_commit` mechanism and execute only after the outermost transaction commits successfully. If you wrap a command operation inside a `transaction.atomic()` block, the post-event handlers won't fire until that outer transaction commits.

This model lets you combine command operations with other database writes in a single atomic unit. You can originate a command and update related records together, knowing that either all operations succeed or none do.

See [Transactions](/sdk/custom-data-transactions/) for more on using `transaction.atomic()` in your plugins.

##### Context Overview

Each command lifecycle event provides specific context to the handler, depending on the stage of the command lifecycle.

**Base Context (All Events Except `PRE_COMMAND_ORIGINATE`)**:

```json
{
  "note": { "uuid": "note-123" },
  "patient": { "id": "patient-123" },
  "fields": { "key": "value" }
}
```

- `note.uuid`: The unique identifier of the note associated with the command.
- `patient.id`: The unique identifier of the patient associated with the note.
- `fields`: A dictionary containing command-specific details. See examples for each command.

**`PRE_COMMAND_ORIGINATE` Context**:
Since the command is not yet connected to a note, the `PRE_COMMAND_ORIGINATE` event context only includes:

```json
{
  "fields": { "key": "value" }
}
```

- `fields`: Contains details specific to the command being originated.

<!-- source: discussion #966 -->
##### Accessing structured plan / treatment plan data

If you want the structured contents of a finished note, such as a treatment plan or care plan, read its commands rather than parsing the rendered <a href="/sdk/data-document-reference/">DocumentReference</a> PDF. Use the command lifecycle events above with the <a href="/sdk/data-command/">Command</a> data model: read a note's commands with `note.commands.all()` and branch on each command's type. <a href="/sdk/commands/#plan">Plan</a>, <a href="/sdk/commands/#prescribe">Prescribe</a>, <a href="/sdk/commands/#followup">Follow-up</a>, <a href="/sdk/commands/#task">Task</a>, and Instruct commands carry most plan data.

<!-- source: discussion #501 -->
##### Post-originate versus inserted-into-note events

The two event families catch different writes:

- **`POST_ORIGINATE`** fires whenever a command is created, however it was written: in the Canvas UI, through the FHIR API, or by a plugin effect. Use it to react to every new command, or to **edit** the command that triggered it.
- **`POST_INSERTED_INTO_NOTE`** (the per-command `*__POST_INSERTED_INTO_NOTE` events and `POST_COMMAND_INSERTED_INTO_NOTE`) fires only when a user inserts a command into the note body in the Canvas UI. Use it to respond to a clinician's action in the note, such as adding related commands next to the one they inserted.

<!-- source: discussion #669 -->
##### Avoiding recursion in post-update handlers

{% include alert.html type="warning" content="A handler that responds to a command's <code>*__POST_UPDATE</code> event and edits that same command can loop forever. The edit updates the command, which fires <code>POST_UPDATE</code> again, which edits it again." %}

Every `POST_UPDATE` handler that edits its own command needs a guard that returns no effects once the command already holds what you would set:

1. **Compare before you edit.** Read the field from the event's `fields` context. If it already has the value you would write, return `[]`.
2. **For values you compute from other inputs, cache what you used.** Store the inputs under a key such as `f"plan-update:{command_id}"` with the [cache](/sdk/caching/). On each event, return `[]` if the cached inputs match the current event. Only when they differ, update the cache and return the edit.

```python?partial=true
from canvas_sdk.commands import PlanCommand
from canvas_sdk.effects import Effect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler

STANDARD_NARRATIVE = "Follow up in two weeks."


class StandardizePlanNarrative(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.PLAN_COMMAND__POST_UPDATE)

    def compute(self) -> list[Effect]:
        narrative = self.context["fields"].get("narrative")
        # The guard: the edit below fires POST_UPDATE again, so stop once it is applied.
        if not narrative or narrative == STANDARD_NARRATIVE:
            return []
        return [PlanCommand(command_uuid=self.target, narrative=STANDARD_NARRATIVE).edit()]
```

When the value comes from other data, cache the inputs instead. This handler writes a follow-up date into the plan, computed from the note's date of service. Its own edit fires `POST_UPDATE` again, finds the same inputs in the cache, and stops. A clinician's later edit to the narrative also leaves it alone, until the date of service changes:

```python?partial=true
from datetime import timedelta

from canvas_sdk.caching.plugins import get_cache
from canvas_sdk.commands import PlanCommand
from canvas_sdk.effects import Effect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.v1.data import Command


class FollowUpDateInPlan(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.PLAN_COMMAND__POST_UPDATE)

    def compute(self) -> list[Effect]:
        note = Command.objects.get(id=self.target).note
        inputs = note.datetime_of_service.isoformat()

        cache = get_cache()
        key = f"plan-update:{self.target}"
        # The guard: stop when this command was already updated from these inputs.
        if cache.get(key) == inputs:
            return []
        cache.set(key, inputs)

        follow_up = (note.datetime_of_service + timedelta(days=14)).date()
        narrative = f"Follow up on {follow_up.isoformat()}."
        return [PlanCommand(command_uuid=self.target, narrative=narrative).edit()]
```

---

#### Add Condition Command

<table>
  <thead>
    <tr><th colspan="2">ADD_CONDITION_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "comments": str
  "category_type": str
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADD_CONDITION_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "comments": str
  "category_type": str
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADD_CONDITION_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "comments": str
  "category_type": str
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADD_CONDITION_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADD_CONDITION_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "comments": str
  "category_type": str
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADD_CONDITION_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "comments": str
  "category_type": str
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADD_CONDITION_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "comments": str
  "category_type": str
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADD_CONDITION_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "comments": str
  "category_type": str
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADD_CONDITION_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "comments": str
  "category_type": str
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADD_CONDITION_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "comments": str
  "category_type": str
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADD_CONDITION_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "comments": str
  "category_type": str
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADD_CONDITION_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "comments": str
  "category_type": str
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADD_CONDITION_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "comments": str
  "category_type": str
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADD_CONDITION_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "comments": str
  "category_type": str
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADD_CONDITION_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "comments": str
  "category_type": str
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADD_CONDITION__CONDITION__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADD_CONDITION__CONDITION__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[<a href='#conditionsearchresult'>ConditionSearchResult</a>]</pre></td>
    </tr>
  </tbody>
</table>

#### Adjust Prescription Command

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "change_medication_to": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "change_medication_to": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "change_medication_to": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "change_medication_to": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "change_medication_to": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "change_medication_to": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "change_medication_to": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "change_medication_to": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "change_medication_to": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "change_medication_to": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "change_medication_to": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "change_medication_to": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "change_medication_to": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION__INDICATIONS__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION__INDICATIONS__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION__PHARMACY__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION__PHARMACY__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION__PRESCRIBE__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[<a href='#medicationsearchresult'>MedicationSearchResult</a>]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION__PRESCRIBE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION__CHANGE_MEDICATION_TO__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[<a href='#medicationsearchresult'>MedicationSearchResult</a>]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION__CHANGE_MEDICATION_TO__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION__SUPERVISING_PROVIDER__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION__SUPERVISING_PROVIDER__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION__PRESCRIBER__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ADJUST_PRESCRIPTION__PRESCRIBER__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Allergy Command

<table>
  <thead>
    <tr><th colspan="2">ALLERGY_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "severity": str
  "narrative": str
  "approximate_date":
    "input": str
    "date": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ALLERGY_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "severity": str
  "narrative": str
  "approximate_date":
    "input": str
    "date": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ALLERGY_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "severity": str
  "narrative": str
  "approximate_date":
    "input": str
    "date": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ALLERGY_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ALLERGY_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "severity": str
  "narrative": str
  "approximate_date":
    "input": str
    "date": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ALLERGY_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "severity": str
  "narrative": str
  "approximate_date":
    "input": str
    "date": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ALLERGY_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "severity": str
  "narrative": str
  "approximate_date":
    "input": str
    "date": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ALLERGY_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "severity": str
  "narrative": str
  "approximate_date":
    "input": str
    "date": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ALLERGY_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "severity": str
  "narrative": str
  "approximate_date":
    "input": str
    "date": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ALLERGY_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "severity": str
  "narrative": str
  "approximate_date":
    "input": str
    "date": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ALLERGY_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "severity": str
  "narrative": str
  "approximate_date":
    "input": str
    "date": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ALLERGY_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "severity": str
  "narrative": str
  "approximate_date":
    "input": str
    "date": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ALLERGY_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "severity": str
  "narrative": str
  "approximate_date":
    "input": str
    "date": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ALLERGY_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "severity": str
  "narrative": str
  "approximate_date":
    "input": str
    "date": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ALLERGY_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "severity": str
  "narrative": str
  "approximate_date":
    "input": str
    "date": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ALLERGY__ALLERGY__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[<a href='#allergysearchresult'>AllergySearchResult</a>]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ALLERGY__ALLERGY__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Assess Command

<a id="assess_command__condition_selected"></a>
<table>
  <thead>
    <tr><th colspan="2">ASSESS_COMMAND__CONDITION_SELECTED</th></tr>
    <tr><td colspan="2">Occurs when an Assess command's condition is set to a condition already on the patient's chart, either by a clinician picking it or by a plugin editing the command with <code>condition_id</code>. <code>data.condition</code> holds the condition's <code>id</code> and its <code>codings</code>. Setting the condition to an ICD-10 code sends <a href="#assess_command__icd10_code_selected"><code>ASSESS_COMMAND__ICD10_CODE_SELECTED</code></a> instead. Clearing the field sends neither event, and neither event fires when a plugin originates an Assess command with the condition already set.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "approximate_date_of_onset":
    "input": str
    "date": str
  "show_in_problem_list": bool
  "category_domain": str
  "background": str
  "status": str
  "narrative": str
"data":
  "condition":
    "id": condition_id
    "codings":
      "code": str
      "system": str
      "display": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<a id="assess_command__icd10_code_selected"></a>
<table>
  <thead>
    <tr><th colspan="2">ASSESS_COMMAND__ICD10_CODE_SELECTED</th></tr>
    <tr><td colspan="2">Occurs when an Assess command's condition is set to an ICD-10 code rather than a charted condition, either by a clinician picking a code the patient doesn't have charted or by a plugin editing the command with <code>icd10_code</code>. No condition is attached until commit, so <code>data.codings</code> holds the code. A plugin edit sends this event even when the patient already has a condition with that code; the clinician's search shows the charted condition in that case, so a clinician's pick sends <a href="#assess_command__condition_selected"><code>ASSESS_COMMAND__CONDITION_SELECTED</code></a>. Committing the command reuses the patient's charted condition with that code, or records a new one. The event doesn't fire when a plugin originates an Assess command with <code>icd10_code</code> already set.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "approximate_date_of_onset":
    "input": str
    "date": str
  "show_in_problem_list": bool
  "category_domain": str
  "background": str
  "status": str
  "narrative": str
"data":
  "codings":
    "code": str
    "system": str
    "display": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "approximate_date_of_onset":
    "input": str
    "date": str
  "show_in_problem_list": bool
  "category_domain": str
  "background": str
  "status": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "approximate_date_of_onset":
    "input": str
    "date": str
  "show_in_problem_list": bool
  "category_domain": str
  "background": str
  "status": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "approximate_date_of_onset":
    "input": str
    "date": str
  "show_in_problem_list": bool
  "category_domain": str
  "background": str
  "status": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "approximate_date_of_onset":
    "input": str
    "date": str
  "show_in_problem_list": bool
  "category_domain": str
  "background": str
  "status": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "approximate_date_of_onset":
    "input": str
    "date": str
  "show_in_problem_list": bool
  "category_domain": str
  "background": str
  "status": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "approximate_date_of_onset":
    "input": str
    "date": str
  "show_in_problem_list": bool
  "category_domain": str
  "background": str
  "status": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "approximate_date_of_onset":
    "input": str
    "date": str
  "show_in_problem_list": bool
  "category_domain": str
  "background": str
  "status": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "approximate_date_of_onset":
    "input": str
    "date": str
  "show_in_problem_list": bool
  "category_domain": str
  "background": str
  "status": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "approximate_date_of_onset":
    "input": str
    "date": str
  "show_in_problem_list": bool
  "category_domain": str
  "background": str
  "status": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "approximate_date_of_onset":
    "input": str
    "date": str
  "show_in_problem_list": bool
  "category_domain": str
  "background": str
  "status": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "approximate_date_of_onset":
    "input": str
    "date": str
  "show_in_problem_list": bool
  "category_domain": str
  "background": str
  "status": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "approximate_date_of_onset":
    "input": str
    "date": str
  "show_in_problem_list": bool
  "category_domain": str
  "background": str
  "status": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "approximate_date_of_onset":
    "input": str
    "date": str
  "show_in_problem_list": bool
  "category_domain": str
  "background": str
  "status": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "approximate_date_of_onset":
    "input": str
    "date": str
  "show_in_problem_list": bool
  "category_domain": str
  "background": str
  "status": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS__CONDITION__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS__CONDITION__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[<a href='#conditionsearchresult'>ConditionSearchResult</a>]</pre></td>
    </tr>
  </tbody>
</table>

#### Cancel Prescription Command

<table>
  <thead>
    <tr><th colspan="2">CANCEL_PRESCRIPTION_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescription": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CANCEL_PRESCRIPTION_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescription": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CANCEL_PRESCRIPTION_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescription": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CANCEL_PRESCRIPTION_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescription": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CANCEL_PRESCRIPTION_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescription": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CANCEL_PRESCRIPTION_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescription": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CANCEL_PRESCRIPTION_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescription": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CANCEL_PRESCRIPTION_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescription": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CANCEL_PRESCRIPTION_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescription": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CANCEL_PRESCRIPTION_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescription": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CANCEL_PRESCRIPTION_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescription": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CANCEL_PRESCRIPTION_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescription": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CANCEL_PRESCRIPTION_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescription": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CANCEL_PRESCRIPTION_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescription": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CANCEL_PRESCRIPTION__SELECTED_PRESCRIPTION__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CANCEL_PRESCRIPTION__SELECTED_PRESCRIPTION__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

#### Change Medication Command

<table>
  <thead>
    <tr><th colspan="2">CHANGE_MEDICATION_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHANGE_MEDICATION_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHANGE_MEDICATION_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHANGE_MEDICATION_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHANGE_MEDICATION_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHANGE_MEDICATION_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHANGE_MEDICATION_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHANGE_MEDICATION_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHANGE_MEDICATION_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHANGE_MEDICATION_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHANGE_MEDICATION_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHANGE_MEDICATION_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHANGE_MEDICATION_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHANGE_MEDICATION_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHANGE_MEDICATION__MEDICATION__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[<a href='#medicationsearchresult'>MedicationSearchResult</a>]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHANGE_MEDICATION__MEDICATION__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Chart Section Review Command

<table>
  <thead>
    <tr><th colspan="2">CHART_SECTION_REVIEW_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "section": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHART_SECTION_REVIEW_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "section": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHART_SECTION_REVIEW_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "section": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHART_SECTION_REVIEW_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "section": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHART_SECTION_REVIEW_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHART_SECTION_REVIEW_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "section": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHART_SECTION_REVIEW_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "section": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CHART_SECTION_REVIEW_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "section": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Clipboard Command

<table>
  <thead>
    <tr><th colspan="2">CLIPBOARD_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "text": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLIPBOARD_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "text": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLIPBOARD_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "text": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLIPBOARD_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLIPBOARD_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "text": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLIPBOARD_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "text": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLIPBOARD_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "text": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLIPBOARD_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "text": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLIPBOARD_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "text": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLIPBOARD_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "text": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLIPBOARD_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "text": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLIPBOARD_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "text": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLIPBOARD_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "text": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLIPBOARD_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "text": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLIPBOARD_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "text": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

##### Clipboard Fields Context

The Clipboard Command provides the following fields in its context:

| Field  | Type     | Description                                   |
| ------ | -------- | --------------------------------------------- |
| `text` | _string_ | The raw text content copied to the clipboard. |

Refer to the [base context documentation](#context-overview) for additional details about the full context structure.

```json
{
  "note": { "uuid": "note-123" },
  "patient": { "id": "patient-123" },
  "fields": {
    "text": "Patient complains of persistent headaches for the past two weeks."
  }
}
```

---

#### Close Goal Command

<table>
  <thead>
    <tr><th colspan="2">CLOSE_GOAL_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_id": dict
  "achievement_status": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLOSE_GOAL_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_id": dict
  "achievement_status": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLOSE_GOAL_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_id": dict
  "achievement_status": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLOSE_GOAL_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLOSE_GOAL_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_id": dict
  "achievement_status": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLOSE_GOAL_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_id": dict
  "achievement_status": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLOSE_GOAL_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_id": dict
  "achievement_status": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLOSE_GOAL_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_id": dict
  "achievement_status": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLOSE_GOAL_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_id": dict
  "achievement_status": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLOSE_GOAL_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_id": dict
  "achievement_status": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLOSE_GOAL_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_id": dict
  "achievement_status": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLOSE_GOAL_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_id": dict
  "achievement_status": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLOSE_GOAL_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_id": dict
  "achievement_status": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLOSE_GOAL_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_id": dict
  "achievement_status": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLOSE_GOAL_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_id": dict
  "achievement_status": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLOSE_GOAL__GOAL_ID__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CLOSE_GOAL__GOAL_ID__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Assess Coding Gap Command

<table>
  <thead>
    <tr><th colspan="2">ASSESS_CODING_GAP_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "details": str
  "diagnose": list
  "background": str
  "approximate_date_of_onset": str
  "todays_assessment": str
  "show_in_problem_list": bool
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_CODING_GAP_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "details": str
  "diagnose": list
  "background": str
  "approximate_date_of_onset": str
  "todays_assessment": str
  "show_in_problem_list": bool
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_CODING_GAP_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "details": str
  "diagnose": list
  "background": str
  "approximate_date_of_onset": str
  "todays_assessment": str
  "show_in_problem_list": bool
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_CODING_GAP_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "details": str
  "diagnose": list
  "background": str
  "approximate_date_of_onset": str
  "todays_assessment": str
  "show_in_problem_list": bool
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_CODING_GAP_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "details": str
  "diagnose": list
  "background": str
  "approximate_date_of_onset": str
  "todays_assessment": str
  "show_in_problem_list": bool
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_CODING_GAP_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "details": str
  "diagnose": list
  "background": str
  "approximate_date_of_onset": str
  "todays_assessment": str
  "show_in_problem_list": bool
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_CODING_GAP_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "details": str
  "diagnose": list
  "background": str
  "approximate_date_of_onset": str
  "todays_assessment": str
  "show_in_problem_list": bool
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_CODING_GAP_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "details": str
  "diagnose": list
  "background": str
  "approximate_date_of_onset": str
  "todays_assessment": str
  "show_in_problem_list": bool
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_CODING_GAP_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "details": str
  "diagnose": list
  "background": str
  "approximate_date_of_onset": str
  "todays_assessment": str
  "show_in_problem_list": bool
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_CODING_GAP_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "details": str
  "diagnose": list
  "background": str
  "approximate_date_of_onset": str
  "todays_assessment": str
  "show_in_problem_list": bool
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_CODING_GAP_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "details": str
  "diagnose": list
  "background": str
  "approximate_date_of_onset": str
  "todays_assessment": str
  "show_in_problem_list": bool
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_CODING_GAP_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "details": str
  "diagnose": list
  "background": str
  "approximate_date_of_onset": str
  "todays_assessment": str
  "show_in_problem_list": bool
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_CODING_GAP_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "details": str
  "diagnose": list
  "background": str
  "approximate_date_of_onset": str
  "todays_assessment": str
  "show_in_problem_list": bool
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_CODING_GAP_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "details": str
  "diagnose": list
  "background": str
  "approximate_date_of_onset": str
  "todays_assessment": str
  "show_in_problem_list": bool
  "category_domain": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_CODING_GAP__DIAGNOSE__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_id
}
"results": list[<a href='#conditionsearchresult'>ConditionSearchResult</a>]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ASSESS_CODING_GAP__DIAGNOSE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_id
}</pre></td>
    </tr>
  </tbody>
</table>

#### Create Coding Gap Command

<table>
  <thead>
    <tr><th colspan="2">CREATE_CODING_GAP_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": list
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CREATE_CODING_GAP_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": list
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CREATE_CODING_GAP_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": list
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CREATE_CODING_GAP_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": list
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CREATE_CODING_GAP_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": list
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CREATE_CODING_GAP_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": list
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CREATE_CODING_GAP_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": list
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CREATE_CODING_GAP_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": list
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CREATE_CODING_GAP_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": list
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CREATE_CODING_GAP_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": list
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CREATE_CODING_GAP_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": list
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CREATE_CODING_GAP_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": list
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CREATE_CODING_GAP_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": list
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CREATE_CODING_GAP_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": list
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CREATE_CODING_GAP__DIAGNOSE__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_id
}
"results": list[<a href='#conditionsearchresult'>ConditionSearchResult</a>]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CREATE_CODING_GAP__DIAGNOSE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_id
}</pre></td>
    </tr>
  </tbody>
</table>

#### Defer Coding Gap Command

<table>
  <thead>
    <tr><th colspan="2">DEFER_CODING_GAP_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DEFER_CODING_GAP_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DEFER_CODING_GAP_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DEFER_CODING_GAP_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DEFER_CODING_GAP_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DEFER_CODING_GAP_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DEFER_CODING_GAP_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DEFER_CODING_GAP_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DEFER_CODING_GAP_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DEFER_CODING_GAP_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DEFER_CODING_GAP_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DEFER_CODING_GAP_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DEFER_CODING_GAP_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DEFER_CODING_GAP_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Validate Coding Gap Command

<table>
  <thead>
    <tr><th colspan="2">VALIDATE_CODING_GAP_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VALIDATE_CODING_GAP_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VALIDATE_CODING_GAP_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VALIDATE_CODING_GAP_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VALIDATE_CODING_GAP_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VALIDATE_CODING_GAP_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VALIDATE_CODING_GAP_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VALIDATE_CODING_GAP_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VALIDATE_CODING_GAP_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VALIDATE_CODING_GAP_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VALIDATE_CODING_GAP_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VALIDATE_CODING_GAP_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VALIDATE_CODING_GAP_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VALIDATE_CODING_GAP_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "detected_issue": str
  "status": str
  "date": str
  "details": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Custom Command

<table>
  <thead>
    <tr><th colspan="2">CUSTOM_COMMAND_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "content": str
  "schema_key": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CUSTOM_COMMAND_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "content": str
  "schema_key": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CUSTOM_COMMAND_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "content": str
  "schema_key": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CUSTOM_COMMAND_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "content": str
  "schema_key": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CUSTOM_COMMAND_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "content": str
  "schema_key": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CUSTOM_COMMAND_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "content": str
  "schema_key": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CUSTOM_COMMAND_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "content": str
  "schema_key": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CUSTOM_COMMAND_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "content": str
  "schema_key": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CUSTOM_COMMAND_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "content": str
  "schema_key": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CUSTOM_COMMAND_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "content": str
  "schema_key": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CUSTOM_COMMAND_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "content": str
  "schema_key": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CUSTOM_COMMAND_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "content": str
  "schema_key": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CUSTOM_COMMAND_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "content": str
  "schema_key": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">CUSTOM_COMMAND_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": str
"user":
  "staff": staff_id</pre></td>
    </tr>
  </tbody>
</table>

#### Diagnose Command

<table>
  <thead>
    <tr><th colspan="2">DIAGNOSE_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "today_assessment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DIAGNOSE_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "today_assessment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DIAGNOSE_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "today_assessment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DIAGNOSE_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DIAGNOSE_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "today_assessment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DIAGNOSE_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "today_assessment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DIAGNOSE_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "today_assessment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DIAGNOSE_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "today_assessment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DIAGNOSE_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "today_assessment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DIAGNOSE_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "today_assessment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DIAGNOSE_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "today_assessment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DIAGNOSE_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "today_assessment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DIAGNOSE_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "today_assessment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DIAGNOSE_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "today_assessment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DIAGNOSE_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnose": dict
  "background": str
  "approximate_date_of_onset":
    "input": str
    "date": str
  "today_assessment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DIAGNOSE__DIAGNOSE__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[<a href='#conditionsearchresult'>ConditionSearchResult</a>]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DIAGNOSE__DIAGNOSE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Educational Material Command

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL__LANGUAGE__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL__LANGUAGE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL__TITLE__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">EDUCATIONAL_MATERIAL__TITLE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Family History Command

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "family_history": dict
  "relative": dict
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "family_history": dict
  "relative": dict
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "family_history": dict
  "relative": dict
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "family_history": dict
  "relative": dict
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "family_history": dict
  "relative": dict
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "family_history": dict
  "relative": dict
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "family_history": dict
  "relative": dict
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "family_history": dict
  "relative": dict
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "family_history": dict
  "relative": dict
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "family_history": dict
  "relative": dict
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "family_history": dict
  "relative": dict
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "family_history": dict
  "relative": dict
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "family_history": dict
  "relative": dict
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "family_history": dict
  "relative": dict
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY__FAMILY_HISTORY__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY__FAMILY_HISTORY__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY__RELATIVE__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FAMILY_HISTORY__RELATIVE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Follow Up Command

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "requested_date": dict
  "note_type": dict
  "coding": dict
  "reason_for_visit": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "requested_date": dict
  "note_type": dict
  "coding": dict
  "reason_for_visit": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "requested_date": dict
  "note_type": dict
  "coding": dict
  "reason_for_visit": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "requested_date": dict
  "note_type": dict
  "coding": dict
  "reason_for_visit": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "requested_date": dict
  "note_type": dict
  "coding": dict
  "reason_for_visit": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "requested_date": dict
  "note_type": dict
  "coding": dict
  "reason_for_visit": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "requested_date": dict
  "note_type": dict
  "coding": dict
  "reason_for_visit": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "requested_date": dict
  "note_type": dict
  "coding": dict
  "reason_for_visit": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "requested_date": dict
  "note_type": dict
  "coding": dict
  "reason_for_visit": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "requested_date": dict
  "note_type": dict
  "coding": dict
  "reason_for_visit": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "requested_date": dict
  "note_type": dict
  "coding": dict
  "reason_for_visit": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "requested_date": dict
  "note_type": dict
  "coding": dict
  "reason_for_visit": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "requested_date": dict
  "note_type": dict
  "coding": dict
  "reason_for_visit": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "requested_date": dict
  "note_type": dict
  "coding": dict
  "reason_for_visit": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP__CODING__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP__CODING__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP__NOTE_TYPE__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">FOLLOW_UP__NOTE_TYPE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Goal Command

<table>
  <thead>
    <tr><th colspan="2">GOAL_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": str
  "start_date": str
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">GOAL_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": str
  "start_date": str
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">GOAL_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": str
  "start_date": str
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">GOAL_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">GOAL_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": str
  "start_date": str
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">GOAL_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": str
  "start_date": str
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">GOAL_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": str
  "start_date": str
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">GOAL_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": str
  "start_date": str
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">GOAL_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": str
  "start_date": str
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">GOAL_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": str
  "start_date": str
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">GOAL_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": str
  "start_date": str
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">GOAL_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": str
  "start_date": str
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">GOAL_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": str
  "start_date": str
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">GOAL_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": str
  "start_date": str
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">GOAL_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": str
  "start_date": str
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### History of Present Illness Command

<table>
  <thead>
    <tr><th colspan="2">HISTORY_OF_PRESENT_ILLNESS_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">HISTORY_OF_PRESENT_ILLNESS_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">HISTORY_OF_PRESENT_ILLNESS_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">HISTORY_OF_PRESENT_ILLNESS_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">HISTORY_OF_PRESENT_ILLNESS_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">HISTORY_OF_PRESENT_ILLNESS_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">HISTORY_OF_PRESENT_ILLNESS_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">HISTORY_OF_PRESENT_ILLNESS_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">HISTORY_OF_PRESENT_ILLNESS_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">HISTORY_OF_PRESENT_ILLNESS_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">HISTORY_OF_PRESENT_ILLNESS_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">HISTORY_OF_PRESENT_ILLNESS_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">HISTORY_OF_PRESENT_ILLNESS_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">HISTORY_OF_PRESENT_ILLNESS_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">HISTORY_OF_PRESENT_ILLNESS_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Imaging Order Command

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "image": dict
  "indications": list[dict]
  "priority": str
  "additional_details": str
  "imaging_center": dict
  "comment": str
  "ordering_provider": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "image": dict
  "indications": list[dict]
  "priority": str
  "additional_details": str
  "imaging_center": dict
  "comment": str
  "ordering_provider": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "image": dict
  "indications": list[dict]
  "priority": str
  "additional_details": str
  "imaging_center": dict
  "comment": str
  "ordering_provider": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "image": dict
  "indications": list[dict]
  "priority": str
  "additional_details": str
  "imaging_center": dict
  "comment": str
  "ordering_provider": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "image": dict
  "indications": list[dict]
  "priority": str
  "additional_details": str
  "imaging_center": dict
  "comment": str
  "ordering_provider": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "image": dict
  "indications": list[dict]
  "priority": str
  "additional_details": str
  "imaging_center": dict
  "comment": str
  "ordering_provider": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "image": dict
  "indications": list[dict]
  "priority": str
  "additional_details": str
  "imaging_center": dict
  "comment": str
  "ordering_provider": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "image": dict
  "indications": list[dict]
  "priority": str
  "additional_details": str
  "imaging_center": dict
  "comment": str
  "ordering_provider": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "image": dict
  "indications": list[dict]
  "priority": str
  "additional_details": str
  "imaging_center": dict
  "comment": str
  "ordering_provider": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "image": dict
  "indications": list[dict]
  "priority": str
  "additional_details": str
  "imaging_center": dict
  "comment": str
  "ordering_provider": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "image": dict
  "indications": list[dict]
  "priority": str
  "additional_details": str
  "imaging_center": dict
  "comment": str
  "ordering_provider": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "image": dict
  "indications": list[dict]
  "priority": str
  "additional_details": str
  "imaging_center": dict
  "comment": str
  "ordering_provider": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "image": dict
  "indications": list[dict]
  "priority": str
  "additional_details": str
  "imaging_center": dict
  "comment": str
  "ordering_provider": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "image": dict
  "indications": list[dict]
  "priority": str
  "additional_details": str
  "imaging_center": dict
  "comment": str
  "ordering_provider": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER__IMAGE__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER__IMAGE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER__IMAGING_CENTER__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER__IMAGING_CENTER__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER__INDICATIONS__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER__INDICATIONS__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER__ORDERING_PROVIDER__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_ORDER__ORDERING_PROVIDER__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Imaging Review Command

<table>
  <thead>
    <tr><th colspan="2">IMAGING_REVIEW_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_REVIEW_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_REVIEW_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_REVIEW_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_REVIEW_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_REVIEW_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_REVIEW_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_REVIEW_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_REVIEW_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_REVIEW_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_REVIEW_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_REVIEW_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_REVIEW__REPORT__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_REVIEW__REPORT__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_REVIEW__COMMUNICATION_METHOD__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMAGING_REVIEW__COMMUNICATION_METHOD__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

#### Immunization Statement Command

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "statement": dict
  "date":
    "date": str
    "input": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "statement": dict
  "date":
    "date": str
    "input": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "statement": dict
  "date":
    "date": str
    "input": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>


<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "statement": dict
  "date":
    "date": str
    "input": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "statement": dict
  "date":
    "date": str
    "input": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "statement": dict
  "date":
    "date": str
    "input": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "statement": dict
  "date":
    "date": str
    "input": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "statement": dict
  "date":
    "date": str
    "input": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "statement": dict
  "date":
    "date": str
    "input": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "statement": dict
  "date":
    "date": str
    "input": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "statement": dict
  "date":
    "date": str
    "input": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "statement": dict
  "date":
    "date": str
    "input": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "statement": dict
  "date":
    "date": str
    "input": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "statement": dict
  "date":
    "date": str
    "input": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT__STATEMENT__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT__STATEMENT__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZATION_STATEMENT_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

#### Immunize Command

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "lot_number": dict
  "manufacturer": str
  "exp_date_original": str
  "sig_original": str
  "consent_given": bool
  "given_by": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "lot_number": dict
  "manufacturer": str
  "exp_date_original": str
  "sig_original": str
  "consent_given": bool
  "given_by": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "lot_number": dict
  "manufacturer": str
  "exp_date_original": str
  "sig_original": str
  "consent_given": bool
  "given_by": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "lot_number": dict
  "manufacturer": str
  "exp_date_original": str
  "sig_original": str
  "consent_given": bool
  "given_by": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "lot_number": dict
  "manufacturer": str
  "exp_date_original": str
  "sig_original": str
  "consent_given": bool
  "given_by": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "lot_number": dict
  "manufacturer": str
  "exp_date_original": str
  "sig_original": str
  "consent_given": bool
  "given_by": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "lot_number": dict
  "manufacturer": str
  "exp_date_original": str
  "sig_original": str
  "consent_given": bool
  "given_by": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "lot_number": dict
  "manufacturer": str
  "exp_date_original": str
  "sig_original": str
  "consent_given": bool
  "given_by": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "lot_number": dict
  "manufacturer": str
  "exp_date_original": str
  "sig_original": str
  "consent_given": bool
  "given_by": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "lot_number": dict
  "manufacturer": str
  "exp_date_original": str
  "sig_original": str
  "consent_given": bool
  "given_by": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "lot_number": dict
  "manufacturer": str
  "exp_date_original": str
  "sig_original": str
  "consent_given": bool
  "given_by": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "lot_number": dict
  "manufacturer": str
  "exp_date_original": str
  "sig_original": str
  "consent_given": bool
  "given_by": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "lot_number": dict
  "manufacturer": str
  "exp_date_original": str
  "sig_original": str
  "consent_given": bool
  "given_by": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "lot_number": dict
  "manufacturer": str
  "exp_date_original": str
  "sig_original": str
  "consent_given": bool
  "given_by": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE__CODING__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE__CODING__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE__GIVEN_BY__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE__GIVEN_BY__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE__LOT_NUMBER__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">IMMUNIZE__LOT_NUMBER__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Instruct Command

<table>
  <thead>
    <tr><th colspan="2">INSTRUCT_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "instruct": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INSTRUCT_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "instruct": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INSTRUCT_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "instruct": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INSTRUCT_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INSTRUCT_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "instruct": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INSTRUCT_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "instruct": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INSTRUCT_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "instruct": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INSTRUCT_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "instruct": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INSTRUCT_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "instruct": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INSTRUCT_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "instruct": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INSTRUCT_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "instruct": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INSTRUCT_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "instruct": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INSTRUCT_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "instruct": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INSTRUCT_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "instruct": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INSTRUCT_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "instruct": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INSTRUCT__INSTRUCT__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">INSTRUCT__INSTRUCT__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Lab Order Command

<!-- source: discussion #291 -->
`LAB_ORDER_COMMAND__POST_COMMIT` is useful for automating tasks when a lab is ordered, for example creating a task for a medical assistant whenever any lab command is committed. The event context includes the command `fields`, so you can branch on the order's details (for example, only create the task when `fields["lab_partner"]["text"]` is `"Generic Lab"`). The <a href="https://www.canvasmedical.com/extensions/lab-order-automated-task">lab-order-automated-task</a> extension is a reference implementation.

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "lab_partner": dict
  "tests": list[dict]
  "ordering_provider": dict
  "diagnosis": list[dict]
  "fasting_status": bool
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "lab_partner": dict
  "tests": list[dict]
  "ordering_provider": dict
  "diagnosis": list[dict]
  "fasting_status": bool
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "lab_partner": dict
  "tests": list[dict]
  "ordering_provider": dict
  "diagnosis": list[dict]
  "fasting_status": bool
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "lab_partner": dict
  "tests": list[dict]
  "ordering_provider": dict
  "diagnosis": list[dict]
  "fasting_status": bool
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "lab_partner": dict
  "tests": list[dict]
  "ordering_provider": dict
  "diagnosis": list[dict]
  "fasting_status": bool
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "lab_partner": dict
  "tests": list[dict]
  "ordering_provider": dict
  "diagnosis": list[dict]
  "fasting_status": bool
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "lab_partner": dict
  "tests": list[dict]
  "ordering_provider": dict
  "diagnosis": list[dict]
  "fasting_status": bool
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "lab_partner": dict
  "tests": list[dict]
  "ordering_provider": dict
  "diagnosis": list[dict]
  "fasting_status": bool
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "lab_partner": dict
  "tests": list[dict]
  "ordering_provider": dict
  "diagnosis": list[dict]
  "fasting_status": bool
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "lab_partner": dict
  "tests": list[dict]
  "ordering_provider": dict
  "diagnosis": list[dict]
  "fasting_status": bool
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "lab_partner": dict
  "tests": list[dict]
  "ordering_provider": dict
  "diagnosis": list[dict]
  "fasting_status": bool
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "lab_partner": dict
  "tests": list[dict]
  "ordering_provider": dict
  "diagnosis": list[dict]
  "fasting_status": bool
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "lab_partner": dict
  "tests": list[dict]
  "ordering_provider": dict
  "diagnosis": list[dict]
  "fasting_status": bool
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_COMMAND__PRE_SEND</th></tr>
    <tr><td colspan="2">Fires from Canvas right before a lab order's FHIR <code>RequestGroup</code> is built and POSTed to Health Gorilla. Plugins may respond with one or more <a href='/sdk/effect-health-gorilla-lab-order-override/'>HealthGorillaLabOrderOverride</a> effects to inject account numbers, bill-to, performer organization, sub-tenant, or location into the outbound payload.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": laborder_id
"type": <a href='/sdk/data-labs/#laborder'>LabOrder</a></pre></td>
      <td><pre>"lab_order":
  "id": laborder_id
  "uuid": laborder_id
"lab_partner": str
"note":
  "id": note_id
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">HEALTH_GORILLA_LAB_ORDER_PREPARED</th></tr>
    <tr><td colspan="2">Fires from Canvas right after the outbound Health Gorilla FHIR <code>RequestGroup</code> dict is constructed and right before it is POSTed to Health Gorilla. Read-only — any effects returned by handlers are discarded. Complements <code>LAB_ORDER_COMMAND__PRE_SEND</code>, which fires before the build and accepts override effects.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": laborder_id
"type": <a href='/sdk/data-labs/#laborder'>LabOrder</a></pre></td>
      <td><pre>"lab_order":
  "id": laborder_id
  "uuid": laborder_id
"lab_partner": str
"note":
  "id": note_id
  "uuid": note_id
"patient":
  "id": pt_id
"request_group": dict</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "lab_partner": dict
  "tests": list[dict]
  "ordering_provider": dict
  "diagnosis": list[dict]
  "fasting_status": bool
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER__DIAGNOSIS__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER__DIAGNOSIS__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER__LAB_PARTNER__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER__LAB_PARTNER__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER__ORDERING_PROVIDER__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER__ORDERING_PROVIDER__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER__TESTS__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_ORDER__TESTS__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Lab Review Command

<table>
  <thead>
    <tr><th colspan="2">LAB_REVIEW_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_REVIEW_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_REVIEW_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_REVIEW_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_REVIEW_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_REVIEW_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_REVIEW_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_REVIEW_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_REVIEW_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_REVIEW_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_REVIEW_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_REVIEW_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_REVIEW__REPORT__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_REVIEW__REPORT__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_REVIEW__COMMUNICATION_METHOD__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">LAB_REVIEW__COMMUNICATION_METHOD__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

#### Medical History Command

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_medical_history": dict
  "approximate_start_date":
    "date": str
    "input": str
  "approximate_end_date":
    "date": str
    "input": str
  "show_on_condition_list": bool
  "category_domain": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_medical_history": dict
  "approximate_start_date":
    "date": str
    "input": str
  "approximate_end_date":
    "date": str
    "input": str
  "show_on_condition_list": bool
  "category_domain": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_medical_history": dict
  "approximate_start_date":
    "date": str
    "input": str
  "approximate_end_date":
    "date": str
    "input": str
  "show_on_condition_list": bool
  "category_domain": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_medical_history": dict
  "approximate_start_date":
    "date": str
    "input": str
  "approximate_end_date":
    "date": str
    "input": str
  "show_on_condition_list": bool
  "category_domain": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_medical_history": dict
  "approximate_start_date":
    "date": str
    "input": str
  "approximate_end_date":
    "date": str
    "input": str
  "show_on_condition_list": bool
  "category_domain": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_medical_history": dict
  "approximate_start_date":
    "date": str
    "input": str
  "approximate_end_date":
    "date": str
    "input": str
  "show_on_condition_list": bool
  "category_domain": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_medical_history": dict
  "approximate_start_date":
    "date": str
    "input": str
  "approximate_end_date":
    "date": str
    "input": str
  "show_on_condition_list": bool
  "category_domain": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_medical_history": dict
  "approximate_start_date":
    "date": str
    "input": str
  "approximate_end_date":
    "date": str
    "input": str
  "show_on_condition_list": bool
  "category_domain": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_medical_history": dict
  "approximate_start_date":
    "date": str
    "input": str
  "approximate_end_date":
    "date": str
    "input": str
  "show_on_condition_list": bool
  "category_domain": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_medical_history": dict
  "approximate_start_date":
    "date": str
    "input": str
  "approximate_end_date":
    "date": str
    "input": str
  "show_on_condition_list": bool
  "category_domain": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_medical_history": dict
  "approximate_start_date":
    "date": str
    "input": str
  "approximate_end_date":
    "date": str
    "input": str
  "show_on_condition_list": bool
  "category_domain": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_medical_history": dict
  "approximate_start_date":
    "date": str
    "input": str
  "approximate_end_date":
    "date": str
    "input": str
  "show_on_condition_list": bool
  "category_domain": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_medical_history": dict
  "approximate_start_date":
    "date": str
    "input": str
  "approximate_end_date":
    "date": str
    "input": str
  "show_on_condition_list": bool
  "category_domain": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_medical_history": dict
  "approximate_start_date":
    "date": str
    "input": str
  "approximate_end_date":
    "date": str
    "input": str
  "show_on_condition_list": bool
  "category_domain": str
  "comments": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY__APPROXIMATE_END_DATE__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY__APPROXIMATE_END_DATE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY__APPROXIMATE_START_DATE__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY__APPROXIMATE_START_DATE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY__PAST_MEDICAL_HISTORY__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[<a href='#conditionsearchresult'>ConditionSearchResult</a>]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICAL_HISTORY__PAST_MEDICAL_HISTORY__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Medication Statement Command

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_STATEMENT_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_STATEMENT_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_STATEMENT_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_STATEMENT_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_STATEMENT_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_STATEMENT_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_STATEMENT_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_STATEMENT_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_STATEMENT_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_STATEMENT_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_STATEMENT_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_STATEMENT_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_STATEMENT_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_STATEMENT_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_STATEMENT_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "sig": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_STATEMENT__MEDICATION__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[<a href='#medicationsearchresult'>MedicationSearchResult</a>]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">MEDICATION_STATEMENT__MEDICATION__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Order DME Command

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "item": dict
  "indications": list[dict]
  "quantity": int
  "length_of_need": str
  "send_to": dict
  "ordering_provider": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "item": dict
  "indications": list[dict]
  "quantity": int
  "length_of_need": str
  "send_to": dict
  "ordering_provider": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "item": dict
  "indications": list[dict]
  "quantity": int
  "length_of_need": str
  "send_to": dict
  "ordering_provider": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "item": dict
  "indications": list[dict]
  "quantity": int
  "length_of_need": str
  "send_to": dict
  "ordering_provider": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "item": dict
  "indications": list[dict]
  "quantity": int
  "length_of_need": str
  "send_to": dict
  "ordering_provider": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "item": dict
  "indications": list[dict]
  "quantity": int
  "length_of_need": str
  "send_to": dict
  "ordering_provider": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "item": dict
  "indications": list[dict]
  "quantity": int
  "length_of_need": str
  "send_to": dict
  "ordering_provider": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "item": dict
  "indications": list[dict]
  "quantity": int
  "length_of_need": str
  "send_to": dict
  "ordering_provider": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "item": dict
  "indications": list[dict]
  "quantity": int
  "length_of_need": str
  "send_to": dict
  "ordering_provider": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "item": dict
  "indications": list[dict]
  "quantity": int
  "length_of_need": str
  "send_to": dict
  "ordering_provider": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "item": dict
  "indications": list[dict]
  "quantity": int
  "length_of_need": str
  "send_to": dict
  "ordering_provider": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "item": dict
  "indications": list[dict]
  "quantity": int
  "length_of_need": str
  "send_to": dict
  "ordering_provider": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "item": dict
  "indications": list[dict]
  "quantity": int
  "length_of_need": str
  "send_to": dict
  "ordering_provider": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "item": dict
  "indications": list[dict]
  "quantity": int
  "length_of_need": str
  "send_to": dict
  "ordering_provider": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME__INDICATIONS__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME__INDICATIONS__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME__ITEM__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME__ITEM__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME__ORDERING_PROVIDER__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME__ORDERING_PROVIDER__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME__SEND_TO__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ORDER_DME__SEND_TO__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

Each pair of search events fires when a user searches in one of the command's fields:

- `ORDER_DME__ITEM__*`: the item field, which searches the DME formulary.
- `ORDER_DME__INDICATIONS__*`: the **Indications** field, which searches ICD-10 conditions.
- `ORDER_DME__SEND_TO__*`: the **Send to** field, which searches for a supplier.
- `ORDER_DME__ORDERING_PROVIDER__*`: the ordering provider field, which searches active staff who can prescribe.

Reply to a `PRE_SEARCH` event with an [`AUTOCOMPLETE_SEARCH_RESULTS`](/sdk/effects/) effect to supply the results; returning nothing runs the normal search. Reply to a `POST_SEARCH` event with the same effect to replace or annotate the results.

In `POST_SEARCH` events, each entry in `results` has `text`, `value`, `disabled`, `description`, `annotations`, and `extra` keys:

- **Item results:** `text` is the product name, `annotations` holds the product's code system and code (for example, `HCPCS E0114`), and `extra` holds `dme_product_id`, `code`, and `code_system`. `code_system` is `HCPCS` or `INTERNAL`. The `value` and `extra.dme_product_id` IDs are Canvas's internal product IDs, not the external ID that the `OrderDmeCommand` `dme_product_id` parameter takes.

  ```json
  {
    "text": "Standard wheelchair",
    "disabled": false,
    "description": null,
    "annotations": ["HCPCS K0001"],
    "extra": {
      "dme_product_id": 12,
      "code": "K0001",
      "code_system": "HCPCS"
    },
    "value": "12"
  }
  ```

  A product with no code has `null` in `annotations`.

- **Ordering provider results:** `text` is the staff member's name with credentials. `value` is Canvas's internal staff ID, not the [Staff](/sdk/data-staff/#staff) `id` that the `OrderDmeCommand` `ordering_provider_key` parameter takes.

  ```json
  {
    "text": "Jane Smith MD",
    "disabled": false,
    "description": null,
    "annotations": null,
    "extra": null,
    "value": 42
  }
  ```

- **Supplier results:** `text` is the supplier's name, `description` summarizes the supplier's phone, fax, and address, and `extra.contact` holds the contact record. Canvas searches suppliers in any specialty, using the service-area ZIP codes of the user's primary practice location.

  ```json
  {
    "text": "Pacific Mobility (Pacific Mobility Supply), Durable Medical Equipment",
    "disabled": false,
    "description": "Phone: (415) 555-0142 Fax: (415) 555-0143 Address: 2037 Irving St, San Francisco, CA 94122",
    "annotations": null,
    "extra": {
      "contact": {
        "id": 8703,
        "firstName": "Pacific",
        "lastName": "Mobility",
        "practiceName": "Pacific Mobility Supply",
        "specialty": "Durable Medical Equipment",
        "businessPhone": "4155550142",
        "businessFax": "4155550143",
        "businessAddress": "2037 Irving St, San Francisco, CA 94122",
        "composeAddress": "2037 Irving St, San Francisco, CA 94122",
        "notes": null,
        "score": 0
      }
    },
    "value": "8703"
  }
  ```

  When the order is signed, Canvas saves the supplier from the selected result's `extra.contact`.

#### Perform Command

<table>
  <thead>
    <tr><th colspan="2">PERFORM_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "perform": dict
  "notes": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PERFORM_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "perform": dict
  "notes": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PERFORM_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "perform": dict
  "notes": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PERFORM_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PERFORM_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "perform": dict
  "notes": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PERFORM_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "perform": dict
  "notes": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PERFORM_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "perform": dict
  "notes": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PERFORM_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "perform": dict
  "notes": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PERFORM_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "perform": dict
  "notes": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PERFORM_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "perform": dict
  "notes": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PERFORM_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "perform": dict
  "notes": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PERFORM_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "perform": dict
  "notes": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PERFORM_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "perform": dict
  "notes": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PERFORM_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "perform": dict
  "notes": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PERFORM_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "perform": dict
  "notes": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PERFORM__PERFORM__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PERFORM__PERFORM__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Physical Exam Command

<table>
  <thead>
    <tr><th colspan="2">PHYSICAL_EXAM_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PHYSICAL_EXAM_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PHYSICAL_EXAM_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PHYSICAL_EXAM_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PHYSICAL_EXAM_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PHYSICAL_EXAM_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PHYSICAL_EXAM_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PHYSICAL_EXAM_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PHYSICAL_EXAM_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PHYSICAL_EXAM_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PHYSICAL_EXAM_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PHYSICAL_EXAM_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PHYSICAL_EXAM_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PHYSICAL_EXAM_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PHYSICAL_EXAM_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PHYSICAL_EXAM__QUESTIONNAIRE__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PHYSICAL_EXAM__QUESTIONNAIRE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Plan Command

<table>
  <thead>
    <tr><th colspan="2">PLAN_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PLAN_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PLAN_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PLAN_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PLAN_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PLAN_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PLAN_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PLAN_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PLAN_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PLAN_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PLAN_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PLAN_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PLAN_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PLAN_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PLAN_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### POC Lab Test Command

POC Lab Test commands carry a `test_values|<label>` field per template field — those labels
are determined dynamically by the selected template, so the `fields` block below shows the static
shape only; dynamic per-field entries appear alongside.

<table>
  <thead>
    <tr><th colspan="2">POC_LAB_TEST_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "template": dict
  "indications": list[dict]
  "remarks": str
  "test_values|&lt;label&gt;": str   # one per template field
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">POC_LAB_TEST_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "template": dict
  "indications": list[dict]
  "remarks": str
  "test_values|&lt;label&gt;": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">POC_LAB_TEST_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "template": dict
  "indications": list[dict]
  "remarks": str
  "test_values|&lt;label&gt;": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">POC_LAB_TEST_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "template": dict
  "indications": list[dict]
  "remarks": str
  "test_values|&lt;label&gt;": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">POC_LAB_TEST_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "template": dict
  "indications": list[dict]
  "remarks": str
  "test_values|&lt;label&gt;": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">POC_LAB_TEST_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "template": dict
  "indications": list[dict]
  "remarks": str
  "test_values|&lt;label&gt;": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">POC_LAB_TEST_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "template": dict
  "indications": list[dict]
  "remarks": str
  "test_values|&lt;label&gt;": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">POC_LAB_TEST_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "template": dict
  "indications": list[dict]
  "remarks": str
  "test_values|&lt;label&gt;": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">POC_LAB_TEST_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "template": dict
  "indications": list[dict]
  "remarks": str
  "test_values|&lt;label&gt;": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">POC_LAB_TEST_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "template": dict
  "indications": list[dict]
  "remarks": str
  "test_values|&lt;label&gt;": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">POC_LAB_TEST_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">POC_LAB_TEST_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "template": dict
  "indications": list[dict]
  "remarks": str
  "test_values|&lt;label&gt;": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">POC_LAB_TEST_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "template": dict
  "indications": list[dict]
  "remarks": str
  "test_values|&lt;label&gt;": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">POC_LAB_TEST_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "template": dict
  "indications": list[dict]
  "remarks": str
  "test_values|&lt;label&gt;": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">POC_LAB_TEST_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "template": dict
  "indications": list[dict]
  "remarks": str
  "test_values|&lt;label&gt;": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Prescribe Command

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE__INDICATIONS__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE__INDICATIONS__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

The `PRESCRIBE__INDICATIONS__*` events fire each time a user changes the search term in the **Indications** field, with that term in `search_term`. Canvas runs the search on the server for every term, so a `POST_SEARCH` handler sees the results for the current term. The results list:

- First, the patient's active [conditions](/sdk/data-condition/#condition) that match the term. Each has the condition's `dbid` as its `value` and, when the condition has one, its ICD-10 code in `annotations`.
- Then, when the term isn't empty, ICD-10 conditions, each with its ICD-10 code as its `value`. An ICD-10 result whose code an active condition already has is returned as that condition instead.

A user can pick up to two indications. When the prescription is committed, each ICD-10 pick names the patient's charted condition with that code, an active one first, and makes a resolved condition active again. If the patient has no charted condition with that code, the commit records a new active encounter diagnosis, kept off the problem list.

The **Indications** field of [Refill](/sdk/commands/#refill) works the same way and fires the [`REFILL__INDICATIONS__*`](#refill-prescription-command) events. [Adjust Prescription](/sdk/commands/#adjustprescription) has no **Indications** field, because its form shows **Change medication to** in that place. Its new indications come only from a plugin's [`icd10_codes`](/sdk/commands/#prescribe), and committing it records them the same way.

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE__PHARMACY__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE__PHARMACY__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE__PRESCRIBE__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE__PRESCRIBE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE__SUPERVISING_PROVIDER__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE__SUPERVISING_PROVIDER__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE__PRESCRIBER__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PRESCRIBE__PRESCRIBER__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Questionnaire Command

<table>
  <thead>
    <tr><th colspan="2">QUESTIONNAIRE_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
  "result": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">QUESTIONNAIRE_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
  "result": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">QUESTIONNAIRE_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
  "result": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">QUESTIONNAIRE_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">QUESTIONNAIRE_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
  "result": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">QUESTIONNAIRE_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
  "result": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">QUESTIONNAIRE_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
  "result": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">QUESTIONNAIRE_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
  "result": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">QUESTIONNAIRE_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
  "result": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">QUESTIONNAIRE_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
  "result": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">QUESTIONNAIRE_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
  "result": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">QUESTIONNAIRE_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
  "result": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">QUESTIONNAIRE_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
  "result": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">QUESTIONNAIRE_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
  "result": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">QUESTIONNAIRE_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
  "result": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">QUESTIONNAIRE__QUESTIONNAIRE__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">QUESTIONNAIRE__QUESTIONNAIRE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Reason for Visit Command

<table>
  <thead>
    <tr><th colspan="2">REASON_FOR_VISIT_COMMAND__POST_COMMIT</th></tr>
    <tr><td colspan="2">This event does not fire. Reason for Visit commands can't be committed.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REASON_FOR_VISIT_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REASON_FOR_VISIT_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REASON_FOR_VISIT_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REASON_FOR_VISIT_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REASON_FOR_VISIT_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REASON_FOR_VISIT_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REASON_FOR_VISIT_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REASON_FOR_VISIT_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REASON_FOR_VISIT_COMMAND__PRE_COMMIT</th></tr>
    <tr><td colspan="2">This event does not fire. Reason for Visit commands can't be committed.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REASON_FOR_VISIT_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REASON_FOR_VISIT_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REASON_FOR_VISIT_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REASON_FOR_VISIT_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REASON_FOR_VISIT_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "coding": dict
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REASON_FOR_VISIT__CODING__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REASON_FOR_VISIT__CODING__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Refer Command

<table>
  <thead>
    <tr><th colspan="2">REFER_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "refer_to": dict
  "indications": list[dict]
  "clinical_question": str
  "priority": str
  "notes_to_specialist": str
  "include_visit_note": bool
  "internal_comment": str
  "documents_to_include": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "refer_to": dict
  "indications": list[dict]
  "clinical_question": str
  "priority": str
  "notes_to_specialist": str
  "include_visit_note": bool
  "internal_comment": str
  "documents_to_include": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "refer_to": dict
  "indications": list[dict]
  "clinical_question": str
  "priority": str
  "notes_to_specialist": str
  "include_visit_note": bool
  "internal_comment": str
  "documents_to_include": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "refer_to": dict
  "indications": list[dict]
  "clinical_question": str
  "priority": str
  "notes_to_specialist": str
  "include_visit_note": bool
  "internal_comment": str
  "documents_to_include": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "refer_to": dict
  "indications": list[dict]
  "clinical_question": str
  "priority": str
  "notes_to_specialist": str
  "include_visit_note": bool
  "internal_comment": str
  "documents_to_include": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "refer_to": dict
  "indications": list[dict]
  "clinical_question": str
  "priority": str
  "notes_to_specialist": str
  "include_visit_note": bool
  "internal_comment": str
  "documents_to_include": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "refer_to": dict
  "indications": list[dict]
  "clinical_question": str
  "priority": str
  "notes_to_specialist": str
  "include_visit_note": bool
  "internal_comment": str
  "documents_to_include": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "refer_to": dict
  "indications": list[dict]
  "clinical_question": str
  "priority": str
  "notes_to_specialist": str
  "include_visit_note": bool
  "internal_comment": str
  "documents_to_include": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "refer_to": dict
  "indications": list[dict]
  "clinical_question": str
  "priority": str
  "notes_to_specialist": str
  "include_visit_note": bool
  "internal_comment": str
  "documents_to_include": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "refer_to": dict
  "indications": list[dict]
  "clinical_question": str
  "priority": str
  "notes_to_specialist": str
  "include_visit_note": bool
  "internal_comment": str
  "documents_to_include": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "refer_to": dict
  "indications": list[dict]
  "clinical_question": str
  "priority": str
  "notes_to_specialist": str
  "include_visit_note": bool
  "internal_comment": str
  "documents_to_include": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "refer_to": dict
  "indications": list[dict]
  "clinical_question": str
  "priority": str
  "notes_to_specialist": str
  "include_visit_note": bool
  "internal_comment": str
  "documents_to_include": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "refer_to": dict
  "indications": list[dict]
  "clinical_question": str
  "priority": str
  "notes_to_specialist": str
  "include_visit_note": bool
  "internal_comment": str
  "documents_to_include": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "refer_to": dict
  "indications": list[dict]
  "clinical_question": str
  "priority": str
  "notes_to_specialist": str
  "include_visit_note": bool
  "internal_comment": str
  "documents_to_include": dict
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER__REFER_TO__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER__REFER_TO__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER__INDICATIONS__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER__INDICATIONS__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER__DOCUMENTS_TO_INCLUDE__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER__DOCUMENTS_TO_INCLUDE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER__LINKED_ITEMS__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFER__LINKED_ITEMS_INCLUDE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Reference Command

<table>
  <thead>
    <tr><th colspan="2">REFERENCE_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnostic_view_id": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERENCE_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnostic_view_id": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERENCE_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnostic_view_id": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERENCE_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnostic_view_id": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERENCE_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnostic_view_id": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERENCE_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnostic_view_id": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERENCE_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnostic_view_id": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERENCE_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnostic_view_id": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERENCE_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnostic_view_id": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERENCE_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnostic_view_id": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERENCE_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERENCE_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnostic_view_id": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERENCE_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnostic_view_id": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERENCE_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnostic_view_id": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERENCE_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "diagnostic_view_id": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Referral Review Command

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_REVIEW_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_REVIEW_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_REVIEW_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_REVIEW_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_REVIEW_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_REVIEW_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_REVIEW_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_REVIEW_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_REVIEW_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_REVIEW_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_REVIEW_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_REVIEW_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_REVIEW__REPORT__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_REVIEW__REPORT__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_REVIEW__COMMUNICATION_METHOD__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFERRAL_REVIEW__COMMUNICATION_METHOD__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

#### Approve Refill Command

<table>
  <thead>
    <tr><th colspan="2">APPROVE_REFILL_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "refills": int
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPROVE_REFILL_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "refills": int
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPROVE_REFILL_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "refills": int
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPROVE_REFILL_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "refills": int
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPROVE_REFILL_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "refills": int
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPROVE_REFILL_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "refills": int
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPROVE_REFILL_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "refills": int
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPROVE_REFILL_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "refills": int
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPROVE_REFILL_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "refills": int
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPROVE_REFILL_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "refills": int
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPROVE_REFILL_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPROVE_REFILL_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "refills": int
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPROVE_REFILL_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "refills": int
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPROVE_REFILL_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "refills": int
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPROVE_REFILL_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "refills": int
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Deny Refill Command

<table>
  <thead>
    <tr><th colspan="2">DENY_REFILL_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "response_type": str
  "reason_code": str
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DENY_REFILL_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "response_type": str
  "reason_code": str
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DENY_REFILL_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "response_type": str
  "reason_code": str
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DENY_REFILL_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "response_type": str
  "reason_code": str
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DENY_REFILL_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "response_type": str
  "reason_code": str
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DENY_REFILL_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "response_type": str
  "reason_code": str
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DENY_REFILL_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "response_type": str
  "reason_code": str
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DENY_REFILL_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "response_type": str
  "reason_code": str
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DENY_REFILL_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "response_type": str
  "reason_code": str
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DENY_REFILL_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "response_type": str
  "reason_code": str
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DENY_REFILL_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DENY_REFILL_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "response_type": str
  "reason_code": str
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DENY_REFILL_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "response_type": str
  "reason_code": str
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DENY_REFILL_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "response_type": str
  "reason_code": str
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">DENY_REFILL_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "response_type": str
  "reason_code": str
  "note_to_pharmacist": str
  "refill_request": int
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Refill Prescription Command

<table>
  <thead>
    <tr><th colspan="2">REFILL_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "prescribe": dict
  "indications": list[dict]
  "sig": str
  "days_supply": int
  "quantity_to_dispense": int
  "type_to_dispense": dict
  "refills": int
  "substitutions": str
  "pharmacy": dict
  "prescriber": dict
  "note_to_pharmacist": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL__INDICATIONS__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL__INDICATIONS__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL__PHARMACY__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL__PHARMACY__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL__PRESCRIBE__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[<a href='#medicationsearchresult'>MedicationSearchResult</a>]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL__PRESCRIBE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
  <tr><th colspan="2">REFILL__SUPERVISING_PROVIDER__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL__SUPERVISING_PROVIDER__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL__PRESCRIBER__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REFILL__PRESCRIBER__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Remove Allergy Command

<table>
  <thead>
    <tr><th colspan="2">REMOVE_ALLERGY_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_ALLERGY_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_ALLERGY_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_ALLERGY_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_ALLERGY_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_ALLERGY_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_ALLERGY_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_ALLERGY_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_ALLERGY_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_ALLERGY_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_ALLERGY_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_ALLERGY_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_ALLERGY_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_ALLERGY_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_ALLERGY_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "allergy": dict
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_ALLERGY__ALLERGY__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_ALLERGY__ALLERGY__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Remove Past Medical History Command

<table>
  <thead>
    <tr><th colspan="2">REMOVE_PAST_MEDICAL_HISTORY_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_PAST_MEDICAL_HISTORY_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_PAST_MEDICAL_HISTORY_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_PAST_MEDICAL_HISTORY_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_PAST_MEDICAL_HISTORY_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_PAST_MEDICAL_HISTORY_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_PAST_MEDICAL_HISTORY_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_PAST_MEDICAL_HISTORY_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_PAST_MEDICAL_HISTORY_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_PAST_MEDICAL_HISTORY_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_PAST_MEDICAL_HISTORY_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_PAST_MEDICAL_HISTORY_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_PAST_MEDICAL_HISTORY_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_PAST_MEDICAL_HISTORY_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_PAST_MEDICAL_HISTORY_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_PAST_MEDICAL_HISTORY__CONDITION__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REMOVE_PAST_MEDICAL_HISTORY__CONDITION__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

#### Resolve Condition Command

<table>
  <thead>
    <tr><th colspan="2">RESOLVE_CONDITION_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "show_in_condition_list": bool
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">RESOLVE_CONDITION_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "show_in_condition_list": bool
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">RESOLVE_CONDITION_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "show_in_condition_list": bool
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">RESOLVE_CONDITION_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">RESOLVE_CONDITION_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "show_in_condition_list": bool
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">RESOLVE_CONDITION_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "show_in_condition_list": bool
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">RESOLVE_CONDITION_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "show_in_condition_list": bool
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">RESOLVE_CONDITION_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "show_in_condition_list": bool
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">RESOLVE_CONDITION_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "show_in_condition_list": bool
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">RESOLVE_CONDITION_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "show_in_condition_list": bool
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">RESOLVE_CONDITION_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "show_in_condition_list": bool
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">RESOLVE_CONDITION_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "show_in_condition_list": bool
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">RESOLVE_CONDITION_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "show_in_condition_list": bool
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">RESOLVE_CONDITION_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "show_in_condition_list": bool
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">RESOLVE_CONDITION_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "condition": dict
  "show_in_condition_list": bool
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">RESOLVE_CONDITION__CONDITION__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">RESOLVE_CONDITION__CONDITION__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[<a href='#conditionsearchresult'>ConditionSearchResult</a>]</pre></td>
    </tr>
  </tbody>
</table>

#### Review of Systems Command

<table>
  <thead>
    <tr><th colspan="2">ROS_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ROS_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ROS_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ROS_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ROS_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ROS_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ROS_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ROS_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ROS_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ROS_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ROS_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ROS_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ROS_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ROS_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ROS_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ROS__QUESTIONNAIRE__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ROS__QUESTIONNAIRE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Snooze Protocol Command

<table>
  <thead>
    <tr><th colspan="2">SNOOZE_PROTOCOL_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "protocol_key": str
  "snooze_until_date": str
  "snooze_reason": str
  "snooze_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SNOOZE_PROTOCOL_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "protocol_key": str
  "snooze_until_date": str
  "snooze_reason": str
  "snooze_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SNOOZE_PROTOCOL_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "protocol_key": str
  "snooze_until_date": str
  "snooze_reason": str
  "snooze_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SNOOZE_PROTOCOL_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "protocol_key": str
  "snooze_until_date": str
  "snooze_reason": str
  "snooze_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SNOOZE_PROTOCOL_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "protocol_key": str
  "snooze_until_date": str
  "snooze_reason": str
  "snooze_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SNOOZE_PROTOCOL_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "protocol_key": str
  "snooze_until_date": str
  "snooze_reason": str
  "snooze_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SNOOZE_PROTOCOL_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "protocol_key": str
  "snooze_until_date": str
  "snooze_reason": str
  "snooze_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SNOOZE_PROTOCOL_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "protocol_key": str
  "snooze_until_date": str
  "snooze_reason": str
  "snooze_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SNOOZE_PROTOCOL_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "protocol_key": str
  "snooze_until_date": str
  "snooze_reason": str
  "snooze_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SNOOZE_PROTOCOL_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "protocol_key": str
  "snooze_until_date": str
  "snooze_reason": str
  "snooze_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SNOOZE_PROTOCOL_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "protocol_key": str
  "snooze_until_date": str
  "snooze_reason": str
  "snooze_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SNOOZE_PROTOCOL_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SNOOZE_PROTOCOL_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "protocol_key": str
  "snooze_until_date": str
  "snooze_reason": str
  "snooze_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SNOOZE_PROTOCOL_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "protocol_key": str
  "snooze_until_date": str
  "snooze_reason": str
  "snooze_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SNOOZE_PROTOCOL_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "protocol_key": str
  "snooze_until_date": str
  "snooze_reason": str
  "snooze_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SNOOZE_PROTOCOL__PROTOCOL__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SNOOZE_PROTOCOL__PROTOCOL__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

#### Stop Medication Command

<table>
  <thead>
    <tr><th colspan="2">STOP_MEDICATION_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STOP_MEDICATION_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STOP_MEDICATION_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STOP_MEDICATION_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STOP_MEDICATION_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STOP_MEDICATION_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STOP_MEDICATION_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STOP_MEDICATION_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STOP_MEDICATION_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STOP_MEDICATION_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STOP_MEDICATION_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STOP_MEDICATION_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STOP_MEDICATION_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STOP_MEDICATION_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STOP_MEDICATION_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "medication": dict
  "rationale": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STOP_MEDICATION__MEDICATION__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[<a href='#medicationsearchresult'>MedicationSearchResult</a>]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STOP_MEDICATION__MEDICATION__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Structured Assessment Command

<table>
  <thead>
    <tr><th colspan="2">STRUCTURED_ASSESSMENT_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STRUCTURED_ASSESSMENT_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STRUCTURED_ASSESSMENT_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STRUCTURED_ASSESSMENT_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STRUCTURED_ASSESSMENT_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STRUCTURED_ASSESSMENT_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STRUCTURED_ASSESSMENT_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STRUCTURED_ASSESSMENT_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STRUCTURED_ASSESSMENT_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STRUCTURED_ASSESSMENT_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STRUCTURED_ASSESSMENT_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STRUCTURED_ASSESSMENT_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STRUCTURED_ASSESSMENT_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STRUCTURED_ASSESSMENT_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STRUCTURED_ASSESSMENT_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "questionnaire": dict
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STRUCTURED_ASSESSMENT__QUESTIONNAIRE__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">STRUCTURED_ASSESSMENT__QUESTIONNAIRE__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Surgical History Command

<table>
  <thead>
    <tr><th colspan="2">SURGICAL_HISTORY_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_surgical_history": dict
  "approximate_date":
    "input": str
    "date": str
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SURGICAL_HISTORY_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_surgical_history": dict
  "approximate_date":
    "input": str
    "date": str
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SURGICAL_HISTORY_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_surgical_history": dict
  "approximate_date":
    "input": str
    "date": str
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SURGICAL_HISTORY_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SURGICAL_HISTORY_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_surgical_history": dict
  "approximate_date":
    "input": str
    "date": str
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SURGICAL_HISTORY_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_surgical_history": dict
  "approximate_date":
    "input": str
    "date": str
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SURGICAL_HISTORY_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_surgical_history": dict
  "approximate_date":
    "input": str
    "date": str
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SURGICAL_HISTORY_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_surgical_history": dict
  "approximate_date":
    "input": str
    "date": str
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SURGICAL_HISTORY_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_surgical_history": dict
  "approximate_date":
    "input": str
    "date": str
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SURGICAL_HISTORY_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_surgical_history": dict
  "approximate_date":
    "input": str
    "date": str
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SURGICAL_HISTORY_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_surgical_history": dict
  "approximate_date":
    "input": str
    "date": str
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SURGICAL_HISTORY_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_surgical_history": dict
  "approximate_date":
    "input": str
    "date": str
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SURGICAL_HISTORY_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_surgical_history": dict
  "approximate_date":
    "input": str
    "date": str
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SURGICAL_HISTORY_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_surgical_history": dict
  "approximate_date":
    "input": str
    "date": str
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SURGICAL_HISTORY_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "past_surgical_history": dict
  "approximate_date":
    "input": str
    "date": str
  "comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SURGICAL_HISTORY__PAST_SURGICAL_HISTORY__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SURGICAL_HISTORY__PAST_SURGICAL_HISTORY__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Task Command

<table>
  <thead>
    <tr><th colspan="2">TASK_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "assign_to": dict
  "due_date": str
  "priority": str
  "comment": str
  "labels": list[dict]
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "assign_to": dict
  "due_date": str
  "priority": str
  "comment": str
  "labels": list[dict]
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "assign_to": dict
  "due_date": str
  "priority": str
  "comment": str
  "labels": list[dict]
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "assign_to": dict
  "due_date": str
  "priority": str
  "comment": str
  "labels": list[dict]
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "assign_to": dict
  "due_date": str
  "priority": str
  "comment": str
  "labels": list[dict]
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "assign_to": dict
  "due_date": str
  "priority": str
  "comment": str
  "labels": list[dict]
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "assign_to": dict
  "due_date": str
  "priority": str
  "comment": str
  "labels": list[dict]
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "assign_to": dict
  "due_date": str
  "priority": str
  "comment": str
  "labels": list[dict]
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "assign_to": dict
  "due_date": str
  "priority": str
  "comment": str
  "labels": list[dict]
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "assign_to": dict
  "due_date": str
  "priority": str
  "comment": str
  "labels": list[dict]
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "assign_to": dict
  "due_date": str
  "priority": str
  "comment": str
  "labels": list[dict]
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "assign_to": dict
  "due_date": str
  "priority": str
  "comment": str
  "labels": list[dict]
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "assign_to": dict
  "due_date": str
  "priority": str
  "comment": str
  "labels": list[dict]
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "assign_to": dict
  "due_date": str
  "priority": str
  "comment": str
  "labels": list[dict]
  "linked_items": list[dict]
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK__ASSIGN_TO__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK__ASSIGN_TO__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK__LABELS__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">TASK__LABELS__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Update Diagnosis Command

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "conditionId": str
  "newConditionCode": str
  "background": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "conditionId": str
  "newConditionCode": str
  "background": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "conditionId": str
  "newConditionCode": str
  "background": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "conditionId": str
  "newConditionCode": str
  "background": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "conditionId": str
  "newConditionCode": str
  "background": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "conditionId": str
  "newConditionCode": str
  "background": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "conditionId": str
  "newConditionCode": str
  "background": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "conditionId": str
  "newConditionCode": str
  "background": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "conditionId": str
  "newConditionCode": str
  "background": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "conditionId": str
  "newConditionCode": str
  "background": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "conditionId": str
  "newConditionCode": str
  "background": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "conditionId": str
  "newConditionCode": str
  "background": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "conditionId": str
  "newConditionCode": str
  "background": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "conditionId": str
  "newConditionCode": str
  "background": str
  "narrative": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS__CONDITION__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS__CONDITION__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS__NEW_CONDITION__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_DIAGNOSIS__NEW_CONDITION__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

#### Update Goal Command

<table>
  <thead>
    <tr><th colspan="2">UPDATE_GOAL_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": dict
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_GOAL_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": dict
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_GOAL_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": dict
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_GOAL_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_GOAL_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": dict
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_GOAL_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": dict
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_GOAL_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": dict
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_GOAL_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": dict
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_GOAL_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": dict
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_GOAL_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": dict
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_GOAL_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": dict
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_GOAL_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": dict
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_GOAL_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": dict
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_GOAL_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": dict
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_GOAL_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "goal_statement": dict
  "due_date": str
  "achievement_status": str
  "priority": str
  "progress": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_GOAL__GOAL_STATEMENT__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UPDATE_GOAL__GOAL_STATEMENT__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

#### Uncategorized Document Review Command

<table>
  <thead>
    <tr><th colspan="2">UNCATEGORIZED_DOCUMENT_REVIEW_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UNCATEGORIZED_DOCUMENT_REVIEW_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UNCATEGORIZED_DOCUMENT_REVIEW_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UNCATEGORIZED_DOCUMENT_REVIEW_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UNCATEGORIZED_DOCUMENT_REVIEW_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UNCATEGORIZED_DOCUMENT_REVIEW_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UNCATEGORIZED_DOCUMENT_REVIEW_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UNCATEGORIZED_DOCUMENT_REVIEW_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UNCATEGORIZED_DOCUMENT_REVIEW_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UNCATEGORIZED_DOCUMENT_REVIEW_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UNCATEGORIZED_DOCUMENT_REVIEW_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UNCATEGORIZED_DOCUMENT_REVIEW_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "report": str
  "message_to_patient": str
  "communication_method": str
  "internal_comment": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UNCATEGORIZED_DOCUMENT_REVIEW__REPORT__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UNCATEGORIZED_DOCUMENT_REVIEW__REPORT__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UNCATEGORIZED_DOCUMENT_REVIEW__COMMUNICATION_METHOD__PRE_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">UNCATEGORIZED_DOCUMENT_REVIEW__COMMUNICATION_METHOD__POST_SEARCH</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"search_term": str
"user": {
  "staff": staff_key
}
"results": list[dict]</pre></td>
    </tr>
  </tbody>
</table>

#### Visual Exam Finding

<table>
  <thead>
    <tr><th colspan="2">VISUAL_EXAM_FINDING_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "narrative": str
  "image": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VISUAL_EXAM_FINDING_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "narrative": str
  "image": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VISUAL_EXAM_FINDING_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "narrative": str
  "image": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VISUAL_EXAM_FINDING_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "narrative": str
  "image": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VISUAL_EXAM_FINDING_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "narrative": str
  "image": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VISUAL_EXAM_FINDING_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "narrative": str
  "image": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VISUAL_EXAM_FINDING_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "narrative": str
  "image": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VISUAL_EXAM_FINDING_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "narrative": str
  "image": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VISUAL_EXAM_FINDING_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "narrative": str
  "image": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VISUAL_EXAM_FINDING_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "narrative": str
  "image": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VISUAL_EXAM_FINDING_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VISUAL_EXAM_FINDING_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "narrative": str
  "image": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VISUAL_EXAM_FINDING_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "narrative": str
  "image": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VISUAL_EXAM_FINDING_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "narrative": str
  "image": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VISUAL_EXAM_FINDING_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "title": str
  "narrative": str
  "image": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

#### Vitals Command

<table>
  <thead>
    <tr><th colspan="2">VITALS_COMMAND__POST_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "height": str
  "weight_lbs": str
  "weight_oz": str
  "waist_circumference": str
  "body_temperature": str
  "body_temperature_site": str
  "blood_pressure_systole": int
  "blood_pressure_diastole": str
  "blood_pressure_position_and_site": str
  "pulse": str
  "pulse_rhythm": str
  "respiration_rate": int
  "oxygen saturation": str
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VITALS_COMMAND__POST_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "height": str
  "weight_lbs": str
  "weight_oz": str
  "waist_circumference": str
  "body_temperature": str
  "body_temperature_site": str
  "blood_pressure_systole": int
  "blood_pressure_diastole": str
  "blood_pressure_position_and_site": str
  "pulse": str
  "pulse_rhythm": str
  "respiration_rate": int
  "oxygen saturation": str
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VITALS_COMMAND__POST_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "height": str
  "weight_lbs": str
  "weight_oz": str
  "waist_circumference": str
  "body_temperature": str
  "body_temperature_site": str
  "blood_pressure_systole": int
  "blood_pressure_diastole": str
  "blood_pressure_position_and_site": str
  "pulse": str
  "pulse_rhythm": str
  "respiration_rate": int
  "oxygen saturation": str
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VITALS_COMMAND__AVAILABLE_ACTIONS</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"actions":
  "name": string
"user":
  "staff": staff_id
</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VITALS_COMMAND__POST_VALIDATION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "height": str
  "weight_lbs": str
  "weight_oz": str
  "waist_circumference": str
  "body_temperature": str
  "body_temperature_site": str
  "blood_pressure_systole": int
  "blood_pressure_diastole": str
  "blood_pressure_position_and_site": str
  "pulse": str
  "pulse_rhythm": str
  "respiration_rate": int
  "oxygen saturation": str
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VITALS_COMMAND__POST_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "height": str
  "weight_lbs": str
  "weight_oz": str
  "waist_circumference": str
  "body_temperature": str
  "body_temperature_site": str
  "blood_pressure_systole": int
  "blood_pressure_diastole": str
  "blood_pressure_position_and_site": str
  "pulse": str
  "pulse_rhythm": str
  "respiration_rate": int
  "oxygen saturation": str
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VITALS_COMMAND__POST_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "height": str
  "weight_lbs": str
  "weight_oz": str
  "waist_circumference": str
  "body_temperature": str
  "body_temperature_site": str
  "blood_pressure_systole": int
  "blood_pressure_diastole": str
  "blood_pressure_position_and_site": str
  "pulse": str
  "pulse_rhythm": str
  "respiration_rate": int
  "oxygen saturation": str
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VITALS_COMMAND__POST_INSERTED_INTO_NOTE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "height": str
  "weight_lbs": str
  "weight_oz": str
  "waist_circumference": str
  "body_temperature": str
  "body_temperature_site": str
  "blood_pressure_systole": int
  "blood_pressure_diastole": str
  "blood_pressure_position_and_site": str
  "pulse": str
  "pulse_rhythm": str
  "respiration_rate": int
  "oxygen saturation": str
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VITALS_COMMAND__POST_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "height": str
  "weight_lbs": str
  "weight_oz": str
  "waist_circumference": str
  "body_temperature": str
  "body_temperature_site": str
  "blood_pressure_systole": int
  "blood_pressure_diastole": str
  "blood_pressure_position_and_site": str
  "pulse": str
  "pulse_rhythm": str
  "respiration_rate": int
  "oxygen saturation": str
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VITALS_COMMAND__PRE_COMMIT</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "height": str
  "weight_lbs": str
  "weight_oz": str
  "waist_circumference": str
  "body_temperature": str
  "body_temperature_site": str
  "blood_pressure_systole": int
  "blood_pressure_diastole": str
  "blood_pressure_position_and_site": str
  "pulse": str
  "pulse_rhythm": str
  "respiration_rate": int
  "oxygen saturation": str
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VITALS_COMMAND__PRE_DELETE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "height": str
  "weight_lbs": str
  "weight_oz": str
  "waist_circumference": str
  "body_temperature": str
  "body_temperature_site": str
  "blood_pressure_systole": int
  "blood_pressure_diastole": str
  "blood_pressure_position_and_site": str
  "pulse": str
  "pulse_rhythm": str
  "respiration_rate": int
  "oxygen saturation": str
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VITALS_COMMAND__PRE_ENTER_IN_ERROR</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "height": str
  "weight_lbs": str
  "weight_oz": str
  "waist_circumference": str
  "body_temperature": str
  "body_temperature_site": str
  "blood_pressure_systole": int
  "blood_pressure_diastole": str
  "blood_pressure_position_and_site": str
  "pulse": str
  "pulse_rhythm": str
  "respiration_rate": int
  "oxygen saturation": str
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VITALS_COMMAND__PRE_EXECUTE_ACTION</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "height": str
  "weight_lbs": str
  "weight_oz": str
  "waist_circumference": str
  "body_temperature": str
  "body_temperature_site": str
  "blood_pressure_systole": int
  "blood_pressure_diastole": str
  "blood_pressure_position_and_site": str
  "pulse": str
  "pulse_rhythm": str
  "respiration_rate": int
  "oxygen saturation": str
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VITALS_COMMAND__PRE_ORIGINATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "height": str
  "weight_lbs": str
  "weight_oz": str
  "waist_circumference": str
  "body_temperature": str
  "body_temperature_site": str
  "blood_pressure_systole": int
  "blood_pressure_diastole": str
  "blood_pressure_position_and_site": str
  "pulse": str
  "pulse_rhythm": str
  "respiration_rate": int
  "oxygen saturation": str
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">VITALS_COMMAND__PRE_UPDATE</th></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": command_uuid
"type": <a href='/sdk/data-command/'>Command</a></pre></td>
      <td><pre>"fields":
  "height": str
  "weight_lbs": str
  "weight_oz": str
  "waist_circumference": str
  "body_temperature": str
  "body_temperature_site": str
  "blood_pressure_systole": int
  "blood_pressure_diastole": str
  "blood_pressure_position_and_site": str
  "pulse": str
  "pulse_rhythm": str
  "respiration_rate": int
  "oxygen saturation": str
  "note": str
"note":
  "uuid": note_id
"patient":
  "id": pt_id</pre></td>
    </tr>
  </tbody>
</table>

### Patient Portal Events

<table>
  <thead>
    <tr><th colspan="3">PATIENT_PORTAL__APPOINTMENT_CANCELED</th></tr>
    <tr><td colspan="3">Occurs after an appointment is canceled</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>appt_id</pre></td>
      <td><pre><a href='/sdk/data-appointment/'>Appointment</a></pre></td>
      <td><pre>None</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">PATIENT_PORTAL__APPOINTMENT_RESCHEDULED</th></tr>
    <tr><td colspan="3">Occurs after an appointment is rescheduled</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>appt_id</pre></td>
      <td><pre><a href='/sdk/data-appointment/'>Appointment</a></pre></td>
      <td><pre>None</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">PATIENT_PORTAL__APPOINTMENT_CAN_BE_CANCELED</th></tr>
    <tr><td colspan="3">Occurs when checking if an appointment can be canceled</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>appt_id</pre></td>
      <td><pre><a href='/sdk/data-appointment/'>Appointment</a></pre></td>
      <td><pre>None</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">PATIENT_PORTAL__APPOINTMENT_CAN_BE_RESCHEDULED</th></tr>
    <tr><td colspan="3">Occurs when checking if an appointment can be rescheduled</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>appt_id</pre></td>
      <td><pre><a href='/sdk/data-appointment/'>Appointment</a></pre></td>
      <td><pre>None</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">PATIENT_PORTAL__APPOINTMENTS__SLOTS__POST_SEARCH</th></tr>
    <tr><td colspan="3">Occurs after the appointment slots search has been done, allowing the values to be modified</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>"slots_by_provider": str, JSON
    {provider: {date: [{"start", "end"}]}}</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">PATIENT_PORTAL__APPOINTMENTS__FORM_APPOINTMENT_TYPES__PRE_SEARCH</th></tr>
    <tr><td colspan="3">Occurs before appointment types are resolved, allowing the internal values to be bypassed</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>None</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">PATIENT_PORTAL__APPOINTMENTS__FORM_APPOINTMENT_TYPES__POST_SEARCH</th></tr>
    <tr><td colspan="3">Occurs after appointment types are resolved, allowing the internal values to be modified</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>"appointment_types": [{"id", "title"}]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">PATIENT_PORTAL__APPOINTMENTS__FORM_LOCATIONS__PRE_SEARCH</th></tr>
    <tr><td colspan="3">Occurs before appointment locations are resolved, allowing the internal values to be bypassed</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>None</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">PATIENT_PORTAL__APPOINTMENTS__FORM_LOCATIONS__POST_SEARCH</th></tr>
    <tr><td colspan="3">Occurs after appointment locations are resolved, allowing the internal values to be modified</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>"locations": [{"id", "title"}]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">PATIENT_PORTAL__APPOINTMENTS__FORM_PROVIDERS__PRE_SEARCH</th></tr>
    <tr><td colspan="3">Occurs before appointment providers are resolved, allowing the internal values to be bypassed</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>None</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">PATIENT_PORTAL__APPOINTMENTS__FORM_PROVIDERS__POST_SEARCH</th></tr>
    <tr><td colspan="3">Occurs after appointment providers are resolved, allowing the internal values to be modified</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>"providers": [{"id", "title"}]</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">PATIENT_PORTAL__GET_FORMS</th></tr>
    <tr><td colspan="3">Occurs on every page load of the Patient Portal; It only accepts the <a href="/sdk/patient-portal/#forms"><code>PATIENT_PORTAL__FORM_RESULT</code></a> effect as a return value</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>"requested_from": str["appointment" |
                      "labs" |
                      "login" |
                      "messaging" |
                      "my-health" |
                      "payment" |
                      "search-appointment"]</pre></td>
    </tr>
  </tbody>
</table>

<!-- source: discussion #1511 -->
`PATIENT_PORTAL__GET_FORMS` is the built-in mechanism for presenting patient forms: respond to it with one or more [`PATIENT_PORTAL__FORM_RESULT`](/sdk/patient-portal/#forms) effects (`FormResult`) and the questionnaires are shown to the patient in a modal after they log in. If you need a different presentation, such as a standalone page where a patient picks from a list of forms to complete before an upcoming appointment, build a custom <a href="/sdk/handlers-applications/">Application</a> in the patient portal (a `portal_menu_item`-scoped Application that launches your own UI via `LaunchModalEffect`) rather than relying on the built-in forms modal.

<table>
  <thead>
    <tr><th colspan="3">PATIENT_PORTAL__DOCUMENT_DOWNLOADED</th></tr>
    <tr><td colspan="3">Occurs when a patient downloads a clinical document from the Patient Portal. Use it to keep your own record of what a patient has received, such as an after-visit summary or a lab requisition. The event is queued asynchronously once the document is generated, so a handler can't delay or block the download. See <a href='/sdk/patient-portal/#track-document-downloads'>Track Document Downloads</a> for the documents that fire it and the context each one carries.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>"document": str, one of
    "after_visit_summary"
    "lab_requisition"
    "imaging_requisition"
"note_id": str, the <a href='/sdk/data-note/#note'>Note</a> id
    (after_visit_summary only)
"order_id": str, the <a href='/sdk/data-labs/#laborder'>LabOrder</a> or
    <a href='/sdk/data-imaging/#imagingorder'>ImagingOrder</a> id
    (requisitions only)</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">PATIENT_PORTAL__GET_LOGIN_EMAIL</th></tr>
    <tr><td colspan="3">Occurs each time Canvas emails a patient a portal login link: an invite or password reset sent from the patient's profile, a <a href='/sdk/patient-portal/#send-invite'><code>SendInviteEffect</code></a>, or a login link the patient requests from the portal login page. Return a <a href='/sdk/patient-portal/#customize-the-login-email'><code>LoginEmailContent</code></a> effect to replace the email's subject and body. See <a href='/sdk/patient-portal/#customize-the-login-email'>Customize the Login Email</a>.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>"link_type": str, one of
    "invite"
    "reset"
"login_url": str
"practice_location_id": str,
    the <a href='/sdk/data-practicelocation/'>PracticeLocation</a> id
    the email is sent from
"default_subject": str
"default_body": str, HTML</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">PATIENT_PORTAL__POST_LOGIN</th></tr>
    <tr><td colspan="3">Occurs once, right after a patient logs in to the Patient Portal. Return a <code>LaunchModalEffect</code> with the <code>DEFAULT_MODAL</code> target to open a modal over the page the patient lands on. See <a href='/sdk/patient-portal/#show-a-modal-after-login'>Show a Modal After Login</a>.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>"login_method": str["credentials" |
                    "access_token" |
                    "registration"]</pre></td>
    </tr>
  </tbody>
</table>

<a id="patient_portal__widget_configuration"></a>
<table>
  <thead>
    <tr><th colspan="3">PATIENT_PORTAL__WIDGET_CONFIGURATION</th></tr>
    <tr><td colspan="3">Occurs when the Patient Portal landing page loads. See <a href="{% link _guides/custom-landing-page.md %}" target="_blank">Tailoring Portal Landing Page</a> for examples of how to use this event.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>None</pre></td>
    </tr>
  </tbody>
</table>

<a id="patient_portal__get_theme_configuration"></a>
<table>
  <thead>
    <tr><th colspan="3">PATIENT_PORTAL__GET_THEME_CONFIGURATION</th></tr>
    <tr><td colspan="3">Occurs when a Patient Portal page loads, including the login page. Return a <code>PatientPortalTheme</code> effect to theme the portal. See <a href='/sdk/patient-portal/#theme-the-patient-portal'>Theme the Patient Portal</a>.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>None</pre></td>
      <td><pre>None</pre></td>
      <td><pre>"business_line_id": str | null</pre></td>
    </tr>
  </tbody>
</table>

### Action Buttons Events

For more information on handling these events, see <a href="/sdk/handlers-action-buttons" target="_blank">Action Buttons</a>.

<!-- source: discussion #493 -->
Action button and application events include context about the user who triggered them, so you can tailor behavior to the current user (for example, only showing a button to a specific staff member):

```python
{
  "user": {
    "id": "<either staff or patient id>",
    "type": "Staff" | "Patient"
  }
}
```

This `user` context is available in an `ActionButton`'s `visible()` and `handle()` methods and in an `Application`'s `on_open()` method.

<table>
  <thead>
    <tr><th colspan="2">SHOW_NOTE_HEADER_BUTTON</th></tr>
    <tr><td colspan="2">Occurs when patient notes are being loaded</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre>
  "note_id": str
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SHOW_NOTE_FOOTER_BUTTON</th></tr>
    <tr><td colspan="2">Occurs when patient notes are being loaded</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre>
  "note_id": str
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SHOW_NOTE_BODY_BUTTON</th></tr>
    <tr><td colspan="2">Occurs when patient notes are being loaded</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre>
  "note_id": str
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SHOW_NOTE_BODY_AUTOMATION_BUTTON</th></tr>
    <tr><td colspan="2">Occurs when patient notes are being loaded</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre>
  "note_id": str
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SHOW_NOTE_HEADER_DROPDOWN_BUTTON</th></tr>
    <tr><td colspan="2">Occurs when patient notes are being loaded</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre>
  "note_id": str
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">SHOW_CHART_PATIENT_HEADER_BUTTON</th></tr>
    <tr><td colspan="2">Occurs when the patient header is being loaded, on both the chart and the profile page. This location sits outside any note, so <code>note_id</code> is null.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre>
  "note_id": null
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">SHOW_CHART_SUMMARY_SOCIAL_DETERMINANTS_SECTION_BUTTON</th></tr>
    <tr><td colspan="3">Occurs when patient chart summary is being loaded, specifically for social determinants section</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a> | <a href='/sdk/data-patient/'>Patient</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">SHOW_CHART_SUMMARY_GOALS_SECTION_BUTTON</th></tr>
    <tr><td colspan="3">Occurs when patient chart summary is being loaded, specifically for goals section</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a> | <a href='/sdk/data-patient/'>Patient</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">SHOW_CHART_SUMMARY_CONDITIONS_SECTION_BUTTON</th></tr>
    <tr><td colspan="3">Occurs when patient chart summary is being loaded, specifically for conditions section</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a> | <a href='/sdk/data-patient/'>Patient</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">SHOW_CHART_SUMMARY_MEDICATIONS_SECTION_BUTTON</th></tr>
    <tr><td colspan="3">Occurs when patient chart summary is being loaded, specifically for medications section</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a> | <a href='/sdk/data-patient/'>Patient</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">SHOW_CHART_SUMMARY_ALLERGIES_SECTION_BUTTON</th></tr>
    <tr><td colspan="3">Occurs when patient chart summary is being loaded, specifically for allergies section</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a> | <a href='/sdk/data-patient/'>Patient</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">SHOW_CHART_SUMMARY_CARE_TEAMS_SECTION_BUTTON</th></tr>
    <tr><td colspan="3">Occurs when patient chart summary is being loaded, specifically for care teams section</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a> | <a href='/sdk/data-patient/'>Patient</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">SHOW_CHART_SUMMARY_VITALS_SECTION_BUTTON</th></tr>
    <tr><td colspan="3">Occurs when patient chart summary is being loaded, specifically for vitals section</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a> | <a href='/sdk/data-patient/'>Patient</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">SHOW_CHART_SUMMARY_IMMUNIZATIONS_SECTION_BUTTON</th></tr>
    <tr><td colspan="3">Occurs when patient chart summary is being loaded, specifically for immunizations section</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a> | <a href='/sdk/data-patient/'>Patient</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">SHOW_CHART_SUMMARY_SURGICAL_HISTORY_SECTION_BUTTON</th></tr>
    <tr><td colspan="3">Occurs when patient chart summary is being loaded, specifically for surgical history section</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a> | <a href='/sdk/data-patient/'>Patient</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">SHOW_CHART_SUMMARY_FAMILY_HISTORY_SECTION_BUTTON</th></tr>
    <tr><td colspan="3">Occurs when patient chart summary is being loaded, specifically for family history section</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a> | <a href='/sdk/data-patient/'>Patient</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="3">SHOW_CHART_SUMMARY_CODING_GAPS_SECTION_BUTTON</th></tr>
    <tr><td colspan="3">Occurs when patient chart summary is being loaded, specifically for coding gaps section</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Target type</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre><a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a> | <a href='/sdk/data-patient/'>Patient</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">ACTION_BUTTON_CLICKED</th></tr>
    <tr><td colspan="2">Occurs when an action button is clicked</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre>
  "key": action_button_key
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a> | <a href='/sdk/data-patient/'>Patient</a></pre></td>
    </tr>
  </tbody>
</table>

### Note Custom Content

<table>
  <thead>
    <tr><th colspan="2">NOTE__GET_CUSTOM_CONTENT</th></tr>
    <tr><td colspan="2">Occurs when a note renders on an instance in the <a href='/product-updates/note-revamp/'>revamped note beta program</a>. Plugins respond with custom content blocks to show above the note body or inside a note section. See the <a href='/sdk/effect-note-custom-content/'>Note Custom Content effect</a> for usage details.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td colspan="2">Target</td>
    </tr>
    <tr>
      <td colspan="2"><pre>note_id</pre></td>
    </tr>
  </tbody>
</table>

### Note Footer Configuration

<table>
  <thead>
    <tr><th colspan="2">NOTE_FOOTER__GET_CONFIGURATION</th></tr>
    <tr><td colspan="2">Occurs when a note's footer is loaded. Allows plugins to configure the footer — for example, to hide Canvas's default state-transition buttons so plugin-provided buttons replace them. See the <a href='/sdk/effect-note-footer-configuration/'>Note Footer Configuration effect</a> for usage details.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>note_id</pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

### Phone Dial Configuration

<table>
  <thead>
    <tr><th colspan="2">PHONE_DIAL__GET_CONFIGURATION</th></tr>
    <tr><td colspan="2">Occurs when a patient chart loads its phone numbers. Allows plugins to make those numbers clickable and choose whether the device or the plugin handles a click. See the <a href='/sdk/effect-phone-dial-configuration/'>Phone Dial Configuration effect</a> for usage details.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>patient_id</pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PHONE_NUMBER_CLICKED</th></tr>
    <tr><td colspan="2">Occurs when a user clicks a clickable phone number in a patient chart. Fires under both device and plugin handling. The context includes at least the following:</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>phone_number</pre></td>
      <td><pre>
  "phone_number": str
  "source": str
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a></pre></td>
    </tr>
  </tbody>
</table>

### Application Events

For more information on these events, see <a href="/sdk/handlers-applications" target="_blank">Applications</a>.

<table>
  <thead>
    <tr><th colspan="2">APPLICATION__ON_GET</th></tr>
    <tr><td colspan="2">Occurs when Canvas requests the available applications for a given scope. Handled automatically by <a href="/sdk/handlers-embedded-applications/#note-applications">Note Applications</a> to return application metadata via the <code>SHOW_APPLICATION</code> effect.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>scope</pre></td>
      <td><pre>
  "scope": str
  "patient":
    "id": str
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a> | <a href='/sdk/data-patient/'>Patient</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPLICATION__ON_OPEN</th></tr>
    <tr><td colspan="2">Occurs when a user clicks on an application icon to open it</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>application_id</pre></td>
      <td><pre>
  "patient":
    "id": str
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a> | <a href='/sdk/data-patient/'>Patient</a></pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPLICATION__ON_CONTEXT_CHANGE</th></tr>
    <tr><td colspan="2">Occurs when a user navigates to a different URL while an application is open. Currently supported for revenue workflows.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>application_id</pre></td>
      <td><pre>
  "url": str
  "patient":
    "id": str
  "user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a> | <a href='/sdk/data-patient/'>Patient</a>
  "claim": (optional)
    "id": str
  "claim_queue": (optional)
    "dbid": str</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">APPLICATION__GET_NOTIFICATION_BADGE</th></tr>
    <tr><td colspan="2">Occurs when Canvas loads applications and requests the current notification badge count. Respond by overriding <code>compute_notification_badge()</code> on your <a href="/sdk/handlers-applications/#notification-badges">Application</a> handler.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>application_id</pre></td>
      <td><pre>
  "staff":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a>
  "patient":
    "id": str
    "type": <a href='/sdk/data-patient/'>Patient</a></pre></td>
    </tr>
  </tbody>
</table>


### Payment Processor Events

These events drive the custom [Payment Processor](/sdk/handlers-payment-processors/) handlers. They are dispatched as a user moves through a payment workflow, and the actor that initiated the workflow is set on each event (see [Event Actor](#event-actor)). Every event other than `REVENUE__PAYMENT_PROCESSOR__LIST` includes the `identifier` of the processor it targets, so a handler only acts when the identifier matches its own.

The `identifier` is the unique id of the payment processor handler the event is intended for. Canvas derives it from the handler's class (its module path and class name) and exposes it on the handler as `self.identifier`; it is the same value the handler advertises via the [`PaymentProcessorMetadata`](/sdk/payment-processor-effect/#paymentprocessormetadata) effect when responding to `REVENUE__PAYMENT_PROCESSOR__LIST`.

<table>
  <thead>
    <tr><th colspan="2">REVENUE__PAYMENT_PROCESSOR__LIST</th></tr>
    <tr><td colspan="2">Occurs when Canvas gathers the list of available payment processors. A handler responds with a <a href="/sdk/payment-processor-effect/#paymentprocessormetadata">PaymentProcessorMetadata</a> effect.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>None</pre></td>
      <td><pre>"payment_type": str  # optional, e.g. "card"</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REVENUE__PAYMENT_PROCESSOR__SELECTED</th></tr>
    <tr><td colspan="2">Occurs when a payment processor is selected. A handler responds with one or more <a href="/sdk/payment-processor-effect/#paymentprocessorform">PaymentProcessorForm</a> effects.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>None</pre></td>
      <td><pre>"identifier": str
"intent": str  # optional, "pay" | "add_card"
"patient":
    "id": str  # optional</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REVENUE__PAYMENT_PROCESSOR__CHARGE</th></tr>
    <tr><td colspan="2">Occurs when a card is charged. A handler responds with a <a href="/sdk/payment-processor-effect/#cardtransaction">CardTransaction</a> effect.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>None</pre></td>
      <td><pre>"identifier": str
"amount": str
"token": str
"additional_context": str  # optional
"patient":
    "id": str  # optional</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REVENUE__PAYMENT_PROCESSOR__PAYMENT_METHODS__LIST</th></tr>
    <tr><td colspan="2">Occurs when Canvas lists a patient's saved payment methods. A handler responds with one or more <a href="/sdk/payment-processor-effect/#paymentmethod">PaymentMethod</a> effects.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>None</pre></td>
      <td><pre>"identifier": str
"patient":
    "id": str  # optional</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REVENUE__PAYMENT_PROCESSOR__PAYMENT_METHODS__ADD</th></tr>
    <tr><td colspan="2">Occurs when a payment method is added for a patient. A handler responds with an <a href="/sdk/payment-processor-effect/#addpaymentmethodresponse">AddPaymentMethodResponse</a> effect.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>None</pre></td>
      <td><pre>"identifier": str
"token": str
"additional_context": str  # optional
"patient":
    "id": str</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">REVENUE__PAYMENT_PROCESSOR__PAYMENT_METHODS__REMOVE</th></tr>
    <tr><td colspan="2">Occurs when a payment method is removed for a patient. A handler responds with a <a href="/sdk/payment-processor-effect/#removepaymentmethodresponse">RemovePaymentMethodResponse</a> effect.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>None</pre></td>
      <td><pre>"identifier": str
"token": str
"patient":
    "id": str</pre></td>
    </tr>
  </tbody>
</table>

### Stored Card Charge Events

This event reports the outcome of a <a href="{% link _sdk/effects/stored_card_charge.md %}">Charge Stored Card</a> effect. Unlike the payment processor events above, it is not a request for a handler to respond to: the charge has already been attempted, and nothing a handler returns changes it. Handle it to reconcile the result, and correlate it with the charge that produced it using `idempotency_key`, which is echoed from the request.

Apart from `success` and `error`, every value arrives as a string or `null`, including the amount and the ids that were UUIDs on the request. The context is already parsed into a dictionary on `self.event.context`, and the actor is the one that emitted the originating effect.

<table>
  <thead>
    <tr><th colspan="2">REVENUE__STORED_CARD__CHARGE_RESPONSE</th></tr>
    <tr><td colspan="2">Occurs when a <a href="{% link _sdk/effects/stored_card_charge.md %}">ChargeStoredCard</a> effect has finished processing, whether or not the card was charged. Carries no card data or PHI.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": pt_id
"type": <a href='/sdk/data-patient/#patient'>Patient</a></pre></td>
      <td><pre>"success": bool          # whether the card was charged
"payment_intent_id": str # processor's payment id, null on failure
"error":                 # null on success
    "code": str          # see <a href="{% link _sdk/effects/stored_card_charge.md %}#error-codes">Error codes</a>
    "message": str
"idempotency_key": str   # echoed, use this to correlate
"patient_id": str        # echoed, a <a href='/sdk/data-patient/#patient'>Patient</a> id
"payment_card_id": str   # echoed, a <a href='/sdk/data-payment-card/'>PaymentCard</a> id under Stripe
"claim_id": str          # echoed, a <a href='/sdk/data-claim/'>Claim</a> id, null when none
"amount": str            # echoed, the dollar amount submitted</pre></td>
    </tr>
  </tbody>
</table>

### Card Refund Events

These events report card refunds. `REVENUE__CARD_PAYMENT__REFUND_RESPONSE` answers a <a href="{% link _sdk/effects/card_refund.md %}">Refund Card Payment</a> effect, and only the refund's outcome; correlate it with your effect using `idempotency_key`. `REVENUE__CARD_REFUND__CREATED` and `REVENUE__CARD_REFUND__UPDATED` report every card refund, whether staff made it in Canvas or a plugin made it, so a plugin can follow refunds it didn't make. Nothing a handler returns changes the refund.

Amounts and ids arrive as strings. The context is already parsed into a dictionary on `self.event.context`.

<a id="revenue__card_payment__refund_response"></a>
<table>
  <thead>
    <tr><th colspan="2">REVENUE__CARD_PAYMENT__REFUND_RESPONSE</th></tr>
    <tr><td colspan="2">Occurs when a <a href="{% link _sdk/effects/card_refund.md %}">RefundCardPayment</a> effect has been processed, whether or not the refund was made. Carries no card details.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": credit_card_charge_id
"type": <a href='/sdk/data-posting/#creditcardcharge'>CreditCardCharge</a></pre></td>
      <td><pre>"idempotency_key": str        # echoed, use this to correlate
"refund_id": str              # the <a href='/sdk/data-posting/#cardrefund'>CardRefund</a> id, null when refused
"credit_card_charge_id": str  # echoed
"claim_id": str               # echoed, null for a whole-payment refund
"amount": str                 # the amount refunded, or echoed when refused
"status": str                 # null when refused, otherwise one of:
                              #   submitting
                              #   pending
                              #   succeeded
                              #   failed
                              #   canceled
"error":                      # null unless refused or declined
    "code": str               # see <a href="{% link _sdk/effects/card_refund.md %}#error-codes">Error codes</a>
    "message": str</pre></td>
    </tr>
  </tbody>
</table>

<a id="revenue__card_refund__created"></a>
<table>
  <thead>
    <tr><th colspan="2">REVENUE__CARD_REFUND__CREATED</th></tr>
    <tr><td colspan="2">Occurs when a card refund is made, from Canvas or a plugin, once the payment provider has given its first answer, or none.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": refund_id
"type": <a href='/sdk/data-posting/#cardrefund'>CardRefund</a></pre></td>
      <td><pre>"refund_id": str
"patient_id": str             # the <a href='/sdk/data-patient/#patient'>Patient</a> who paid
"credit_card_charge_id": str
"amount": str
"reason": str                 # requested_by_patient, duplicate or fraudulent
"status": str                 # one of:
                              #   submitting
                              #   pending
                              #   succeeded
                              #   failed
                              #   canceled
"succeeded_at": str           # ISO 8601, null until it succeeds
"failure_reason": str         # why it failed or was canceled,
                              # null otherwise
"claim_refunds": [            # what it took from each claim
    "claim_id": str
    "amount": str
]
"plugin_name": str            # the plugin that made it, null when made in Canvas
"originator":                 # null when Canvas made it for a plugin
    "id": str                 # the <a href='/sdk/data-staff/#staff'>Staff</a> who started it</pre></td>
    </tr>
  </tbody>
</table>

`claim_refunds` lists each claim once the refund is posted, which is when the provider accepts it. Before that, a claim refund lists its claim with the amount asked for, and a whole-payment refund lists none.

`failure_reason` is a message for staff when the refund never went through, or the provider's code, such as `lost_or_stolen_card`, when the card's bank returned a refund that had succeeded.

<a id="revenue__card_refund__updated"></a>
<table>
  <thead>
    <tr><th colspan="2">REVENUE__CARD_REFUND__UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a card refund's status changes after it was made. The provider finished, declined, or canceled it, or reversed it when the card's bank returned it. Canvas finds the change in its status checks, or when someone selects Check status in the claim's activity log.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": refund_id
"type": <a href='/sdk/data-posting/#cardrefund'>CardRefund</a></pre></td>
      <td><pre># Every field of REVENUE__CARD_REFUND__CREATED, as the refund
# now stands, and:
"previous_status": str        # the status before this change</pre></td>
    </tr>
  </tbody>
</table>

### Patient Chart Configuration

<table>
  <thead>
    <tr><th colspan="2">PATIENT_CHART__CONDITIONS</th></tr>
    <tr><td colspan="2">Occurs when the conditions are loaded on the patient chart.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": patient_id
"type": <a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>"conditions":
    "id": condition id
    "codings":
      "code": str
      "system": str
      "display": str</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_CHART__MEDICATIONS</th></tr>
    <tr><td colspan="2">Occurs when the medications are loaded on the patient chart.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": patient_id
"type": <a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>"medications":
    "id": medication id
    "codings":
      "code": str
      "system": str
      "display": str</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_CHART__DETECTED_ISSUES</th></tr>
    <tr><td colspan="2">Occurs when the detected issues are loaded on the patient chart. The context is a bare list rather than an object keyed by name, so iterate <code>self.context</code> directly. Each entry carries only an <code>id</code>; read anything else about the issue through <a href='/sdk/data-detectedissue/'>DetectedIssue</a>.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": patient_id
"type": <a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>list of:
    "id": detected issue id</pre></td>
    </tr>
  </tbody>
</table>

### Patient Timeline Configuration

<table>
  <thead>
    <tr><th colspan="2">PATIENT_TIMELINE__GET_CONFIGURATION</th></tr>
    <tr><td colspan="2">Occurs when a patient's chart is loaded. Allows plugins to configure which note types are visible on the timeline, and which the New Note button may offer. See the <a href='/sdk/effect-patient-timeline/'>Patient Timeline effect</a> for usage details.</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": patient_key
"type": <a href='/sdk/data-patient/'>Patient</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

### Patient Group

<table>
  <thead>
    <tr><th colspan="2">PATIENT_GROUP_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a patient group is created</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": patient_group_id
"type": <a href='/sdk/data-patient-group/'>Patient Group</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_GROUP_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a patient group is updated</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": patient_group_id
"type": <a href='/sdk/data-patient-group/'>Patient Group</a></pre></td>
      <td><pre>empty</pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_GROUP_MEMBERSHIP_CREATED</th></tr>
    <tr><td colspan="2">Occurs when a patient is added as a member of a group</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": patient_group_id
"type": <a href='/sdk/data-patient-group/'>Patient Group</a></pre></td>
      <td><pre>"patient":
        "id": str
      "group": 
        "id": str
      </pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_GROUP_MEMBERSHIP_UPDATED</th></tr>
    <tr><td colspan="2">Occurs when a patient’s group membership is updated</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
      <td><pre>"id": patient_group_id
"type": <a href='/sdk/data-patient-group/'>Patient Group</a></pre></td>
      <td><pre>"patient":
        "id": str
      "group": 
        "id": str
      </pre></td>
    </tr>
  </tbody>
</table>

<table>
  <thead>
    <tr><th colspan="2">PATIENT_GROUP_MEMBERSHIP_DELETED</th></tr>
    <tr><td colspan="2">Occurs when a patient member is removed from a patient group</td></tr>
  </thead>
  <tbody>
    <tr>
      <td>Target object</td>
      <td>Context object</td>
    </tr>
    <tr>
     <td><pre>"id": patient_group_id
"type": <a href='/sdk/data-patient-group/'>Patient Group</a></pre></td>
      <td><pre>"patient":
        "id": str
      "group": 
        "id": str</pre></td>
    </tr>
  </tbody>
</table>

### SSO Events

For more information on these events, see <a href="/sdk/sso/" target="_blank">SSO Capabilities</a>.

<table>
  <colgroup>
    <col width="30%"/>
    <col width="70%"/>
  </colgroup>
  <thead>
    <th>Event</th>
    <th>Occurs when</th>
  </thead>
  <tbody>
    <tr>
      <td>SSO__PROCESS_ADDITIONAL_REQUEST_DATA</td>
      <td>A user has just authenticated via SAML SSO. Read-only access to the SAML response. See <a href="/sdk/sso/#sso__process_additional_request_data">SSO Capabilities</a>.</td>
    </tr>
    <tr>
      <td>SSO__GET_POST_LOGIN_REDIRECT</td>
      <td>A user has just authenticated via SAML SSO and Canvas is deciding where to send them. Return a <a href="/sdk/effect-redirect/">REDIRECT_CONTEXT</a> effect to override the destination. See <a href="/sdk/sso/#sso__get_post_login_redirect">SSO Capabilities</a>.</td>
    </tr>
  </tbody>
</table>

### Other Events

<table>
  <colgroup>
    <col width="30%"/>
    <col width="70%"/>
  </colgroup>
  <thead>
    <th>Event</th>
    <th>Occurs when</th>
  </thead>
  <tbody>
    <tr>
      <td>UNKNOWN</td>
      <td>Default event type unlikely to ever be emitted.</td>
    </tr>
    <tr>
      <td>CRON</td>
      <td>This event fires regularly and can be used for scheduled tasks. See <a href='/sdk/handlers-crontask/'>CronTask</a>.</td>
    </tr>
    <tr>
      <td>PATIENT_CHART_SUMMARY__SECTION_CONFIGURATION</td>
      <!-- source: discussion #650 -->
      <td>A patient chart's summary section is loading. This event fires very frequently — potentially tens of times per page load — so it should <b>not</b> be used to trigger database writes such as creating banner alerts or making API requests; doing so will slow page loads considerably. Create banner alerts at the time the underlying data is written (for example, on a patient external identifier event) rather than at display time.</td>
    </tr>
    <tr>
      <td>PATIENT_CHART_SUMMARY__GET_CUSTOM_SECTION</td>
      <td>Canvas is requesting the content for a custom patient chart summary section. See <a href='/sdk/patient-chart-summary-custom-section-handler/'>Patient Chart Summary Custom Section Handler</a>.</td>
    </tr>
    <tr>
      <td>PANEL_SECTIONS_CONFIGURATION</td>
      <td>The panel section is loading.</td>
    </tr>
    <tr>
      <td>GET_PROVIDER_MENU_CONFIGURATION</td>
      <td>The provider (hamburger) menu is loading. See <a href='/sdk/layout-effect/#provider-menu-configuration'>Provider Menu Configuration</a>.</td>
    </tr>
    <tr>
      <td>PLUGIN_CREATED</td>
      <td>A plugin is uploaded for the first time. See <a href="{% link _sdk/effects/protocol_cards.md %}" target="_blank">ProtocolCards</a> and <a href="{% link _sdk/effects/banner_alerts.md %}" target="_blank">BannerAlerts</a> for examples of how to use this event.</td>
    </tr>
    <tr>
      <td>PLUGIN_UPDATED</td>
      <td>A plugin is enabled, its code changes, or <code>canvas config set</code> or <code>canvas config unset</code> through Canvas Platform changes one of its <a href="/sdk/secrets/#configuring-variables-from-the-cli">variables</a>. See <a href="{% link _sdk/effects/protocol_cards.md %}" target="_blank">ProtocolCards</a> and <a href="{% link _sdk/effects/banner_alerts.md %}" target="_blank">BannerAlerts</a> for examples of how to use this event.</td>
    </tr>
    <tr>
      <td>PATIENT_PROFILE__ADD_PHARMACY__POST_SEARCH</td>
      <td>Adding a pharmacy for a patient in their profile. Reply with <code>PATIENT_PROFILE__ADD_PHARMACY__POST_SEARCH_RESULTS</code> to supply the results.</td>
    </tr>
    <tr>
      <td>FAX__RECIPIENT__PRE_SEARCH</td>
      <td>Searching for a fax recipient, before the search runs. Reply with <code>AUTOCOMPLETE_SEARCH_RESULTS</code> to supply the results; returning nothing runs the normal search. See <a href="/sdk/data-serviceprovider/#search-results">Service Provider search results</a>.
      <br />Context object:
      <pre>"search_term": str
"source": "fax"
"results": list[dict]
"user":
    "staff": str</pre></td>
    </tr>
    <tr>
      <td>FAX__RECIPIENT__POST_SEARCH</td>
      <td>Searching for a fax recipient, after the search runs. Reply with <code>AUTOCOMPLETE_SEARCH_RESULTS</code> to replace or annotate the results.
      <br />Context object:
      <pre>"search_term": str
"source": "fax"
"results": list[dict]
"user":
    "staff": str</pre></td>
    </tr>
    <tr>
      <td>PATIENT_PROFILE__EXTERNAL_CARE_TEAM__PRE_SEARCH</td>
      <td>Searching for a provider to add to a patient's external care team, before the search runs. Reply with <code>AUTOCOMPLETE_SEARCH_RESULTS</code> to supply the results; returning nothing runs the normal search.
      <br />Context object:
      <pre>"search_term": str
"source": "care_team"
"results": list[dict]
"user":
    "staff": str</pre></td>
    </tr>
    <tr>
      <td>PATIENT_PROFILE__EXTERNAL_CARE_TEAM__POST_SEARCH</td>
      <td>Searching for a provider to add to a patient's external care team, after the search runs. Reply with <code>AUTOCOMPLETE_SEARCH_RESULTS</code> to replace or annotate the results.
      <br />Context object:
      <pre>"search_term": str
"source": "care_team"
"results": list[dict]
"user":
    "staff": str</pre></td>
    </tr>
    <tr>
      <td>PATIENT_METADATA__GET_ADDITIONAL_FIELDS</td>
      <td>Patient Profile is loading. See <a href="{% link _guides/profile-additional-fields.md %}" target="_blank">How to add patient profile additional fields</a> for examples of how to use this event.
      <br />Context object:
      <pre>"patient":
    "id": str
"user":
    "id": str
    "type": <a href='/sdk/data-staff/'>Staff</a> | <a href='/sdk/data-patient/'>Patient</a></pre></td>
    </tr>
    <tr>
      <td>GET_HOMEPAGE_CONFIGURATION</td>
      <td>Homepage is loading. See <a href="{% link _guides/set-default-homepage.md %}" target="_blank">Set default homepage</a> for examples of how to use this event.</td>
    </tr>
    <tr>
      <td>COMMAND__FORM__GET_ADDITIONAL_FIELDS</td>
      <td>Command is originated. See <a href="{% link _sdk/effects/command_metadata_create_form.md %}" target="_blank">Command metadata Create Form</a> for how to use this event.
      <br />Target:
      <pre>"command_uuid": str</pre>
Context object:
      <pre>"schema_key": str
"purpose": "form" | "print"</pre></td>
    </tr>
  </tbody>
</table>

<!-- source: discussion #1156 -->
#### One-time backfill with `PLUGIN_UPDATED`

Event-driven plugins only react to changes that happen after they are installed, so existing records (for example, patients who already have a qualifying external identifier) will not trigger them. To apply an effect to existing records when a plugin is published, write a separate handler that responds to `PLUGIN_UPDATED`, queries for the records that need the effect, and returns the effects for any that do not already have it. For example, a backfill handler can find every patient with a matching external identifier and no existing <a href="/sdk/effect-banner-alerts/">Banner Alert</a>, and return an `AddBannerAlert` effect for each. Because the handler checks for the alert before creating it (keyed by the banner's `key`), it is idempotent — you can upload it once, remove it, or re-upload it later without creating duplicates.

### Search Result Data Structures

Many event payloads include search results. This section documents the common structures within them.

#### MedicationSearchResult

Medication search events (such as `MEDICATION_STATEMENT__MEDICATION__POST_SEARCH`, `PRESCRIBE__PRESCRIBE__POST_SEARCH`, etc.) return results that follow this structure:

```json
{
  "text": "acetaminophen 500 mg tablet",
  "disabled": false,
  "description": null,
  "annotations": null,
  "extra": {
    "coding": [
      {
        "code": 206813,
        "display": "acetaminophen 500 mg tablet",
        "system": "http://www.fdbhealth.com/"
      },
      {
        "code": "198440",
        "display": "acetaminophen 500 mg tablet",
        "system": "http://www.nlm.nih.gov/research/umls/rxnorm"
      }
    ],
    "clinical_quantities": [
      {
        "erx_quantity": "1.0000000",
        "representative_ndc": "57896021910",
        "clinical_quantity_description": "tablet",
        "erx_ncpdp_script_quantity_qualifier_code": "C48542",
        "erx_ncpdp_script_quantity_qualifier_description": "Tablet"
      }
    ]
  },
  "value": 206813
}
```

For detailed information about medication data structures, see [Medication](/sdk/data-medication/).

For examples of working with medication search results, see the [Customize Search Results](/guides/customize-search-results/) guide.

#### ConditionSearchResult

Condition/diagnosis search events (such as `DIAGNOSE__DIAGNOSE__POST_SEARCH`, `MEDICAL_HISTORY__PAST_MEDICAL_HISTORY__POST_SEARCH`, etc.) return results that follow this structure:

```json
{
  "text": "Broken internal left hip prosthesis, subsequent encounter",
  "disabled": false,
  "description": null,
  "annotations": ["T84.011D"],
  "extra": {
    "coding": [
      {
        "code": "T84011D",
        "display": "Broken internal left hip prosthesis, subsequent encounter",
        "system": "ICD-10"
      },
      {
        "code": 404684003,
        "display": "Broken internal left hip prosthesis, subsequent encounter",
        "system": "http://snomed.info/sct"
      }
    ]
  },
  "value": "T84011D"
}
```

The Assess command's condition search lists the patient's charted conditions before new ICD-10 codes. A plugin handling `ASSESS__CONDITION__PRE_SEARCH` or `ASSESS__CONDITION__POST_SEARCH` can receive both kinds of result:

- **Charted conditions** come first, active ones before the rest. A resolved condition is left out when an active condition has the same ICD-10 code. Picking it would make it a second active condition. An empty search term returns only charted conditions. A search term matches a charted condition when its ICD-10 code contains the term. It also matches when every word of the term appears in the condition's name, in any order. A charted condition's `value` is the condition's id rather than an ICD-10 code, and its `extra` has no `coding`. Its `annotations` hold the ICD-10 code followed by the condition's clinical status, such as `Active` or `Resolved`.
- **ICD-10 codes** from the terminology search follow, in the structure shown above. A code the patient already has charted is listed as the charted condition instead, so picking it doesn't record a duplicate.

```json
{
  "text": "Unilateral primary osteoarthritis, right knee",
  "annotations": ["M17.11", "Active"],
  "value": 4217
}
```

For detailed information about condition data structures, see [Condition](/sdk/data-condition/).

#### AllergySearchResult

Allergy search events (such as `ALLERGY__ALLERGY__POST_SEARCH`, `REMOVE_ALLERGY__ALLERGY__POST_SEARCH`, etc.) return results that follow this structure:

```json
{
  "text": "Penicillins (allergy group)",
  "disabled": false,
  "description": null,
  "annotations": null,
  "extra": {
    "coding": [
      {
        "code": 476,
        "display": "Penicillins",
        "system": "http://www.fdbhealth.com/"
      }
    ],
    "category_id": 1,
    "category": "allergy group"
  },
  "value": 476
}
```

For detailed information about allergy data structures, see [Allergy Intolerance](/sdk/data-allergy-intolerance/).
