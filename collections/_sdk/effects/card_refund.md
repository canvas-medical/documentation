---
title: "Refund Card Payment"
slug: "effect-refund-card-payment"
excerpt: "Refund a card payment, or its part on one claim, to the card it was charged on."
hidden: false
---

The `RefundCardPayment` effect refunds a patient's card payment to the card it was charged on, through the payment provider that took it. It refunds the whole payment, or only what the payment paid on one claim, and Canvas posts the refund to the claims and makes a refund receipt, the same as a refund made from a claim's activity log.

A refund follows the same rules as the **Refund to card** window, which [Revenue \| Refund a Card Payment](https://help.canvasmedical.com/articles/4323079565-refund-a-card-payment) in the Canvas Help Center describes:

- Refund no more than what's left on the claim, or on the payment.
- Refund a payment that also paid insurance one claim at a time.
- Wait for a refund in progress on the same payment to finish before you refund the payment again.
- Set `acknowledge_patient_owes` on a refund that leaves the patient owing on a claim.
- Card payments taken through a [custom payment processor](/sdk/handlers-payment-processors/), and Stripe payments made before March 2025, can't be refunded from Canvas.

## Imports

```python
from canvas_sdk.effects.payment import RefundCardPayment, RefundReason
```

## Refunding a card payment

Build a `RefundCardPayment` and return its `apply()` from your handler.

### Methods

#### apply() → Effect

Refunds the card payment, or what it paid on one claim, to the card it was charged on. Returns a `REVENUE__CARD_PAYMENT__REFUND` effect.

`.apply()` raises a `ValidationError` when:

- `credit_card_charge_id` or `claim_id` isn't a UUID, for example a `dbid`.
- The `credit_card_charge_id` does not match a card charge.
- A supplied `claim_id` does not match a claim.
- `amount` is `0` or less, or has more than two decimal places.
- `note` is longer than 500 characters.
- `reason` isn't a `RefundReason`.

Whether the payment can be refunded, and how much, is checked when Canvas processes the refund, so a refusal arrives as an error on the [response event](#reconciling-the-refund) rather than raising from `.apply()`.

### Attributes

| Attribute | Type | Description | Required |
|---|---|---|---|
| credit_card_charge_id | UUID or String | The [CreditCardCharge](/sdk/data-posting/#creditcardcharge) id of the payment to refund. | Yes |
| idempotency_key | UUID or String | A key that makes the refund safe to retry. Reusing it returns the same refund rather than refunding twice. See [Idempotency](#idempotency). | Yes |
| claim_id | UUID or String | A [Claim](/sdk/data-claim/#claim) the payment paid. Only what the payment paid on that claim is refunded. When omitted, the whole payment is refunded. | No |
| amount | Decimal | The amount to refund, in dollars, with up to two decimal places. Must be greater than `0`. When omitted, everything left on the claim or payment is refunded. Without a `claim_id`, an `amount` must equal everything left on the payment, so set a `claim_id` to refund part of a payment. | No |
| reason | [RefundReason](#refundreason) | Why the payment is refunded. Defaults to `RefundReason.REQUESTED_BY_PATIENT`. | No |
| note | String | A note kept with the refund, up to 500 characters. | No |
| acknowledge_patient_owes | Boolean | Confirms a refund that leaves the patient owing on a claim. Defaults to `false`. | No |

#### RefundReason

| Value | Description |
|---|---|
| `REQUESTED_BY_PATIENT` | The patient asked for the refund. |
| `DUPLICATE` | The payment was taken twice. |
| `FRAUDULENT` | The payment was fraudulent. |

### Who the refund is made by

The effect's actor is recorded as who started the refund. With no person behind it, such as a scheduled task or a handler for an event Canvas sent, the refund is made as Canvas and records your plugin's name.

When the effect comes from a handler for an event sent while Canvas was saving a change, the refund is made once that change is saved, and not at all if the change fails.

### Example

This handler refunds the card payments on a visit's claim when the appointment is canceled. When `APPOINTMENT_CANCELED` fires, it:

- Finds the claim on the canceled appointment's note, and returns no effects when the visit has no claim.
- Finds each card payment posted on that claim, listing a payment once even when it has several postings.
- Returns one `RefundCardPayment` per payment. Each one sets `claim_id`, so only what the payment paid on this claim is refunded. It leaves out `amount`, so everything left on the claim is refunded.
- Sets `acknowledge_patient_owes`, so a refund that leaves the patient owing on the claim goes through instead of being refused.
- Builds each `idempotency_key` from the appointment and the payment. If the handler runs again for the same cancellation, Canvas returns the first refund instead of refunding twice. See [Idempotency](#idempotency).

The handler doesn't learn whether each refund succeeded. To follow the outcome, handle the response event as [Reconciling the refund](#reconciling-the-refund) shows.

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
                # One refund of each charge for this canceled appointment.
                idempotency_key=uuid5(
                    NAMESPACE_URL, f"canceled-appointment-{appointment_id}-{charge.id}"
                ),
            ).apply()
            for charge in charges
        ]
```

## Idempotency

Every refund requires an `idempotency_key`. The key identifies one refund: reusing it returns the refund made the first time instead of refunding again. Keep the key **stable across retries of the same refund**. Give every other refund its own key, including a second refund of the same payment on the same claim. Generate the key deterministically from what the refund is for, or persist a `uuid4` before emitting the effect. The [example](#example) builds its key from the canceled appointment and the charge. A key already used on a different payment is refused.

## Reconciling the refund

Once Canvas has processed the refund, it sends a [`REVENUE__CARD_PAYMENT__REFUND_RESPONSE`](/sdk/events/#revenue__card_payment__refund_response) event carrying the outcome and the `idempotency_key` you supplied. Correlate the response with your refund using that key.

A refund isn't always finished when the response arrives. Its `status` is one of:

- `succeeded`: the money is back on the card.
- `pending`: the payment provider accepted the refund and the card network is still working on it. It is already posted to the claims.
- `submitting`: Canvas doesn't know the outcome yet, because the payment provider didn't answer or Canvas failed after the provider answered. Canvas keeps checking, nothing is posted until it knows, and `REVENUE__CARD_REFUND__UPDATED` tells you how it ended.
- `failed`: the payment provider declined the refund, and `error` says why. Nothing is posted.
- `canceled`: the payment provider canceled the refund. Nothing is posted, and `error` is `null`.

A refund that is pending or submitting finishes later. Handle [`REVENUE__CARD_REFUND__UPDATED`](/sdk/events/#revenue__card_refund__updated) to learn when its status changes. That includes a refund that succeeded and then failed or was canceled when the card's bank returned it, which Canvas reverses on the claims.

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
| `not_refundable` | Canvas can't refund this payment. It was taken through a custom payment processor or before March 2025, its charge didn't go through, it isn't posted on a patient's claim, or it was entered in error. An earlier refund to the card that failed because the bank returned it or the patient disputed the payment also gives this code. `message` says why, and for most causes how to give the money back instead. |
| `claim_not_on_charge` | The payment didn't pay the claim. |
| `amount_exceeds_refundable` | The amount is more than what's left on the claim or payment. Without a `claim_id`, the `amount` also has to equal everything left on the payment. |
| `whole_payment_includes_insurance` | A whole-payment refund was asked for a payment that also paid insurance. |
| `patient_would_owe` | The refund leaves the patient owing on a claim and `acknowledge_patient_owes` wasn't set. |
| `refund_in_progress` | Another refund on the payment hasn't finished. |
| `refund_declined` | The payment provider declined the refund. Nothing is posted. `message` says why in words staff can act on, and how to give the money back instead, such as by check or cash. |
| `refund_failed` | An unexpected failure occurred before Canvas saved the refund, so nothing was refunded. Retry with the same `idempotency_key`; the retry won't refund twice. |

<br/>
<br/>
<br/>
