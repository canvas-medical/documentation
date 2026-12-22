---
title: "Receipts"
slug: "effect-receipts"
excerpt: "Send a payment receipt to the patient portal."
hidden: false
---

The Canvas SDK provides an effect to send a payment receipt to its patient's portal. Paired with the [`PATIENT_RECEIPT_CREATED`](/sdk/events/#patient_receipt_created) event, a plugin can send receipts automatically as they are created.

## Imports

```python
from canvas_sdk.effects.payment import ShareReceiptToPortal
```

## ShareReceiptToPortal

`ShareReceiptToPortal` sends a receipt to the portal Messaging thread of the patient who paid, where it shows like a released lab report.

- The receipt shows for the patient and for contacts with portal access who can see the patient's messages. Its PDF opens for those with billing access.
- A patient with a portal login of their own gets an email and a text with a sign-in link, worded by the practice location's receipt settings. Contacts with portal access who can see the patient's messages get the new-message notice.
- A receipt is sent once. The send is recorded as made by the plugin, along with the staff member whose action the plugin responded to, when there is one.

### Methods

#### apply() → Effect

Raises a validation error when the receipt:

- doesn't exist
- was already sent to the patient portal
- has no PDF yet

Canvas also refuses a receipt that nobody can receive: one with no single patient (a claim payment posted across two patients' claims, or one whose postings were all voided), or whose patient has no portal login of their own and no contact with portal access who can see their messages. It sends nothing and writes a warning to the [plugin logs](/sdk/plugin-logs/).

### Attributes

| Attribute    | Type            | Description                                                                                   | Required |
| ------------ | --------------- | --------------------------------------------------------------------------------------------- | -------- |
| `receipt_id` | `UUID` or `str` | [Receipt](/sdk/data-receipt/) id                                                                   | Yes      |
| `message`    | `str`           | Message shown with the receipt in the portal, in place of the practice location's receipt message | No       |

### Example

This handler sends every receipt taken in the patient profile or the claims queue to the patient portal with its own message.

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.payment import ShareReceiptToPortal
from canvas_sdk.events import EventType
from canvas_sdk.handlers.base import BaseHandler


class SendReceipts(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.PATIENT_RECEIPT_CREATED)

    def compute(self) -> list[Effect]:
        if self.event.context["source"] not in ("profile_collection", "claims_queue"):
            return []
        return [
            ShareReceiptToPortal(
                receipt_id=self.event.context["receipt_id"],
                message="Thank you for your payment. Your receipt is attached.",
            ).apply()
        ]
```
