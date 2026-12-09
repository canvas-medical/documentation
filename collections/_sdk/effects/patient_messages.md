---
title: "Send Patient Messages"
slug: "effect-patient-messages"
excerpt: "Text or email a patient through Canvas's own text and email providers."
hidden: false
---

{% include alert.html type="warning" content="<b>This feature must be enabled by Canvas.</b> Texting and emailing are off by default. Canvas turns them on once your organization signs an <a href='#turning-on-texting-and-emailing'>agreement</a> covering messages sent through Canvas's Twilio and SendGrid accounts. To sign the agreement and turn on texting, emailing, or both for your instance, <a href='https://portal.usepylon.com/canvas-medical/forms/standard'>contact Canvas Support</a>. Until a channel is on, these effects send nothing on it." %}

The patient message effects send a text or an email to a patient from Canvas. They go through the same Twilio account and email provider that Canvas uses for its own patient messages, such as appointment reminders. Use them when a plugin needs to reach a patient and you don't want to manage your own text or email provider credentials.

You address the message to a patient, not to a phone number or email address. Canvas picks the recipient from the patient's [contact points](/sdk/data-patient/#patientcontactpoint).

There are three effects:

- `SendPatientText` sends a text.
- `SendPatientEmail` sends an email.
- `SendPatientNotification` sends on each channel you request, text, email, or both, that the patient can receive.

Build one of them and return its `apply()` from your handler, as the [example](#example) shows.

## Turning on texting and emailing

Texting and emailing are each off by default. Contact Canvas support to turn on either channel for your instance. Until a channel is on, Canvas accepts the effect but sends nothing on that channel.

Canvas turns a channel on once your organization signs an agreement covering messages sent through Canvas's Twilio and SendGrid accounts. Its conditions include:

- **No protected health information (PHI).** A message can't include a patient's diagnosis, medications, lab results, or treatment plan, or name the patient together with any health information. An appointment reminder with only the date, time, and clinic name is fine. Your plugin is responsible for keeping PHI out of the messages it sends.
- **Transactional messages only.** Send reminders, payment notices, and practice announcements, not marketing or bulk messages. Canvas may set sending limits for your instance.
- **Consent and anti-spam laws.** Messages follow laws such as CAN-SPAM and the TCPA, and recipients' opt-out requests, such as replying STOP, are honored.

To send messages that contain PHI, use text and email providers that sign a Business Associate Agreement (BAA) with your organization. Call them from your plugin with your own credentials.

## Who receives the message

Canvas sends to the patient's top-ranked contact point (the lowest `rank`) for the channel that meets all of these conditions:

- `has_consent` is true.
- `last_verified` is set.
- `state` is active.
- `opted_out` is false.

A phone contact point receives texts, and an email contact point receives emails. Texts come from the same number as Canvas's other automated patient texts. If a phone number can't take texts, such as an invalid number or a landline, Canvas texts the next phone contact point that qualifies.

To verify a contact point first, use [Send Contact Verification](/sdk/effect-send-contact-verification/).

## When Canvas sends

- Canvas sends after the effect's changes are saved. If applying the effects fails and nothing is saved, no message goes out.
- Canvas checks the patient and contact points again when it sends. A patient can reply STOP or withdraw consent after your handler built the effect. If the patient no longer has a contact point that qualifies on a channel, Canvas skips that channel.
- Each channel is sent on its own. A failure on one channel doesn't stop the other.
- If the text or email provider is temporarily unavailable, Canvas retries the send for about 30 minutes. It checks the patient's contact points again before each attempt.
- Canvas sends the same message from a plugin to the same patient on the same channel at most once an hour. It skips a repeat within that hour.

## Methods

### apply() → Effect

Returns the effect for your handler to return. `apply()` raises a Pydantic `ValidationError` when the effect doesn't meet the requirements in [What to send](#what-to-send). It's a subclass of `ValueError`, so catch it with `except ValueError`.

A successful `apply()` means Canvas accepted the message for sending, not that the patient received it. Canvas decides delivery when it sends, from these conditions at that time:

- Whether the channel is [turned on](#turning-on-texting-and-emailing) for the instance.
- The instance's text and email provider setup.
- The patient's [contact points](#who-receives-the-message).

Canvas doesn't report the result of the send back to your plugin. It retries temporary failures itself, as [When Canvas sends](#when-canvas-sends) describes, so [`.set_async(max_retries=...)`](/sdk/effects/#async-execution) doesn't change retries for these effects.

## SendPatientText

Texts the patient's top-ranked phone contact point that qualifies.

| Attribute    | Type  | Description | Required |
|--------------|-------|-------------|----------|
| `patient_id` | `str` | The id of the [`Patient`](/sdk/data-patient/#patient) (a dashless UUID). | Yes |
| `body`       | `str` | The text of the message. It can't be empty or longer than 1,600 characters. | Yes |

## SendPatientEmail

Emails the patient's top-ranked email contact point that qualifies.

| Attribute      | Type  | Description | Required |
|----------------|-------|-------------|----------|
| `patient_id`   | `str` | The id of the [`Patient`](/sdk/data-patient/#patient) (a dashless UUID). | Yes |
| `subject`      | `str` | The subject line. It can't be empty. | Yes |
| `html_content` | `str` | The HTML body of the email. It can't be empty. | Yes |
| `text_content` | `str` | A plain-text body for email clients that don't show HTML. | No |

## SendPatientNotification

Sends on each requested channel where the patient has a contact point that qualifies, and skips the others. Give the content for every channel you request.

| Attribute      | Type        | Description | Required |
|----------------|-------------|-------------|----------|
| `patient_id`   | `str`       | The id of the [`Patient`](/sdk/data-patient/#patient) (a dashless UUID). | Yes |
| `channels`     | `list[str]` | The channels to send on: `"text"`, `"email"`, or both. Each channel can appear once. Defaults to `["text", "email"]`. | No |
| `body`         | `str`       | The text message, at most 1,600 characters. Required when `channels` includes `"text"`. | No |
| `subject`      | `str`       | The email subject line. Required when `channels` includes `"email"`. | No |
| `html_content` | `str`       | The HTML body of the email. Required when `channels` includes `"email"`. | No |
| `text_content` | `str`       | A plain-text email body for email clients that don't show HTML. | No |

## What to send

`apply()` accepts an effect that meets these requirements:

- The patient exists, is active, and isn't deceased.
- The patient has a contact point that qualifies, as [Who receives the message](#who-receives-the-message) describes, on at least one requested channel. For `SendPatientNotification`, one qualifying channel is enough.
- The content each requested channel needs is present and not blank.
- A text body is at most 1,600 characters.
- `SendPatientNotification` requests at least one channel and names each channel once.

## Example

This handler confirms a new appointment by text and email. It sends on whichever channels the patient can receive, and sends nothing when the patient has no contact point that qualifies.

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.communications import SendPatientNotification
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.v1.data import Appointment


class ConfirmAppointment(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.APPOINTMENT_CREATED)

    def compute(self) -> list[Effect]:
        appointment = Appointment.objects.get(id=self.event.target.id)
        start = appointment.start_time.strftime("%B %d at %I:%M %p")

        notification = SendPatientNotification(
            patient_id=appointment.patient.id,
            body=f"Your appointment is booked for {start}.",
            subject="Your appointment is booked",
            html_content=f"<p>Your appointment is booked for {start}.</p>",
            text_content=f"Your appointment is booked for {start}.",
        )

        try:
            return [notification.apply()]
        except ValueError:
            return []
```

To send on one channel only, use `SendPatientText` or `SendPatientEmail`, or pass `channels=["text"]` or `channels=["email"]`.

<br/>
<br/>
<br/>
