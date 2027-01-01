---
title: "Effects"
---

Effects are instructions that plugins can return in order to perform an action
in the Canvas EMR. This makes it possible to define workflows that create
commands, show notifications, modify search results, etc.

Effects have a `type` and a `payload`. The `type` determines the action that
will be performed with the data provided in the `payload`.

## Using Effects

### Basic Usage

Effects are returned as a list from the `compute` method of a plugin that inherits from `BaseHandler`. For example:

```python
import json

from canvas_sdk.events import EventType
from canvas_sdk.effects import Effect, EffectType
from canvas_sdk.handlers.base import BaseHandler

class MyHandler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.MEDICATION_STATEMENT__MEDICATION__POST_SEARCH)

    def compute(self):
        results = self.context.get("results")

        post_processed_results = []
        ## custom results-modifying code here
        ...

        return [
            Effect(
                type=EffectType.AUTOCOMPLETE_SEARCH_RESULTS,
                payload=json.dumps(post_processed_results),
            )
        ]
```

In the above example, the `Effect` object is constructed manually, with the
`type` and `payload` set directly.

Some effects have helper classes that assist you by providing payload validation
and constructing the effect object for you. The example below shows the
[`PatientChartSummaryConfiguration`](/sdk/layout-effect/#patient-summary) class in use:

```python
from canvas_sdk.events import EventType
from canvas_sdk.handlers.base import BaseHandler
from canvas_sdk.effects.patient_chart_summary_configuration import PatientChartSummaryConfiguration


class CustomChartLayout(BaseHandler):
    """
    This event handler rearranges the patient summary section and hides those
    not used by the installation's organization.
    """

    # This event fires when a patient's chart summary section is loading.
    RESPONDS_TO = EventType.Name(EventType.PATIENT_CHART_SUMMARY__SECTION_CONFIGURATION)

    def compute(self):
        layout = PatientChartSummaryConfiguration(sections=[
          PatientChartSummaryConfiguration.Section.SOCIAL_DETERMINANTS,
          PatientChartSummaryConfiguration.Section.ALLERGIES,
          PatientChartSummaryConfiguration.Section.VITALS,
          PatientChartSummaryConfiguration.Section.MEDICATIONS,
          PatientChartSummaryConfiguration.Section.CONDITIONS,
          PatientChartSummaryConfiguration.Section.IMMUNIZATIONS,
        ])

        return [layout.apply()]
```

### Async Execution

By default, effects returned from a plugin's `compute` method are executed inline as part of the request that triggered them. Any `Effect` can be opted into asynchronous execution by chaining `.set_async()` on it, in which case the platform will run the effect as an asynchronous task instead of inline. This is useful for effects that should run on a delay, that are tolerant of retries, or that you don't want to block the originating request.

```python
from canvas_sdk.effects.claim import ClaimEffect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler


class MyHandler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.NOTE_STATE_CHANGE_EVENT_CREATED)

    def compute(self):
        claim_id = self.event.context["claim_id"]
        return [
            ClaimEffect(claim_id=claim_id)
            .add_comment("Reviewed by automation.")
            .set_async(delay_seconds=60, max_retries=3)
        ]
```

`set_async()` returns the same `Effect` so it can be chained directly off any effect-producing call (e.g. `ClaimEffect(...).add_comment(...)`, `Response(...).apply()`, or a manually-constructed `Effect(...)`).

#### Parameters

| Parameter       | Type  | Description                                                                                                                                                                                  | Required |
| --------------- | ----- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- |
| `delay_seconds` | `int` | Number of seconds to wait before running the effect. Must be non-negative. `0` schedules the effect to run asynchronously as soon as possible.                                              | No       |
| `max_retries`   | `int` | Maximum number of retry attempts on failure. Must be non-negative. When omitted, the platform default is applied. Pass `0` to explicitly disable retries.                                   | No       |

Both parameters are keyword-only. Calling `.set_async()` with neither argument is a no-op and returns the effect unchanged.

#### Implementation Details

- Negative values or non-integer values for `delay_seconds` or `max_retries` raise `TypeError` / `ValueError`.

### Disallowed Effect/Event Combinations

Canvas prevents certain combinations of events and effects to avoid infinite loops that could occur when an effect triggers the same event that generated it. The following combinations are specifically disallowed:

| Event Type | Disallowed Effect Types |
|------------|------------------------|
| `PATIENT_CHART__CONDITIONS` | `ADD_BANNER_ALERT`<br/>`ADD_OR_UPDATE_PROTOCOL_CARD` |
| `PATIENT_CHART_SUMMARY__SECTION_CONFIGURATION` | `ADD_BANNER_ALERT`<br/>`ADD_OR_UPDATE_PROTOCOL_CARD` |
| `PATIENT_PORTAL__GET_LOGIN_EMAIL` | `PATIENT_PORTAL__SEND_INVITE` |

For example, if you have a plugin that responds to `PATIENT_CHART__CONDITIONS` events, you cannot return `ADD_BANNER_ALERT` or `ADD_OR_UPDATE_PROTOCOL_CARD` effects from that plugin, as this could create an infinite loop where the effect triggers another conditions event.

## Effect Classes

<div class="sdk-card-list">
{% for item in site.menus.effects_module %}
    <a href="{{ item.url }}">
        <div class="sdk-card">
            <span class="cardHeading">{{ item.title }}</span>
            <p>{{ item.description }}</p>
        </div>
    </a>

{% endfor %}
<a href="/sdk/commands/">

<div class="sdk-card">
<span class="cardHeading">Commands</span>
<p>The building blocks of many end-user workflows in Canvas, including nearly all clinical workflows for documentation.</p>
</div>
</a>

</div>

## Effect Types

The following effects are available to be applied in Canvas.

### Banner Alerts & Protocol Cards

| Effect | Description |
|---|---|
| ADD_BANNER_ALERT | Can be used to [add a banner alert](/sdk/effect-banner-alerts/#adding-a-banner-alert) to a patient's chart. |
| REMOVE_BANNER_ALERT | Can be used to [remove a banner alert](/sdk/effect-banner-alerts/#removing-a-banner-alert) from a patient's chart. |
| ADD_OR_UPDATE_PROTOCOL_CARD | Can be used to generate a ProtocolCard in the Canvas UI. Use the [ProtocolCard](/sdk/effect-protocol-cards/) class in the effects module. |

### Layout & Navigation

| Effect                                      | Description |
|---------------------------------------------|---|
| SHOW_PATIENT_CHART_SUMMARY_SECTIONS         | Can be used to reorder or hide the summary sections in a patient chart. Check out [this effect class](/sdk/layout-effect/#patient-summary). |
| PATIENT_CHART_SUMMARY__CUSTOM_SECTION       | Can be used to serve content for a custom patient chart summary section. Check out [Patient Chart Summary Custom Section](/sdk/patient-chart-summary-custom-section-effect/). |
| SHOW_PATIENT_PROFILE_SECTIONS               | Can be used to reorder or hide sections in the patient profile. Check out [Layout Effects](/sdk/layout-effect/#patient-profile). |
| SHOW_PANEL_SECTIONS                         | Can be used to reorder or hide sections in the side panel. Check out [Layout Effects](/sdk/layout-effect/#panel-configuration). |
| SHOW_PATIENT_NOTE_HEADER_DROPDOWN_SECTIONS  | Can be used to hide items in the note header triple dot button dropdown. Check out [this effect class](/sdk/layout-effect/#patient-note-header-dropdown-configuration).                                    |
| SHOW_PROVIDER_MENU_ITEMS                    | Can be used to hide items in the provider (hamburger) menu. Check out [Layout Effects](/sdk/layout-effect/#provider-menu-configuration). |
| PATIENT_CHART__GROUP_ITEMS                  | Can be used to group items within a specific patient chart section. Check out [Patient Chart Group](/sdk/patient-chart-group-effect/). |
| PATIENT_TIMELINE__CONFIGURATION             | Can be used to configure the patient timeline display. Check out [Patient Timeline](/sdk/effect-patient-timeline/). |
| HOMEPAGE_CONFIGURATION                      | Can be used to configure the homepage layout. Check out [Default Homepage](/sdk/default-homepage-effect/). |
| SHOW_ACTION_BUTTON                          | Can be used to show an action button. Check out [Action Buttons](/sdk/handlers-action-buttons/) and [LaunchModalEffects](/sdk/layout-effect/#modals). |
| RELOAD_ACTION_BUTTONS                       | Can be used to refresh a note's or patient's action buttons so they re-evaluate against the latest data. Check out [Reload Action Buttons](/sdk/effect-reload-action-buttons/). |
| SHOW_APPLICATION                            | Can be used to show a custom application. Check out [Applications](/sdk/handlers-applications/)  and [LaunchModalEffects](/sdk/layout-effect/#modals). |
| SET_APPLICATION_NOTIFICATION_BADGE          | Can be used to display or update a notification badge count on an application icon. Check out [Application Notification Badge](/sdk/effect-application-notification-badge/). |
| REDIRECT_CONTEXT                            | Returned from a [`SSO__GET_POST_LOGIN_REDIRECT`](/sdk/events/) handler to override the URL the user lands on after SAML SSO login. See [SSO Capabilities](/sdk/sso/#redirect_context). |
| REDIRECT                                    | Navigate the browser to an allowlisted external URL, internal Canvas page, or application from any handler (e.g. after a note is signed). Check out [Redirect](/sdk/effect-redirect/). |
| PHONE_DIAL__CONFIGURATION                   | Make the phone numbers in a patient chart clickable so a plugin can dial them or handle the click. Check out [Phone Dial Configuration](/sdk/effect-phone-dial-configuration/). |
| PATIENT_CHART__CONFIGURE_COMMAND_BUTTONS   | Can be used to hide or disable command buttons in specific patient chart locations. Check out [Configure Command Buttons](/sdk/effect-configure-command-buttons/).            |

### Search Results

| Effect | Description |
|---|---|
| AUTOCOMPLETE_SEARCH_RESULTS | Can be used to modify search results by re-ordering or adding text annotations to individual result records. To see how you can put this to use, check out [this guide](/guides/customize-search-results/). |
| PATIENT_PROFILE__ADD_PHARMACY__POST_SEARCH_RESULTS | Can be used to modify pharmacy results when adding pharmacies in the patient profile. |


### Annotations

Check out [this guide](/guides/improve-hcc-coding-accuracy/#adding-annotations-to-conditions-and-detected-issues) for examples of using annotation effects.

| Effect | Description |
|---|---|
| ANNOTATE_CLAIM_CONDITION_RESULTS | Add annotations to conditions appearing in a claim's detail view. |
| ANNOTATE_PATIENT_CHART_CONDITION_RESULTS | Add an annotation to a condition within the patient summary. |
| ANNOTATE_PATIENT_CHART_DETECTED_ISSUE_RESULTS | Add an annotation to a detected issue within the patient summary. |


### Billing Line Items

Check out the [Billing Line Items](/sdk/effect-billing-line-items/) effect class documentation.

| Effect | Description |
|---|---|
| ADD_BILLING_LINE_ITEM | Generate a Billing Line Item in a note footer. |
| UPDATE_BILLING_LINE_ITEM | Update an existing Billing Line Item in a note footer. |
| REMOVE_BILLING_LINE_ITEM | Remove a Billing Line Item from a note footer. |


### Tasks

Check out the [Task Effects](/sdk/effect-tasks/) and [Task Metadata](/sdk/effect-task-metadata/) documentation.

| Effect | Description |
|---|---|
| CREATE_TASK | Create a task from a plugin. |
| UPDATE_TASK | Update an existing task. |
| CREATE_TASK_COMMENT | Add a comment to an existing task. |
| UPSERT_TASK_METADATA | Add or update metadata on a task. |


### Command Metadata & Validation

| Effect                                  | Description                                                                                                                                                                 |
|-----------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| UPSERT_COMMAND_METADATA                 | Add or update metadata on a command. Check out [Command Metadata](/sdk/effect-command-metadata/).                                                                           |
| SET_COMMAND_CUSTOM_HTML                 | Set or clear custom HTML content on a staged command. Check out [set_custom_html](/sdk/commands/#set_custom_html).                                                          |
| COMMAND_AVAILABLE_ACTIONS_RESULTS       | Sort or filter command available actions. Check out [Command Actions](/sdk/commands/#command-actions).                                                                      |
| COMMAND_VALIDATION_ERRORS               | Return validation errors for commands. Check out [Command Validation](/sdk/effect-command-validation/).                                                                     |
| EVENT_VALIDATION_ERROR                  | Return validation errors for events. Check out [Event Validation Error](/sdk/effect-event-validation-error/).                                                               |
| BATCH_ORIGINATE_COMMANDS                | Originate multiple commands in a note at once. Check out [Batch Originate](/sdk/effect-batch-originate/).                                                                   |
| COMMAND__FORM__CREATE_ADDITIONAL_FIELDS | Returns additional fields to be displayed on a command and stored as command metadata. Check out [Command Metadata Create Form](/sdk/command-metadata-create-form-effect/). |


### Notes

Check out the [Note Effects](/sdk/effect-notes/) documentation.

| Effect                    | Description                                                                                                                                                                                           |
|---------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| CREATE_NOTE               | Create a note.                                                                                                                                                                                        |
| UPDATE_NOTE               | Update a note.                                                                                                                                                                                        |
| LOCK_NOTE                 | Lock a note.                                                                                                                                                                                          |
| UNLOCK_NOTE               | Unlock a note.                                                                                                                                                                                        |
| SIGN_NOTE                 | Sign a note.                                                                                                                                                                                          |
| CHECK_IN_NOTE             | Check in a note.                                                                                                                                                                                      |
| NO_SHOW_NOTE              | Mark a note as no-show.                                                                                                                                                                               |
| DELETE_NOTE               | Delete a note.                                                                                                                                                                                        |
| UNDELETE_NOTE             | Restore a deleted note.                                                                                                                                                                               |
| DISCHARGE_NOTE            | Lock and discharge an inpatient note.                                                                                                                                                                 |
| FAX_NOTE                  | Fax a note to an external recipient.                                                                                                                                                                  |
| PUSH_NOTE_CHARGES         | Push note charges for billing.                                                                                                                                                                        |
| UPSERT_NOTE_METADATA      | Add or update metadata on a note.                                                                                                                                                                     |
| GENERATE_FULL_CHART_PDF   | Generate a full chart PDF for a patient.                                                                                                                                                              |
| NOTE_RESTRICTIONS         | Communicate whether a note is restricted for the requesting user, whether its content should be blurred, or what banner message to display. See [Note Restrictions](/sdk/effect-note-restrictions/). |
| NOTE_RESTRICTIONS_UPDATED | Signal that note restrictions have changed, triggering an immediate real-time permission refetch on all users currently viewing that note. See [Note Restrictions](/sdk/effect-note-restrictions/). |
| NOTE_FOOTER__CONFIGURATION | Configure a note's footer — for example, hide Canvas's default state-transition buttons so a plugin can supply its own. See [Note Footer Configuration](/sdk/effect-note-footer-configuration/). |
| NOTE__CUSTOM_CONTENT | Render a custom content block inside a note, above the note body or within a note section. Available on instances in the [revamped note beta program](/product-updates/note-revamp/). See [Note Custom Content](/sdk/effect-note-custom-content/). |


### Faxes

Check out the [Fax Effects](/sdk/effect-fax/) documentation.

| Effect | Description |
|---|---|
| FAX_NOTE | Fax a note to an external recipient. |
| FAX_REFERRAL | Fax a referral and its attachments. |
| FAX_IMAGING_ORDER | Fax an imaging order. |
| FAX_LAB_ORDER | Fax a lab order's requisition form. |
| FAX_LETTER | Fax a letter and its attachments. |


### Appointments

Check out the [Appointment Effects](/sdk/effect-notes/#appointment-effect), [Appointment Labels](/sdk/effect-appointment-labels/), and [Appointment Metadata](/sdk/effect-appointment-metadata/) documentation.

| Effect | Description |
|---|---|
| CREATE_APPOINTMENT | Create an appointment. |
| UPDATE_APPOINTMENT | Update an appointment. |
| RESCHEDULE_APPOINTMENT | Reschedule an appointment. |
| CANCEL_APPOINTMENT | Cancel an appointment. |
| REVERT_APPOINTMENT | Revert a cancelled, converted, or no-showed appointment back to the booked state. |
| ADD_APPOINTMENT_LABEL | Add one or more labels to an appointment (max 3 total). |
| REMOVE_APPOINTMENT_LABEL | Remove one or more labels from an appointment. |
| UPSERT_APPOINTMENT_METADATA | Add or update metadata on an appointment. |


### Appointment Scheduling Form

Check out the [Appointment Metadata Create Form](/sdk/appointment-metadata-create-form-effect/) documentation.

| Effect | Description |
|---|---|
| APPOINTMENT__FORM__PROVIDERS__PRE_SEARCH_RESULTS | Modify the list of providers before a search. |
| APPOINTMENT__FORM__LOCATIONS__PRE_SEARCH_RESULTS | Modify the list of locations before a search. |
| APPOINTMENT__FORM__VISIT_TYPES__PRE_SEARCH_RESULTS | Modify the list of visit types before a search. |
| APPOINTMENT__FORM__DURATIONS__PRE_SEARCH_RESULTS | Modify the list of durations before a search. |
| APPOINTMENT__FORM__REASON_FOR_VISIT__PRE_SEARCH_RESULTS | Modify the reason for visit field before a search. |
| APPOINTMENT__FORM__PROVIDERS__POST_SEARCH_RESULTS | Modify the list of providers after a search. |
| APPOINTMENT__FORM__LOCATIONS__POST_SEARCH_RESULTS | Modify the list of locations after a search. |
| APPOINTMENT__FORM__VISIT_TYPES__POST_SEARCH_RESULTS | Modify the list of visit types after a search. |
| APPOINTMENT__FORM__DURATIONS__POST_SEARCH_RESULTS | Modify the list of durations after a search. |
| APPOINTMENT__FORM__REASON_FOR_VISIT__POST_SEARCH_RESULTS | Modify the reason for visit field after a search. |
| APPOINTMENT__FORM__CREATE_ADDITIONAL_FIELDS | Show additional fields on the appointment scheduling form. |
| APPOINTMENT__SLOTS__POST_SEARCH_RESULTS | Modify slot availability when scheduling an appointment. |


### Schedule Events

Check out the [Schedule Event Effects](/sdk/effect-notes/#scheduleevent-effect) documentation.

| Effect | Description |
|---|---|
| CREATE_SCHEDULE_EVENT | Create a schedule event. |
| UPDATE_SCHEDULE_EVENT | Update a schedule event. |
| DELETE_SCHEDULE_EVENT | Delete a schedule event. |
| RESCHEDULE_SCHEDULE_EVENT | Reschedule a schedule event. |


### Calendar

Check out the [Create Calendar](/sdk/calendar-create-effect/) and [Manage Calendar Events](/sdk/calendar-event-management-effects/) documentation.

| Effect | Description |
|---|---|
| CALENDAR__CREATE | Create a calendar. |
| CALENDAR__EVENT__CREATE | Create a calendar event. |
| CALENDAR__EVENT__UPDATE | Update a calendar event. |
| CALENDAR__EVENT__DELETE | Delete a calendar event. |


### Patients

Check out the [Patient Effects](/sdk/effect-patient/), [Patient Metadata](/sdk/effect-patient-metadata/), [Patient External ID](/sdk/effect-create-patient-external-identifier/), [Patient Facility Address](/sdk/effect-patient-facility-address/), [Patient Identification Card](/sdk/effect-patient-identification-card/), and [Record Patient Consent](/sdk/effect-record-patient-consent/) documentation.

| Effect | Description |
|---|---|
| CREATE_PATIENT | Create a patient. |
| UPDATE_PATIENT | Update a patient. |
| UPDATE_USER | Update a user. |
| PATIENT_METADATA__CREATE_ADDITIONAL_FIELDS | Show additional fields on the patient profile section. |
| UPSERT_PATIENT_METADATA | Add or update metadata on a patient. |
| CREATE_PATIENT_EXTERNAL_IDENTIFIER | Create an external identifier for a patient. |
| CREATE_PATIENT_PREFERRED_PHARMACIES | Set preferred pharmacies for a patient. |
| CREATE_PATIENT_FACILITY_ADDRESS | Create a facility address for a patient. |
| UPDATE_PATIENT_FACILITY_ADDRESS | Update a facility address for a patient. |
| DELETE_PATIENT_FACILITY_ADDRESS | Delete a facility address for a patient. |
| RECORD_PATIENT_CONSENT | Record a patient's decision on a consent and file the signed document. |
| CREATE_PATIENT_IDENTIFICATION_CARD | Add an identification card image for a patient. |
| UPDATE_PATIENT_IDENTIFICATION_CARD | Change a patient's identification card. |
| DELETE_PATIENT_IDENTIFICATION_CARD | Delete a patient's identification card. |

### Coverage

Check out the [Coverage Effect](/sdk/effect-coverage/) documentation.

| Effect | Description |
|---|---|
| CREATE_COVERAGE | Create an insurance coverage for a patient, with optional card images. |
| UPDATE_COVERAGE | Change an existing coverage. |
| EXPIRE_COVERAGE | End a coverage on a given date. |
| REMOVE_COVERAGE | Move a coverage to the removed stack. |
| REMOVE_COVERAGE_PHOTO | Remove the front or back card image from a coverage. |
| REORDER_COVERAGE | Change the rank and stack of a patient's coverages. |

### Care Team

Check out the [Care Team](/sdk/effect-care-team/) documentation.

| Effect | Description |
|---|---|
| CARE_TEAM__ADD_MEMBER | Add a staff member to a patient's care team under a role, optionally as the lead. |
| CARE_TEAM__DEACTIVATE_MEMBER | Deactivate a staff member's membership on a patient's care team. |


### Patient Groups

Check out the [Patient Group](/sdk/effect-patient-group/) documentation.

| Effect | Description |
|---|---|
| PATIENT_GROUP__ADD_MEMBER | Add a member to a patient group. |
| PATIENT_GROUP__DEACTIVATE_MEMBER | Deactivate a member from a patient group. |


### Staff

| Effect | Description |
|---|---|
| [UPSERT_STAFF_METADATA](/sdk/effect-staff-metadata/) | Insert or update a key/value metadata entry on a staff member. |
| [DELETE_STAFF_METADATA](/sdk/effect-staff-metadata/) | Remove a key/value metadata entry from a staff member. |
| [CREATE_STAFF_EXTERNAL_IDENTIFIER](/sdk/effect-staff-external-identifier/) | Create a new external identifier on a staff member. |
| [UPDATE_STAFF_EXTERNAL_IDENTIFIER](/sdk/effect-staff-external-identifier/) | Update fields on an existing external identifier. |
| [DELETE_STAFF_EXTERNAL_IDENTIFIER](/sdk/effect-staff-external-identifier/) | Delete an external identifier from a staff member. |


### Messages

Check out the [Message Effects](/sdk/effect-messages/) documentation.

| Effect | Description |
|---|---|
| CREATE_MESSAGE | Create a message. |
| SEND_MESSAGE | Send a message. |
| CREATE_AND_SEND_MESSAGE | Create and send a message in one step. |
| EDIT_MESSAGE | Edit a message. |
| [ASSIGN_MESSAGE_TEAM](/sdk/effect-messages/#assigning-a-message-to-a-team) | Assign a message to a team, change its team, or unassign it. |


### Patient Messages

Check out the [Send Patient Messages](/sdk/effect-patient-messages/) documentation.

| Effect | Description |
|---|---|
| [SEND_PATIENT_TEXT](/sdk/effect-patient-messages/#sendpatienttext) | Text a patient through Canvas. |
| [SEND_PATIENT_EMAIL](/sdk/effect-patient-messages/#sendpatientemail) | Email a patient through Canvas. |
| [SEND_PATIENT_NOTIFICATION](/sdk/effect-patient-messages/#sendpatientnotification) | Text, email, or both, on each channel the patient can receive. |


### Observations

Check out the [Observation Effects](/sdk/effect-observation/) documentation.

| Effect | Description |
|---|---|
| CREATE_OBSERVATION | Create an observation. |
| UPDATE_OBSERVATION | Update an observation. |
| ENTER_IN_ERROR_OBSERVATION | Mark an observation as entered in error. |


### Lab Reports

Check out the [Lab Report Effects](/sdk/effect-lab-report/) documentation.

| Effect | Description |
|---|---|
| CREATE_LAB_REPORT | Create a lab report decoupled from its results (no order, PDF, or values required). |
| UPDATE_LAB_REPORT | Update lab report metadata, such as its name or effective date. |
| ENTER_IN_ERROR_LAB_REPORT | Mark a lab report as entered in error. |
| ATTACH_LAB_REPORT_RESULTS | Attach lab tests and values to an existing report (additive). |


### Questionnaire

Check out the [Questionnaire Effects](/sdk/effect-questionnaires/) documentation.

| Effect | Description |
|---|---|
| CREATE_QUESTIONNAIRE | Create a questionnaire at runtime from a plugin. |
| CREATE_QUESTIONNAIRE_RESULT | Create a questionnaire result. |


### Compound Medications

Check out the [Compound Medication Effects](/sdk/effect-compound-medication/) documentation.

| Effect | Description |
|---|---|
| CREATE_COMPOUND_MEDICATION | Create a compound medication. |
| UPDATE_COMPOUND_MEDICATION | Update a compound medication. |


### Service Providers

Check out the [Service Provider Effects](/sdk/effect-service-provider/) documentation.

| Effect | Description |
|---|---|
| CREATE_SERVICE_PROVIDER | Create a service provider, or update a matching one. |
| UPDATE_SERVICE_PROVIDER | Update a service provider. |
| DEACTIVATE_SERVICE_PROVIDER | Deactivate a service provider without deleting it. |


### External Events

Check out the [External Event Effects](/sdk/effect-external-event/) documentation.

| Effect | Description |
|---|---|
| CREATE_EXTERNAL_EVENT | Create an external event. |
| UPDATE_EXTERNAL_EVENT | Update an external event. |


### CCDA

Check out the [C-CDA Export](/sdk/effect-create-ccda-export/) documentation.

| Effect | Description |
|---|---|
| CREATE_CCDA | Create a CCDA document. |


### Claims

Check out the [Claims Effects](/sdk/effect-claims/) documentation.

| Effect | Description |
|---|---|
| POST_CLAIM_PAYMENT | Post a payment to a claim. |
| MOVE_CLAIM_TO_QUEUE | Move a claim to a different queue. |
| ADD_CLAIM_LABEL | Add a label to a claim. |
| REMOVE_CLAIM_LABEL | Remove a label from a claim. |
| ADD_CLAIM_COMMENT | Add a comment to a claim. |
| ADD_CLAIM_BANNER_ALERT | Add a banner alert to a claim. |
| REMOVE_CLAIM_BANNER_ALERT | Remove a banner alert from a claim. |
| UPDATE_CLAIM_PROVIDER | Update the provider on a claim. |
| UPDATE_CLAIM_ASSIGNEE | Assign a claim to a staff member or team, or clear the assignment. |
| UPSERT_CLAIM_METADATA | Add or update metadata on a claim. |
| UPDATE_CLAIM_LINE_ITEM | Update a line item on a claim. |


### Patient Portal

Check out the [Patient Portal](/sdk/patient-portal/) documentation.

| Effect | Description |
|---|---|
| PORTAL_WIDGET | Add widgets to the patient portal landing page. |
| SHOW_PATIENT_PORTAL_MENU_ITEMS | Configure menu items in the patient portal. Check out [Patient Portal](/sdk/patient-portal/#configure-portal-menu-items). |
| PATIENT_PORTAL__APPLICATION_CONFIGURATION | Configure the patient portal application. |
| PATIENT_PORTAL__THEME_CONFIGURATION | Set the patient portal's colors, font, corner radius, and custom CSS. Check out [Patient Portal](/sdk/patient-portal/#theme-the-patient-portal). |
| PATIENT_PORTAL__FORM_RESULT | Return form results in the patient portal. |
| PATIENT_PORTAL__APPOINTMENT_SHOW_MEETING_LINK | Show the 'join' button on the telehealth appointment card. |
| PATIENT_PORTAL__APPOINTMENT_IS_CANCELABLE | Show the 'cancel' button on the appointment card. |
| PATIENT_PORTAL__APPOINTMENT_IS_RESCHEDULABLE | Show the 'reschedule' button on the appointment card. |
| PATIENT_PORTAL__SEND_INVITE | Trigger a portal invitation for a user. |
| PATIENT_PORTAL__LOGIN_EMAIL_CONTENT | Replace the subject and body of the portal login email. Check out [Customize the Login Email](/sdk/patient-portal/#customize-the-login-email). |
| PATIENT_PORTAL__SEND_CONTACT_VERIFICATION | Send an email or SMS verification to a patient contact point. Works for any patient contact point, not just the portal. Check out [Send Contact Verification](/sdk/effect-send-contact-verification/). |
| PATIENT_PORTAL__APPOINTMENTS__SLOTS__POST_SEARCH_RESULTS | Modify slot availability in the patient portal appointment scheduler. |
| PATIENT_PORTAL__APPOINTMENTS__FORM_APPOINTMENT_TYPES__PRE_SEARCH_RESULTS | Modify appointment types in the patient portal before a search. |
| PATIENT_PORTAL__APPOINTMENTS__FORM_APPOINTMENT_TYPES__POST_SEARCH_RESULTS | Modify appointment types in the patient portal after a search. |
| PATIENT_PORTAL__APPOINTMENTS__FORM_LOCATIONS__PRE_SEARCH_RESULTS | Modify locations in the patient portal before a search. |
| PATIENT_PORTAL__APPOINTMENTS__FORM_LOCATIONS__POST_SEARCH_RESULTS | Modify locations in the patient portal after a search. |
| PATIENT_PORTAL__APPOINTMENTS__FORM_PROVIDERS__PRE_SEARCH_RESULTS | Modify providers in the patient portal before a search. |
| PATIENT_PORTAL__APPOINTMENTS__FORM_PROVIDERS__POST_SEARCH_RESULTS | Modify providers in the patient portal after a search. |


### Simple API

Check out the [HTTP](/sdk/handlers-simple-api-http/) and [WebSocket](/sdk/handlers-simple-api-websocket/) SimpleAPI documentation.

| Effect | Description |
|---|---|
| SIMPLE_API_RESPONSE | Return a response from a SimpleAPI HTTP endpoint. |
| SIMPLE_API_WEBSOCKET_BROADCAST | Broadcast a message to WebSocket connections. |


### HTTP Requests

Check out the [HTTP Request](/sdk/effect-http-request/) documentation.

| Effect | Description |
|---|---|
| HTTP_REQUEST | Have the platform issue an HTTP request on behalf of a plugin. Most useful when chained with [`.set_async(...)`](/sdk/effect-http-request/#async-execution) so the platform's async runner handles delay, retries, and retry-on-status-code behavior. |


### Agents

Check out the [Agent Development Kit](/sdk/agents/) documentation.

| Effect | Description |
|---|---|
| RUN_AGENT | Start an agent run. Use the `RunAgentEffect` class in `canvas_sdk.effects.agent`. The platform runs the agent in a background worker and applies the effects the agent returns. |
| DECIDE_AGENT_PROPOSAL | Approve or deny a change an agent proposed, from a request the user the agent acted for made. Use the `DecideAgentProposal` class in `canvas_sdk.effects.agent`. See [Approve before write](/sdk/agents-lifecycle/#approve-before-write). |


### Plugin Usage

Check out the [Record Usage](/sdk/effect-record-usage/) effect class documentation.

| Effect | Description |
|---|---|
| RECORD_USAGE | Record units of a plugin's work that its manifest `catalog.pricing` prices, such as one visit. |


### Revenue / Payment Processor

| Effect | Description |
|---|---|
| REVENUE__CARD_PAYMENT__REFUND | Refund a card payment, or its part on one claim, to the card it was charged on. Check out [Refund Card Payment](/sdk/effect-refund-card-payment/). |
| REVENUE__STORED_CARD__CHARGE | Charge a patient's stored payment card on file. Check out [Charge Stored Card](/sdk/effect-charge-stored-card/). |
| REVENUE__RECEIPT__SHARE_TO_PORTAL | Send a payment receipt to the patient's portal Messaging thread. Check out [Share Receipt to Portal](/sdk/effect-share-receipt-to-portal/). |
| REVENUE__PAYMENT_PROCESSOR__METADATA | Advertises a custom payment processor to Canvas. Use the [PaymentProcessorMetadata](/sdk/payment-processor-effect/#paymentprocessormetadata) class in the effects module. |
| REVENUE__PAYMENT_PROCESSOR__FORM | Returns the HTML form used to collect and tokenize card details. Use the [PaymentProcessorForm](/sdk/payment-processor-effect/#paymentprocessorform) class in the effects module. |
| REVENUE__PAYMENT_PROCESSOR__CREDIT_CARD_TRANSACTION | Returns the result of charging a card. Use the [CardTransaction](/sdk/payment-processor-effect/#cardtransaction) class in the effects module. |
| REVENUE__PAYMENT_PROCESSOR__PAYMENT_METHOD | Returns a patient's saved payment method. Use the [PaymentMethod](/sdk/payment-processor-effect/#paymentmethod) class in the effects module. |
| REVENUE__PAYMENT_PROCESSOR__PAYMENT_METHOD__ADD_RESPONSE | Returns the result of adding a payment method. Use the [AddPaymentMethodResponse](/sdk/payment-processor-effect/#addpaymentmethodresponse) class in the effects module. |
| REVENUE__PAYMENT_PROCESSOR__PAYMENT_METHOD__REMOVE_RESPONSE | Returns the result of removing a payment method. Use the [RemovePaymentMethodResponse](/sdk/payment-processor-effect/#removepaymentmethodresponse) class in the effects module. |


### Surescripts

Check out the [Surescripts Effects](/sdk/effect-surescripts/) documentation.

| Effect | Description |
|---|---|
| SEND_SURESCRIPTS_ELIGIBILITY_REQUEST | Can be used to send a Surescripts eligibility request. See [Eligibility](/sdk/effect-surescripts/#eligibility). |
| SEND_SURESCRIPTS_BENEFITS_REQUEST | Can be used to send a Surescripts benefits request. See [Benefits](/sdk/effect-surescripts/#benefits). |
| SEND_SURESCRIPTS_MEDICATION_HISTORY_REQUEST | Can be used to send a Surescripts medication history request. See [Medication History](/sdk/effect-surescripts/#medication-history). |


### Refill Requests

Check out the [Refill Request Effect](/sdk/effect-update-refill-request/) documentation.

| Effect | Description |
|---|---|
| UPDATE_REFILL_REQUEST | Assign a [pending refill request](/sdk/data-refill-request/#pending-requests) to a staff member who can e-prescribe, or ignore it the same as the refill panel's **Ignore** button (`UpdateRefillRequest` class). |


### Data Integration

Check out the [Data Integration Effects](/sdk/effect-data-integration/) documentation.

| Effect                       | Description                                                                                                 |
|------------------------------|-------------------------------------------------------------------------------------------------------------|
| ASSIGN_DOCUMENT_REVIEWER     | Assign a staff member or team as reviewer to a document in the Data Integration queue.                      |
| CATEGORIZE_DOCUMENT          | Categorize a document in the Data Integration queue into a specific document type.                          |
| JUNK_DOCUMENT                | Mark a document in the Data Integration queue as junk (spam).                                               |
| LINK_DOCUMENT_TO_PATIENT     | Link a document in the Data Integration queue to a patient by patient id.                                  |
| REMOVE_DOCUMENT_FROM_PATIENT | Remove or unlink a document from a patient in the Data Integration queue.                                   |
| UPDATE_DOCUMENT_FIELDS       | Prefill template field values on a document in the Data Integration queue (`PrefillDocumentFields` class).  |


### Commands

Check out the [Commands documentation](/sdk/commands/) for full details.

Command effects follow a consistent naming pattern: `{ACTION}_{COMMAND_TYPE}_COMMAND`. The available actions are:

| Action | Description |
|---|---|
| ORIGINATE | Create and open a new command in a note. Supports an optional `commit` flag to also commit the command in the same operation if the command is commit-able via SDK. |
| EDIT | Modify field values on an existing command. |
| DELETE | Remove an uncommitted command from a note. |
| COMMIT | Finalize and save a command. |
| ENTER_IN_ERROR | Mark a committed command as entered in error. |
| SEND | Transmit a committed command to an external system (prescribe, refill, adjust prescription, lab orders only). |
| REVIEW | Place a command into review status (prescribe, refill, adjust prescription only). |
| DELEGATE | Delegate the order to someone else to complete (imaging order, refer only). |
| SIGN | Sign the order (imaging order, order DME, refer only). |

The following command types support `ORIGINATE`, `EDIT`, `DELETE`, `COMMIT`, and `ENTER_IN_ERROR` actions unless noted otherwise:

| Command Type | Effect Prefix | Notes |
|---|---|---|
| Add Condition | `*_ADD_CONDITION_COMMAND` | |
| Adjust Prescription | `*_ADJUST_PRESCRIPTION_COMMAND` | No COMMIT. Supports SEND and REVIEW |
| Allergy | `*_ALLERGY_COMMAND` | |
| Approve Refill | `*_APPROVE_REFILL_COMMAND` | ORIGINATE, EDIT, DELETE only |
| Assess | `*_ASSESS_COMMAND` | |
| Change Medication | `*_CHANGE_MEDICATION_COMMAND` | |
| Chart Section Review | `*_CHART_SECTION_REVIEW_COMMAND` | ORIGINATE only |
| Close Goal | `*_CLOSE_GOAL_COMMAND` | |
| Custom Command | `*_CUSTOM_COMMAND_COMMAND` | ORIGINATE, ENTER_IN_ERROR |
| Deny Refill | `*_DENY_REFILL_COMMAND` | ORIGINATE, EDIT, DELETE only |
| Diagnose | `*_DIAGNOSE_COMMAND` | |
| Exam | `*_EXAM_COMMAND` | |
| Family History | `*_FAMILY_HISTORY_COMMAND` | |
| Follow Up | `*_FOLLOW_UP_COMMAND` | |
| Goal | `*_GOAL_COMMAND` | |
| HPI | `*_HPI_COMMAND` | |
| Imaging Order | `*_IMAGING_ORDER_COMMAND` | No COMMIT or SEND. Supports DELEGATE and SIGN |
| Imaging Review | `*_IMAGING_REVIEW_COMMAND` | |
| Immunization Statement | `*_IMMUNIZATION_STATEMENT_COMMAND` | |
| Immunize | `*_IMMUNIZE_COMMAND` | |
| Instruct | `*_INSTRUCT_COMMAND` | |
| Lab Order | `*_LAB_ORDER_COMMAND` | Also supports SEND |
| Lab Review | `*_LAB_REVIEW_COMMAND` | |
| Medical History | `*_MEDICAL_HISTORY_COMMAND` | |
| Medication Statement | `*_MEDICATION_STATEMENT_COMMAND` | |
| Order DME | `*_ORDER_DME_COMMAND` | Also supports SIGN |
| Perform | `*_PERFORM_COMMAND` | |
| Plan | `*_PLAN_COMMAND` | |
| POC Lab Test | `*_POC_LAB_TEST_COMMAND` | |
| Prescribe | `*_PRESCRIBE_COMMAND` | No COMMIT. Supports SEND and REVIEW |
| Questionnaire | `*_QUESTIONNAIRE_COMMAND` | |
| Reason For Visit | `*_REASON_FOR_VISIT_COMMAND` | ORIGINATE, EDIT, DELETE only |
| Refer | `*_REFER_COMMAND` | No COMMIT. Supports DELEGATE and SIGN |
| Reference | `*_REFERENCE_COMMAND` | EDIT does not refresh the rendered table |
| Referral Review | `*_REFERRAL_REVIEW_COMMAND` | |
| Refill | `*_REFILL_COMMAND` | No COMMIT. Supports SEND and REVIEW |
| Remove Allergy | `*_REMOVE_ALLERGY_COMMAND` | |
| Remove Past Medical History | `*_REMOVE_PAST_MEDICAL_HISTORY_COMMAND` | |
| Resolve Condition | `*_RESOLVE_CONDITION_COMMAND` | |
| Review of Systems | `*_ROS_COMMAND` | |
| Stop Medication | `*_STOP_MEDICATION_COMMAND` | |
| Structured Assessment | `*_STRUCTURED_ASSESSMENT_COMMAND` | |
| Surgical History | `*_SURGICAL_HISTORY_COMMAND` | |
| Task | `*_TASK_COMMAND` | |
| Uncategorized Document Review | `*_UNCATEGORIZED_DOCUMENT_REVIEW_COMMAND` | |
| Update Diagnosis | `*_UPDATE_DIAGNOSIS_COMMAND` | |
| Update Goal | `*_UPDATE_GOAL_COMMAND` | |
| Visual Exam Finding | `*_VISUAL_EXAM_FINDING_COMMAND` | |
| Vitals | `*_VITALS_COMMAND` | |


<br/>
<br/>
<br/>
