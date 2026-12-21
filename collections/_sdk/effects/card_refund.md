---
title: "Refund Card Payment"
slug: "effect-refund-card-payment"
excerpt: "Refund a card payment, or its part on one claim, to the card it was charged on."
hidden: false
---

The `RefundCardPayment` effect refunds a patient's card payment to the card it was charged on, through the payment provider that took it. It refunds the whole payment, or only what the payment paid on one claim, and Canvas posts the refund to the claims and makes a refund receipt, the same as a refund made from a claim's activity log.

Canvas applies the same rules as the **Refund to card** window, so a plugin can't refund what staff couldn't:

- A refund can't be larger than what's left on the claim, or on the payment.
- A whole-payment refund is refused when the payment also paid insurance. Refund each claim instead.
- A refund is refused while another refund on the same payment is in progress.
- A refund that leaves the patient owing on a claim needs `acknowledge_patient_owes`.
- A note holding a card number is refused.
- Card payments taken through a [custom payment processor](/sdk/handlers-payment-processors/), and Stripe payments made before March 2025, can't be refunded from Canvas.

## Imports

```python
from canvas_sdk.effects.payment import RefundCardPayment, RefundReason
```

## Refunding a card payment

Build a `RefundCardPayment` and return its `apply()` from your handler.

### Who the refund is made by

The effect's actor is recorded as who started the refund, and it is held to the same permission as taking a payment:

- A staff member needs the permission to take payments.
- A patient is refused.
- With no person behind it, such as a scheduled task or a handler for an event Canvas sent, the refund is made as Canvas and records your plugin's name.
- A person can only refund claims they may open: a refund that would post on a claim of a patient they can't see, such as a dependent's on a family payment, is refused.

When the effect comes from a handler for an event sent while Canvas was saving a change, the refund is made once that change is saved, and not at all if the change fails.

### Attributes

| Attribute | Type | Description | Required |
|---|---|---|---|
| credit_card_charge_id | UUID or String | The [CreditCardCharge](/sdk/data-posting/#creditcardcharge) id of the payment to refund. | Yes |
| idempotency_key | UUID or String | A key that makes the refund safe to retry. Reusing it returns the same refund rather than refunding twice. See [Idempotency](#idempotency). | Yes |
| claim_id | UUID or String | A [Claim](/sdk/data-claim/#claim) the payment paid. Only what the payment paid on that claim is refunded. When omitted, the whole payment is refunded. | No |
| amount | Decimal | The amount to refund, in dollars, with up to two decimal places. Must be greater than `0`. When omitted, everything left on the claim or payment is refunded. | No |
| reason | [RefundReason](#refundreason) | Why the payment is refunded. Defaults to `RefundReason.REQUESTED_BY_PATIENT`. | No |
| note | String | A note kept with the refund, up to 500 characters. | No |
| acknowledge_patient_owes | Boolean | Confirms a refund that leaves the patient owing on a claim. Defaults to `false`. | No |

#### RefundReason

| Value | Description |
|---|---|
| `REQUESTED_BY_PATIENT` | The patient asked for the refund. |
| `DUPLICATE` | The payment was taken twice. |
| `FRAUDULENT` | The payment was fraudulent. |

### Example

```python
from uuid import NAMESPACE_URL, uuid5

from canvas_sdk.effects import Effect
from canvas_sdk.effects.payment import RefundCardPayment, RefundReason
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.v1.data import Claim, CreditCardCharge


class RefundCanceledVisitPayments(BaseHandler):
    RESPONDS_TO = [EventType.Name(EventType.APPOINTMENT_CANCELED)]

    def compute(self) -> list[Effect]:
        appointment_id = self.event.target.id
        claim = Claim.objects.filter(note__appointment__id=appointment_id).first()
        if claim is None:
            return []

        # Each card payment posted on the visit's claim, once.
        charges = CreditCardCharge.objects.filter(
            payment_collection__postings__claim=claim
        ).distinct()
        return [
            RefundCardPayment(
                credit_card_charge_id=str(charge.id),
                claim_id=str(claim.id),
                reason=RefundReason.REQUESTED_BY_PATIENT,
                acknowledge_patient_owes=True,
                idempotency_key=uuid5(NAMESPACE_URL, f"refund-{charge.id}-{claim.id}"),
            ).apply()
            for charge in charges
        ]
```

### Validation

`.apply()` raises a `ValidationError` when:

- `credit_card_charge_id` or `claim_id` isn't a UUID, for example a `dbid`.
- The `credit_card_charge_id` does not match a card charge.
- A supplied `claim_id` does not match a claim.
- `amount` is `0` or less, or has more than two decimal places.
- `note` is longer than 500 characters.
- `reason` isn't a `RefundReason`.

Whether the payment can be refunded, and how much, is checked when Canvas processes the refund, so a refusal arrives as an error on the [response event](#reconciling-the-refund) rather than raising from `.apply()`.

## Idempotency

Every refund requires an `idempotency_key`. Reusing the same key returns the refund made the first time instead of refunding again, so keep the key **stable across retries of the same refund**: generate it deterministically from stable identifiers, for example `uuid5(namespace, f"refund-{charge_id}-{claim_id}")`, or persist a `uuid4` before emitting the effect. A key already used on a different payment is refused.

## Reconciling the refund

Once Canvas has processed the refund, it sends a [`REVENUE__CARD_PAYMENT__REFUND_RESPONSE`](/sdk/events/#card-refund-events) event carrying the outcome and the `idempotency_key` you supplied. Correlate the response with your refund using that key.

A refund isn't always finished when the response arrives. Its `status` is one of:

- `succeeded`: the money is back on the card.
- `pending`: the payment provider accepted the refund and the card network is still working on it. It is already posted to the claims.
- `submitting`: Canvas doesn't know the outcome yet, because the payment provider didn't answer or Canvas failed after the provider answered. Canvas keeps checking, nothing is posted until it knows, and `REVENUE__CARD_REFUND__UPDATED` tells you how it ended.
- `failed`: the payment provider declined the refund, and `error` says why. Nothing is posted.

A refund that is pending or submitting finishes later. Handle [`REVENUE__CARD_REFUND__UPDATED`](/sdk/events/#card-refund-events) to learn when its status changes, including a refund that succeeded and then failed when the card's bank returned it, which Canvas reverses on the claims.

```python
from canvas_sdk.effects import Effect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from logger import log


class ReconcileCardRefund(BaseHandler):
    RESPONDS_TO = [EventType.Name(EventType.REVENUE__CARD_PAYMENT__REFUND_RESPONSE)]

    def compute(self) -> list[Effect]:
        context = self.event.context
        if context["error"]:
            error = context["error"]
            log.error(f"Refund {context['idempotency_key']} refused [{error['code']}]: {error['message']}")
        else:
            log.info(f"Refund {context['refund_id']} is {context['status']}")
        return []
```

### Error codes

On a refusal or decline, `error.code` names what stopped the refund.

| `error.code` | When it occurs |
|---|---|
| `charge_not_found` | The `credit_card_charge_id` did not match a card charge, or the `idempotency_key` was already used on another payment. |
| `invalid_request` | The request was malformed, for example an amount that isn't a number, or a field missing or of the wrong type. |
| `not_refundable` | Canvas can't refund this payment: it was taken through a custom payment processor, before March 2025, or entered in error, or an earlier refund to the card failed because the card's bank returned it or the patient disputed the payment. `message` says how to give the money back instead. |
| `claim_not_on_charge` | The payment didn't pay the claim, or the refund would post on a claim the actor can't open, such as a dependent's claim on a family payment. |
| `amount_exceeds_refundable` | The amount is more than what's left on the claim or payment. |
| `whole_payment_includes_insurance` | A whole-payment refund was asked for a payment that also paid insurance. |
| `patient_would_owe` | The refund leaves the patient owing on a claim and `acknowledge_patient_owes` wasn't set. |
| `refund_in_progress` | Another refund on the payment hasn't finished. |
| `permission_denied` | The actor may not refund payments. |
| `note_contains_card_number` | The note holds a card number. |
| `refund_declined` | The payment provider declined the refund. Nothing is posted. `message` says why in words staff can act on, and how to give the money back instead, such as by check or cash. |
| `refund_failed` | An unexpected failure occurred before Canvas saved the refund, so nothing was refunded. Retry with the same `idempotency_key`; the retry won't refund twice. |

<br/>
<br/>
<br/>
