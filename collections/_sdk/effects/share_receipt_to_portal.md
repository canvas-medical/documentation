---
title: "Share Receipt to Portal"
slug: "effect-share-receipt-to-portal"
excerpt: "Send a payment receipt to the patient portal, where it shows in the patient's Messaging thread."
hidden: false
---

The `ShareReceiptToPortal` effect sends a payment [Receipt](/sdk/data-receipt/#receipt) to its patient's portal. The patient then gets the receipt in Canvas, without staff downloading and sending it. Pair it with the [`PATIENT_RECEIPT_CREATED`](/sdk/events/#patient_receipt_created) event to choose which receipts go to the portal as Canvas creates them.

The default portal message and the email and text notices come from the settings of the patient's practice location, the same as when staff send a receipt from the **Receipts** window. To change them, see [Sending a Payment Receipt to the Patient Portal](https://help.canvasmedical.com/articles/9527629578-sending-a-payment-receipt-to-the-patient-portal) in the Canvas Help Center.

The receipt's patient is the one who paid or, for a payment posted straight to a claim, the claim's patient. Once the receipt is sent:

- It shows in the patient's portal Messaging thread, for the patient and for contacts with portal access who can see the patient's messages. Its PDF opens for those with billing access.
- The patient, when they have a portal login of their own, gets a sign-in link at each email address and phone number that allows automated contact.
- Contacts with portal access who can see the patient's messages get the new-message notice.

Canvas sends a receipt to the portal once, and records the send as made by your plugin: the receipt's [`shared_by_plugin`](/sdk/data-receipt/#receipt) holds your plugin's name. When the event your handler responds to has a staff member as its [actor](/sdk/events/#event-actor), Canvas also records that staff member in the receipt's [`shared_by`](/sdk/data-receipt/#receipt). Canvas then shows the receipt as sent by the staff member via your plugin. For [`PATIENT_RECEIPT_CREATED`](/sdk/events/#patient_receipt_created), the actor is the user who took or made the payment.

## Imports

```python
from canvas_sdk.effects.payment import ShareReceiptToPortal
```

## Sending a receipt

Build a `ShareReceiptToPortal` and return its `apply()` from your handler.

### Methods

#### apply() → Effect

Sends the receipt to the patient portal.

- `receipt_id` is required and must be the id of an existing receipt.
- The receipt must have its PDF and must not have been sent to the portal already.

### Attributes

| Attribute | Type | Description | Required |
|---|---|---|---|
| receipt_id | UUID or String | The id of the [Receipt](/sdk/data-receipt/#receipt) to send. | Yes |
| message | String | The text that accompanies the receipt in the Messaging thread. When omitted, Canvas uses the receipt portal message set for the patient's practice location. | No |

### Example

This handler sends each receipt for a payment collected from a patient's profile, as soon as Canvas has created the receipt's PDF:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.payment import ShareReceiptToPortal
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler


class SendProfileReceipts(BaseHandler):
    RESPONDS_TO = [EventType.Name(EventType.PATIENT_RECEIPT_CREATED)]

    def compute(self) -> list[Effect]:
        if self.event.context["source"] != "profile_collection":
            return []

        share = ShareReceiptToPortal(
            receipt_id=self.event.context["receipt_id"],
            message="Thank you for your payment. Your receipt is attached.",
        )
        return [share.apply()]
```

[`PATIENT_RECEIPT_CREATED`](/sdk/events/#patient_receipt_created) fires only after the PDF exists, so a receipt it names is ready to send. Its `source` and `originator` context fields tell you which workflow took the payment and who triggered it.

### Validation

`.apply()` raises a `ValidationError` when the receipt with that `receipt_id`:

- Does not exist.
- Was already sent to the patient portal.
- Has no PDF yet.

### When Canvas doesn't send the receipt

Canvas checks the receipt again when it processes the effect. It doesn't send the receipt, and writes a warning to your plugin's logs, when:

- The receipt was sent to the portal after `.apply()` ran, such as by a staff member.
- The receipt isn't for a single patient, such as a claim payment that covers more than one patient's claims, or a receipt whose postings were all voided.
- The receipt is for a refund: a card refund, or money given back by check or cash and recorded as a negative payment.
- The receipt is for $0, such as after a full discount.
- The payment was reversed or refunded: its postings were all entered in error or corrected to nothing, or its card was refunded in full.
- The patient has no portal login, and no contact with portal access can see their messages.

Read the warning with `canvas logs`. No event reports the outcome, so to confirm that a receipt was sent, check its [`shared_at`](/sdk/data-receipt/#receipt) field.
