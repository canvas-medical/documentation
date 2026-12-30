---
title: "Claim Effects"
slug: "effect-claims"
excerpt: "Effects for managing claims."
hidden: false
---

The Canvas SDK provides effects to facilitate managing claims. The `ClaimEffect` class provides a unified interface for:

- [adding labels](#add-labels) to claims
- [removing labels](#remove-labels) from claims
- [moving claim to a queue](#move-to-queue)
- [adding comments](#add-comment) to claims
- [posting payments](#post-payment) to claims
- [upserting metadata](#upsert-metadata) on claims
- [adding banner alerts](#add-banner) to claims
- [removing banner alerts](#remove-banner) from claims
- [updating provider information](#update-provider) on claims
- [updating the supervising provider](#update-supervising-provider) on claims
- [setting the incident-to flag](#set-incident-to) on claims
- [assigning claims](#assign) to a staff member or team
- [unassigning claims](#unassign)

Additionally, the SDK provides a separate effect to [update claim line items](#updateclaimlineitem).

The following standalone effect classes are deprecated and will be removed in a future release. Please use the `ClaimEffect` class instead.

| Deprecated Class   | Old Import Path                    | New Equivalent                |
| ------------------ | ---------------------------------- | ----------------------------- |
| `AddClaimLabel`    | `canvas_sdk.effects.claim_label`   | `ClaimEffect.add_labels()`    |
| `RemoveClaimLabel` | `canvas_sdk.effects.claim_label`   | `ClaimEffect.remove_labels()` |
| `MoveClaimToQueue` | `canvas_sdk.effects.claim_queue`   | `ClaimEffect.move_to_queue()` |
| `AddClaimComment`  | `canvas_sdk.effects.claim_comment` | `ClaimEffect.add_comment()`   |
| `PostClaimPayment` | `canvas_sdk.effects.payment`       | `ClaimEffect.post_payment()`  |

## Claim Effect

The `ClaimEffect` class facilitates operations on existing claims.

`from canvas_sdk.effects.claim import ClaimEffect`

Build a `ClaimEffect` with the claim's id, then return one of the methods below from your handler. Each method takes its own parameters and returns an `Effect`.

### Attributes

| Attribute  | Type            | Description              | Required |
| ---------- | --------------- | ------------------------ | -------- |
| `claim_id` | `UUID` or `str` | Identifier for the claim | Yes      |

### Add Labels

`add_labels(labels: list[str | Label]) → Effect`

Adds one or more labels to a claim, and optionally creates new labels before assigning them to the claim.

#### Parameters

| Parameter | Type                 | Description                                                                 | Required |
| --------- | -------------------- | --------------------------------------------------------------------------- | -------- |
| `labels`  | `list[str or Label]` | List of label names and [Label](#label) dataclasses\* to apply to the claim | Yes      |

\*Labels can be passed in by name or as a Label dataclass. If the label with the provided name or values does not exist in your Canvas instance, it will be created and then applied to the specified claim. However, if a label already exists with the provided name or properties, it will add this existing label to the claim.

#### Label

The `Label` dataclass represents a label with specific properties, including color and name.

| Attribute | Type                                                | Description                      | Required |
| --------- | --------------------------------------------------- | -------------------------------- | -------- |
| `color`   | [ColorEnum](/sdk/data-enumeration-types/#colorenum) | The color of the label in the UI | Yes      |
| `name`    | `str`                                               | The display name of the label    | Yes      |

#### Implementation Details

- Validates `claim_id` is provided and that the associated claim exists.
- Validates that `labels` are provided and non-empty.

#### Example Usage

```python
from canvas_sdk.effects import Effect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler

from canvas_sdk.effects.claim import ClaimEffect, Label
from canvas_sdk.v1.data import Note
from canvas_sdk.v1.data.common import ColorEnum


class MyHandler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.NOTE_STATE_CHANGE_EVENT_CREATED)

    def compute(self) -> list[Effect]:
        """Creates and adds a new label the claim when charges are pushed.
        Adds the existing Urgent label when the note is locked."""
        note = Note.objects.get(id=self.event.context["note_id"])
        claim = note.get_claim()
        state = self.event.context["state"]
        if state == "PSH":
            claim_effect = ClaimEffect(claim_id=claim.id)
            return [claim_effect.add_labels([Label(color=ColorEnum.PINK, name="pushed not locked")])]
        elif state == "LKD":
            claim_effect = ClaimEffect(claim_id=claim.id)
            return [claim_effect.add_labels(["Urgent"])]

        return []
```

### Remove Labels

`remove_labels(labels: list[str]) → Effect`

Removes existing labels from a claim.

#### Parameters

| Parameter | Type        | Description                                  | Required |
| --------- | ----------- | -------------------------------------------- | -------- |
| `labels`  | `list[str]` | List of label names to remove from the claim | Yes      |

#### Implementation Details

- Validates `claim_id` is provided and that the associated claim exists
- Validates `labels` is provided and non-empty

#### Example Usage

```python
from canvas_sdk.effects import Effect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler

from canvas_sdk.effects.claim import ClaimEffect
from canvas_sdk.v1.data import Note


class MyHandler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.NOTE_STATE_CHANGE_EVENT_CREATED)

    def compute(self) -> list[Effect]:
        """When note is locked, remove the 'pushed not locked' label from the claim."""
        note = Note.objects.get(id=self.event.context["note_id"])
        claim = note.get_claim()
        state = self.event.context["state"]
        if state == "LKD":
            claim_effect = ClaimEffect(claim_id=claim.id)
            return [claim_effect.remove_labels(["pushed not locked"])]
        return []
```

### Move to Queue

`move_to_queue(queue: str) → Effect`

Moves a claim to a specific queue.

<!-- source: discussion #658 -->
Combined with the [claim data module](/sdk/data-claim/) and the label effects above, this effect lets a plugin control which claims land in the coding queue. For example:

- When a visit does not meet your billable criteria, move its claim out of the coding queue so no one has to clean it up by hand.
- Add labels to categorize claims for downstream workflows.

#### Parameters

| Parameter | Type  | Description                                                                                            | Required |
| --------- | ----- | ------------------------------------------------------------------------------------------------------ | -------- |
| `queue`   | `str` | The name of the queue to move the claim to, which must be a [valid name](/sdk/data-claim/#claimqueues) | Yes      |

#### Implementation Details

- Validates `claim_id` is provided and that the associated claim exists
- Validates `queue` is provided and the [queue with that name exists](/sdk/data-claim/#claimqueues)

#### Example Usage

```python
from canvas_sdk.effects import Effect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.effects.claim import ClaimEffect
from canvas_sdk.v1.data import Note


class MyHandler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.NOTE_STATE_CHANGE_EVENT_CREATED)

    def compute(self) -> list[Effect]:
        if self.event.context["state"] == "ULK":
            note = Note.objects.get(id=self.event.context["note_id"])
            claim = note.get_claim()
            claim_effect = ClaimEffect(claim_id=str(claim.id))
            return [claim_effect.move_to_queue("NeedsClinicianReview")]
        return []
```

### Add Comment

`add_comment(comment: str) → Effect`

Creates a new comment on a claim.

#### Parameters

| Parameter | Type  | Description             | Required |
| --------- | ----- | ----------------------- | -------- |
| `comment` | `str` | The comment text to add | Yes      |

#### Implementation Details

- Validates `claim_id` is provided and that the associated claim exists

#### Example Usage

```python
from canvas_sdk.effects import Effect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.effects.claim import ClaimEffect
from canvas_sdk.v1.data import Patient, Claim


class MyHandler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.COVERAGE_CREATED)

    def compute(self) -> list[Effect]:
        pt = Patient.objects.get(id=self.event.context["patient"]["id"])
        # patient's claims that have not been submitted yet
        pt_claims = Claim.objects.filter(
            note__patient=pt, current_queue__queue_sort_ordering__in=[1, 2, 3, 4]
        )
        return [
            ClaimEffect(claim_id=claim.id).add_comment(
                "Patient has a new coverage, please confirm if this claim's coverage info should be updated."
            )
            for claim in pt_claims
        ]
```

### Post Payment

`post_payment(claim_coverage_id, line_item_transactions, method, ...) → Effect`

Posts a payment to a claim, specifying payment details and line item transactions. This method supports payments from insurance or patient and allows you to specify payments, adjustments, transfers, and write-offs on individual claim line items.

#### Parameters

| Parameter                | Type                          | Description                                                                                         | Required |
| ------------------------ | ----------------------------- | --------------------------------------------------------------------------------------------------- | -------- |
| `claim_coverage_id`      | `UUID`, `str`, or `'patient'` | Identifier for the coverage or the string `'patient'` for patient payments.                         | Yes      |
| `line_item_transactions` | `list[LineItemTransaction]`   | List of [LineItemTransactions](#lineitemtransaction) for claim line items.                          | Yes      |
| `method`                 | `PaymentMethod`               | The [PaymentMethod](#paymentmethod-enumeration-type) used (e.g., `cash`, `check`, `card`, `other`). | Yes      |
| `move_to_queue_name`     | `str`                         | Name of the queue to move the claim to after payment.                                               | No       |
| `claim_description`      | `str`                         | Description for the claim allocation.                                                               | No       |
| `check_date`             | `date`                        | Date of the check (required if method is `check`).                                                  | No       |
| `check_number`           | `str`                         | Check number (required if method is `check`).                                                       | No       |
| `deposit_date`           | `date`                        | Date the payment was deposited.                                                                     | No       |
| `payment_description`    | `str`                         | Description of the payment.                                                                         | No       |

#### Validations and Implementation Details

- `check_number` and `check_date` are required if payment method is `check`
- `claim_id` must correspond to a valid existing claim. For insurance payments, there are a few ways to help you identify the correct claim using the [Claim](/sdk/data-claim/#claim), [ClaimSubmission](/sdk/data-claim/#claimsubmission), [ClaimCoverage](/sdk/data-claim/#claimcoverage) data models:
  - `Claim.account_number` is the identifier that Canvas sends to the clearinghouse as a unique Canvas identifier for the claim.
  - `ClaimSubmission.clearinghouse_claim_id` is the identifier that the clearinghouse sends back to Canvas after they have accepted the claim, and is used for the clearinghouse's internal tracking of the claim.
  - `ClaimCoverage.payer_icn` is the identifier that the insurance company uses for their internal tracking of the claim, and is usually provided to Canvas via the clearinghouse.
- `claim_coverage_id` must be either the string `"patient"` or correspond to a valid and **active** [ClaimCoverage](/sdk/data-claim/#claimcoverage) for the Claim.
  - A helpful way to identify the correct claim coverage is to use the method `get_coverage_by_payer_id(payer_id: str, subscriber_number: str | None = None)` on the [Claim](/sdk/data-claim/#claim) data model, where `payer_id` is the standard id for the insurance company. You can optionally provide `subscriber_number` if it's possible that the patient has multiple coverages from the same payer and you want to identify the correct coverage.
- `move_to_queue_name` must be a valid label from [ClaimQueue](/sdk/data-claim/#claimqueues), but is not required. If provided, the claim will move to this queue after payment is applied.
- The payment and its line item transactions are recorded together. If any part of the posting fails, none of it is saved. After the posting is saved, Canvas sends one [CLAIM_BALANCE_CHANGED](/sdk/events/#claims) event for the claim with its final balances.

#### LineItemTransaction

| Attribute                       | Type                          | Description                                             | Required |
| ------------------------------- | ----------------------------- | ------------------------------------------------------- | -------- |
| `claim_line_item_id`            | `UUID` or `str`               | Identifier for the claim line item.                     | Yes      |
| `charged`                       | `Decimal`                     | Charged amount for the line item.                       | No       |
| `allowed`                       | `Decimal`                     | Allowed amount for the line item.                       | No       |
| `payment`                       | `Decimal`                     | Payment amount for the line item.                       | No       |
| `adjustment`                    | `Decimal`                     | Adjustment amount for the line item.                    | No       |
| `adjustment_code`               | `str`                         | Code describing the adjustment.                         | No       |
| `transfer_remaining_balance_to` | `UUID`, `str`, or `'patient'` | Transfer remaining balance to another payer or patient. | No       |
| `write_off`                     | `bool`                        | Whether to write off the remaining balance.             | No       |

##### LineItemTransaction Validations

- `claim_line_item_id` must be a valid and **active** line item for the claim. It is recommended to search for it using `.active()` and by `proc_code`, e.g. `claim.line_items.active().filter(proc_code="99215").first()`
- There can be many LineItemTransactions for the same `claim_line_item_id`, but the first LineItemTransaction for a claim line item must specify either a payment or an adjustment (or allowed amount); subsequent transactions require an adjustment.
- If an `adjustment` is specified, an `adjustment_code` must also be provided.
- If the adjustment code is for a transfer (code starts with "Transfer"), a valid `transfer_remaining_balance_to` must be provided, and it cannot be the same payer as the `claim_coverage_id` payer.
- `transfer_remaining_balance_to` can only be made to the patient (using the string `"patient"`) or to an **active** `claim_coverage_id` for the claim.
- Adjustments cannot simultaneously write off and transfer the same amount; only one of `write_off` or `transfer_remaining_balance_to` should be set on LineItemTransactions where `adjustment` is present.
- Adjustments and transfers are not allowed for COPAY charges, i.e. claim line items where the proc_code = `COPAY`. Only payments are allowed for those line items.
- `payment` on COPAY line items must have a `claim_coverage_id` equal to `"patient"`.
- `allowed` should be empty or $0 if `claim_coverage_id` is equal to `"patient"`.

#### PaymentMethod Enumeration Type

| Enum    | Value |
| :------ | :---- |
| `CASH`  | cash  |
| `CHECK` | check |
| `CARD`  | card  |
| `OTHER` | other |

#### Example Usage

The most common use case for this method will be with the [SimpleAPI](/sdk/handlers-simple-api-http/) handler. This route uses the [API key mixin](/sdk/handlers-simple-api-http/#api-key-1), so declare the `simpleapi-api-key` secret in your manifest and set it on your instance:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.v1.data import ClaimLineItem, Claim
from decimal import Decimal
from canvas_sdk.effects.claim import (
    ClaimEffect,
    PaymentMethod,
    LineItemTransaction,
)
from datetime import date
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import APIKeyAuthMixin, SimpleAPIRoute


class MyAPI(APIKeyAuthMixin, SimpleAPIRoute):
    PATH = "/routes/post-claim-payment"

    def get_claim_line_item(self, claim: Claim, proc_code: str) -> ClaimLineItem | None:
        return claim.line_items.active().filter(proc_code=proc_code).first()

    def create_line_item_transactions(
        self, charge: dict, claim: Claim, next_coverage_id: str
    ) -> list[LineItemTransaction]:
        transactions = []
        if not (line_item := self.get_claim_line_item(claim, charge.get("proc_code"))):
            return transactions

        charged = Decimal(charge["charge"])
        payment = Decimal(charge["paid"])
        allowed = Decimal(charge["allowed"])
        adjustments = charge.get("adjustment", [])
        first_adjustment = adjustments[0]
        payment = LineItemTransaction(
            claim_line_item_id=line_item.id,
            charged=charged,
            payment=payment,
            allowed=allowed,
            adjustment=Decimal(first_adjustment["amount"]),
            adjustment_code=f"{first_adjustment['group']}-{first_adjustment['code']}",
            # replace with whatever logic needed for resolving remaining balance
            transfer_remaining_balance_to="patient"
            if first_adjustment["group"] == "PR"
            else next_coverage_id,
        )
        transactions.append(payment)

        additional_adjustments = adjustments[1:]
        for adj in additional_adjustments:
            transaction = LineItemTransaction(
                claim_line_item_id=line_item.id,
                adjustment=Decimal(adj["amount"]),
                adjustment_code=f"{adj['group']}-{adj['code']}",
                # replace with whatever logic needed for resolving remaining balance
                transfer_remaining_balance_to="patient"
                if adj["group"] == "PR"
                else next_coverage_id,
            )
            transactions.append(transaction)

        return transactions

    def get_claim(
        self, account_number: str, clearinghouse_claim_id: str
    ) -> Claim | None:
        return (
            Claim.objects.filter(account_number=account_number).first()
            or Claim.objects.filter(
                submissions__clearinghouse_claim_id=clearinghouse_claim_id,
            ).first()
        )

    def post_payment(
        self,
        claim_payment_info: dict,
        check_number: str,
        check_date: str,
        payer_id: str,
    ) -> Effect | None:
        account_number = claim_payment_info.get("pcn")
        clearinghouse_claim_id = claim_payment_info.get("payer_icn")
        if not (claim := self.get_claim(account_number, clearinghouse_claim_id)):
            return None
        insurance_number = claim_payment_info.get("ins_number")
        if not (coverage := claim.get_coverage_by_payer_id(payer_id, insurance_number)):
            return None

        next_coverage_id = (
            claim.coverages.active().exclude(payer_id=payer_id).first().id
        )

        line_item_transactions = []
        for c in claim_payment_info.get("charge", []):
            line_item_transactions.extend(
                self.create_line_item_transactions(c, claim, next_coverage_id)
            )

        claim_effect = ClaimEffect(claim_id=claim.id)
        return claim_effect.post_payment(
            claim_coverage_id=coverage.id,
            line_item_transactions=line_item_transactions,
            method=PaymentMethod.CHECK,
            check_date=date.fromisoformat(check_date),
            check_number=check_number,
            deposit_date=date.fromisoformat(check_date),
            payment_description="Aetna 835 payment",
            claim_description="Payment applied via 835",
        )

    def post(self) -> list[Response | Effect]:
        payment_info = self.request.json()
        check_number = payment_info.get("check_number")
        check_date = payment_info.get("paid_date")
        payer_id = payment_info.get("payerid")
        payments = [
            p
            for claim in payment_info.get("claim", [])
            if (p := self.post_payment(claim, check_number, check_date, payer_id))
        ]
        return payments + [JSONResponse({"message": "ok"})]
```

With the above plugin installed, an example call to the endpoint would look like this:

```bash

curl -X POST "http://localhost:8000/plugin-io/api/pmt/routes/post-claim-payment" \
  -H "Content-Type: application/json" \
  -H "Authorization: <api-key>" \
  -d '{
    "paid_date": "2025-11-06",
    "eraid": "23853671",
    "check_number": "397547083-1662491258",
    "paid_amount": "346.00",
    "payerid": "60054",
    "claim": [
        {
            "pcn": "124974-1",
            "payer_icn": "TST397547083",
            "total_charge": "48",
            "from_dos": "20250827",
            "pat_name_f": "ETHYL",
            "ins_name_l": "BATES",
            "total_paid": "0",
            "thru_dos": null,
            "pat_name_l": "BATES",
            "ins_number": "412098745",
            "ins_name_f": "NORMAN",
            "charge": [
                {
                    "chgid": "221043771",
                    "from_dos": "20220827",
                    "adjustment": [{"amount": "48", "group": "OA", "code": "109"}],
                    "paid": "0",
                    "allowed": "0",
                    "proc_code": "99212",
                    "charge": "48",
                    "thru_dos": null,
                    "units": "1"
                }
            ]
        },
        {
            "pcn": "21830-1",
            "payer_icn": "TST397547094",
            "total_charge": "75",
            "from_dos": "20220827",
            "pat_name_f": "MARYLOU",
            "ins_name_l": "DENNIS",
            "total_paid": "45",
            "thru_dos": null,
            "pat_name_l": "DENNIS",
            "ins_number": "223444467",
            "ins_name_f": "ROBERT",
            "charge": [
                {
                    "chgid": "221043716",
                    "from_dos": "20220827",
                    "adjustment": [
                        {"amount": "15", "group": "CO", "code": "45"},
                        {"amount": "10", "group": "PR", "code": "2"},
                        {"amount": "5", "group": "PR", "code": "3"}
                    ],
                    "paid": "45",
                    "allowed": "60",
                    "proc_code": "99213",
                    "charge": "75",
                    "thru_dos": null,
                    "units": "1"
                }
            ]
        }
    ]
}'
```

### Upsert Metadata

`upsert_metadata(key: str, value: str) → Effect`

Upserts a key-value metadata record on a claim. If a metadata record with the given key already exists for the claim, its value will be updated. Otherwise, a new metadata record will be created.

#### Parameters

| Parameter | Type  | Description               | Required |
| --------- | ----- | ------------------------- | -------- |
| `key`     | `str` | The key of the metadata   | Yes      |
| `value`   | `str` | The value of the metadata | Yes      |

#### Implementation Details

- Validates `claim_id` is provided and that the associated claim exists
- The claim-key pair is unique; upserting with an existing key will update the value rather than creating a duplicate
- If a metadata record already exists with the same claim, key, and value, no update is performed

#### Example Usage

```python
from canvas_sdk.effects import Effect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.effects.claim import ClaimEffect
from canvas_sdk.v1.data import Note


class MyHandler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.NOTE_STATE_CHANGE_EVENT_CREATED)

    def compute(self) -> list[Effect]:
        """When a note is locked, store the lock timestamp as metadata on the claim."""
        note = Note.objects.get(id=self.event.context["note_id"])
        claim = note.get_claim()
        state = self.event.context["state"]
        if state == "LKD":
            claim_effect = ClaimEffect(claim_id=claim.id)
            return [claim_effect.upsert_metadata(key="locked_at", value=str(note.modified))]
        return []
```

### Add Banner

`add_banner(key: str, narrative: str, intent: BannerAlertIntent, href: str | None = None) → Effect`

Adds a banner alert to a claim. Banner alerts are displayed in the UI to surface important information about a claim.

{% include alert.html type="warning" content="A claim banner alert belongs to the plugin that added it. Disabling the plugin hides its banners, and <a href='/sdk/canvas_cli/#canvas-uninstall'>uninstalling</a> it deletes them." %}

#### Parameters

| Parameter   | Type                                                     | Description                                    | Required |
| ----------- | -------------------------------------------------------- | ---------------------------------------------- | -------- |
| `key`       | `str`                                                    | A unique key identifying the banner alert      | Yes      |
| `narrative` | `str`                                                    | The banner text to display (max 90 characters) | Yes      |
| `intent`    | [BannerAlertIntent](#banneralertintent-enumeration-type) | The visual intent/severity of the banner       | Yes      |
| `href`      | `str`                                                    | An optional link URL for the banner            | No       |

#### BannerAlertIntent Enumeration Type

| Enum      | Value   |
| :-------- | :------ |
| `INFO`    | info    |
| `WARNING` | warning |
| `ALERT`   | alert   |

#### Implementation Details

- Validates `claim_id` is provided and that the associated claim exists
- The `narrative` field has a maximum length of 90 characters

#### Example Usage

```python
from canvas_sdk.effects import Effect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.effects.claim import ClaimEffect, BannerAlertIntent
from canvas_sdk.v1.data import Note


class MyHandler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.NOTE_STATE_CHANGE_EVENT_CREATED)

    def compute(self) -> list[Effect]:
        """When a note is unlocked, add a warning banner to the claim."""
        note = Note.objects.get(id=self.event.context["note_id"])
        claim = note.get_claim()
        state = self.event.context["state"]
        if state == "ULK":
            claim_effect = ClaimEffect(claim_id=claim.id)
            return [
                claim_effect.add_banner(
                    key="review-needed",
                    narrative="This claim needs review before resubmission.",
                    intent=BannerAlertIntent.WARNING,
                )
            ]
        return []
```

### Remove Banner

`remove_banner(key: str) → Effect`

Removes a banner alert from a claim by its key.

#### Parameters

| Parameter | Type  | Description                                  | Required |
| --------- | ----- | -------------------------------------------- | -------- |
| `key`     | `str` | The unique key of the banner alert to remove | Yes      |

#### Implementation Details

- Validates `claim_id` is provided and that the associated claim exists

#### Example Usage

```python
from canvas_sdk.effects import Effect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.effects.claim import ClaimEffect
from canvas_sdk.v1.data import Note


class MyHandler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.NOTE_STATE_CHANGE_EVENT_CREATED)

    def compute(self) -> list[Effect]:
        """When a note is locked, remove the review-needed banner from the claim."""
        note = Note.objects.get(id=self.event.context["note_id"])
        claim = note.get_claim()
        state = self.event.context["state"]
        if state == "LKD":
            claim_effect = ClaimEffect(claim_id=claim.id)
            return [claim_effect.remove_banner(key="review-needed")]
        return []
```

### Update Provider

`update_provider(billing_provider=None, provider=None, referring_provider=None, ordering_provider=None, facility=None) → Effect`

Updates provider information on a claim, including billing provider, rendering/attending provider, referring provider, ordering provider, and facility details. All parameters are optional — only the fields you provide will be updated.

#### Parameters

| Parameter            | Type                                                        | Description                                 | Required |
| -------------------- | ----------------------------------------------------------- | ------------------------------------------- | -------- |
| `billing_provider`   | [ClaimBillingProvider](#claimbillingprovider) or `None`     | Billing provider information                | No       |
| `provider`           | [ClaimProvider](#claimprovider) or `None`                   | Rendering or attending provider information | No       |
| `referring_provider` | [ClaimReferringProvider](#claimreferringprovider) or `None` | Referring provider information              | No       |
| `ordering_provider`  | [ClaimOrderingProvider](#claimorderingprovider) or `None`   | Ordering provider information               | No       |
| `facility`           | [ClaimFacility](#claimfacility) or `None`                   | Facility information                        | No       |

#### ClaimBillingProvider

| Attribute     | Type            | Description                    |
| ------------- | --------------- | ------------------------------ |
| `name`        | `str` or `None` | Provider name (max 255 chars)  |
| `phone`       | `str` or `None` | Phone number (max 15 chars)    |
| `addr1`       | `str` or `None` | Address line 1 (max 255 chars) |
| `addr2`       | `str` or `None` | Address line 2 (max 255 chars) |
| `city`        | `str` or `None` | City (max 255 chars)           |
| `state`       | `str` or `None` | State code (max 2 chars)       |
| `zip`         | `str` or `None` | ZIP code (max 255 chars)       |
| `npi`         | `str` or `None` | NPI number (max 10 chars)      |
| `tax_id`      | `str` or `None` | Tax ID (max 100 chars)         |
| `tax_id_type` | `str` or `None` | Tax ID type (max 1 char)       |
| `taxonomy`    | `str` or `None` | Taxonomy code (max 100 chars)  |
| `clia_number` | `str` or `None` | CLIA number (max 100 chars)    |

#### ClaimProvider

Represents the rendering or attending provider.

| Attribute         | Type            | Description                    |
| ----------------- | --------------- | ------------------------------ |
| `first_name`      | `str` or `None` | First name (max 255 chars)     |
| `last_name`       | `str` or `None` | Last name (max 255 chars)      |
| `middle_name`     | `str` or `None` | Middle name (max 255 chars)    |
| `npi`             | `str` or `None` | NPI number (max 10 chars)      |
| `tax_id`          | `str` or `None` | Tax ID (max 100 chars)         |
| `tax_id_type`     | `str` or `None` | Tax ID type (max 1 char)       |
| `taxonomy`        | `str` or `None` | Taxonomy code (max 100 chars)  |
| `ptan_identifier` | `str` or `None` | PTAN identifier (max 50 chars) |
| `addr1`           | `str` or `None` | Address line 1 (max 255 chars) |
| `addr2`           | `str` or `None` | Address line 2 (max 255 chars) |
| `city`            | `str` or `None` | City (max 255 chars)           |
| `state`           | `str` or `None` | State code (max 2 chars)       |
| `zip`             | `str` or `None` | ZIP code (max 255 chars)       |

#### ClaimReferringProvider

| Attribute         | Type            | Description                    |
| ----------------- | --------------- | ------------------------------ |
| `first_name`      | `str` or `None` | First name (max 255 chars)     |
| `last_name`       | `str` or `None` | Last name (max 255 chars)      |
| `middle_name`     | `str` or `None` | Middle name (max 255 chars)    |
| `npi`             | `str` or `None` | NPI number (max 10 chars)      |
| `ptan_identifier` | `str` or `None` | PTAN identifier (max 50 chars) |

#### ClaimOrderingProvider

| Attribute     | Type            | Description                 |
| ------------- | --------------- | --------------------------- |
| `first_name`  | `str` or `None` | First name (max 255 chars)  |
| `last_name`   | `str` or `None` | Last name (max 255 chars)   |
| `middle_name` | `str` or `None` | Middle name (max 255 chars) |
| `npi`         | `str` or `None` | NPI number (max 10 chars)   |

#### ClaimFacility

| Attribute        | Type             | Description                    |
| ---------------- | ---------------- | ------------------------------ |
| `name`           | `str` or `None`  | Facility name (max 255 chars)  |
| `npi`            | `str` or `None`  | NPI number (max 10 chars)      |
| `addr1`          | `str` or `None`  | Address line 1 (max 255 chars) |
| `addr2`          | `str` or `None`  | Address line 2 (max 255 chars) |
| `city`           | `str` or `None`  | City (max 255 chars)           |
| `state`          | `str` or `None`  | State code (max 2 chars)       |
| `zip`            | `str` or `None`  | ZIP code (max 255 chars)       |
| `hosp_from_date` | `date` or `None` | Hospitalization start date     |
| `hosp_to_date`   | `date` or `None` | Hospitalization end date       |

#### Implementation Details

- Validates `claim_id` is provided and that the associated claim exists
- Validates that the claim has existing provider information (i.e., the claim's provider record is populated)
- Only fields with non-`None` values are included in the update — any fields left as `None` are excluded
- Date fields (`hosp_from_date`, `hosp_to_date`) are serialized to ISO format strings

#### Example Usage

```python
from canvas_sdk.effects import Effect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.v1.data import Claim, Note, PatientFacilityAddress
from canvas_sdk.v1.data.common import AddressState
from canvas_sdk.effects.claim.claim import ClaimEffect, ClaimBillingProvider, ClaimFacility


class ClaimProviderHandler(BaseHandler):
    RESPONDS_TO = [
        EventType.Name(EventType.CLAIM_CREATED),
        EventType.Name(EventType.NOTE_STATE_CHANGE_EVENT_CREATED),
    ]

    def get_claim(self) -> Claim | None:
        if self.event.type == EventType.CLAIM_CREATED:
            return Claim.objects.get(id=self.event.target.id)

        if self.event.context["state"] not in ["LKD", "PSH", "DSC"]:
            # claim provider details can change when notes are locked, pushed, or discharged
            return None
        return Note.objects.get(self.event.target.id).get_claim()

    def get_patient_facility(self, claim) -> PatientFacilityAddress | None:
        return PatientFacilityAddress.objects.filter(
            patient=claim.note.patient, state=AddressState.ACTIVE
        ).first()

    def compute(self) -> list[Effect]:
        """When a claim is created, or note is locked/pushed/charged, update the claim's provider information."""
        if not (claim := self.get_claim()):
            return []
        if not (facility := self.get_patient_facility(claim)):
            return []

        billing = ClaimBillingProvider(
            name=facility.facility.name,
            phone=facility.facility.phone_number,
            addr1=facility.line1,
            addr2=facility.line2,
            city=facility.city,
            state=facility.state_code,
            zip=facility.postal_code,
            npi=facility.facility.npi_number,
        )
        facility = ClaimFacility(
            name=facility.facility.name,
            npi=facility.facility.npi_number,
            addr1=facility.line1,
            addr2=facility.line2,
            city=facility.city,
            state=facility.state_code,
            zip=facility.postal_code,
        )
        return [
            ClaimEffect(claim_id=claim.id).update_provider(
                billing_provider=billing, facility=facility
            )
        ]
```

### Update Supervising Provider

`update_supervising_provider(supervising_provider=None, *, staff_id=None) → Effect`

Sets the supervising provider snapshot on a claim. This snapshot is captured for billing purposes (837P loop 2310D and the printed CMS-1500 form) and remains frozen after submission.

Provide exactly one of:
- A `staff_id` to populate the snapshot from an existing Staff record (name, NPI, taxonomy, tax ID). The snapshot remains linked to the Staff record.
- A `ClaimSupervisingProvider` dataclass to specify the snapshot fields directly. This clears any Staff association.

#### Parameters

| Parameter              | Type                                                          | Description                            | Required                      |
| ---------------------- | ------------------------------------------------------------- | -------------------------------------- | ----------------------------- |
| `supervising_provider` | [ClaimSupervisingProvider](#claimsupervisingprovider) or `None` | Free-text provider snapshot            | Yes (if `staff_id` not given) |
| `staff_id`             | `str` or `None`                                               | Staff identifier to populate from      | Yes (if `supervising_provider` not given) |

#### ClaimSupervisingProvider

The `ClaimSupervisingProvider` dataclass represents a supervising provider's identifying information for billing purposes.

| Attribute     | Type            | Description                   |
| ------------- | --------------- | ----------------------------- |
| `first_name`  | `str` or `None` | First name (max 255 chars)    |
| `last_name`   | `str` or `None` | Last name (max 255 chars)     |
| `middle_name` | `str` or `None` | Middle name (max 255 chars)   |
| `npi`         | `str` or `None` | NPI number (max 10 chars)     |
| `taxonomy`    | `str` or `None` | Taxonomy code (max 100 chars) |
| `tax_id`      | `str` or `None` | Tax ID (max 100 chars)        |
| `tax_id_type` | `str` or `None` | Tax ID type (max 1 char)      |

#### Implementation Details

- Validates `claim_id` is provided and that the associated claim exists
- Validates that exactly one of `staff_id` or `supervising_provider` is provided
- If `staff_id` is provided, validates that the Staff record exists

#### Example Usage

Using a Staff record:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.effects.claim import ClaimEffect
from canvas_sdk.v1.data import Note


class SupervisingProviderHandler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.NOTE_STATE_CHANGE_EVENT_CREATED)

    def compute(self) -> list[Effect]:
        """When a note is locked, set the supervising provider from the note's supervising provider."""
        note = Note.objects.get(id=self.event.context["note_id"])
        claim = note.get_claim()
        state = self.event.context["state"]
        if state == "LKD" and note.supervising_provider:
            claim_effect = ClaimEffect(claim_id=claim.id)
            return [claim_effect.update_supervising_provider(staff_id=str(note.supervising_provider.id))]
        return []
```

Using free-text provider information:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.effects.claim import ClaimEffect, ClaimSupervisingProvider
from canvas_sdk.v1.data import Note


class SupervisingProviderHandler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.NOTE_STATE_CHANGE_EVENT_CREATED)

    def compute(self) -> list[Effect]:
        """When a note is locked, set a custom supervising provider on the claim."""
        note = Note.objects.get(id=self.event.context["note_id"])
        claim = note.get_claim()
        state = self.event.context["state"]
        if state == "LKD":
            claim_effect = ClaimEffect(claim_id=claim.id)
            return [
                claim_effect.update_supervising_provider(
                    ClaimSupervisingProvider(
                        first_name="Jane",
                        last_name="Doe",
                        npi="1234567890",
                        taxonomy="207Q00000X",
                    )
                )
            ]
        return []
```

### Set Incident To

`set_incident_to(value: bool) → Effect`

Sets the `incident_to` billing flag for Medicare incident-to billing. When set to `True`, the claim's rendering provider fields (name, NPI, taxonomy) are automatically replaced with the supervising provider's details.

#### Parameters

| Parameter | Type   | Description                                              | Required |
| --------- | ------ | -------------------------------------------------------- | -------- |
| `value`   | `bool` | Whether the claim is billed incident-to the supervising physician | Yes      |

#### How Incident-To Billing Works

When a claim is marked as incident-to:

1. **Automatic rendering provider swap**: The rendering provider fields (first name, last name, middle name, NPI, and taxonomy) are replaced with the supervising provider's values. This swap happens immediately when `incident_to` is set to `True`, not at claim submission.

2. **Billing provider unchanged**: The billing provider information (NM1*85 on the 837P) remains unchanged. Only the rendering provider (NM1*82 / Box 24J) is affected.

3. **Frozen after submission**: Once a claim has been submitted to the clearinghouse, the rendering provider swap no longer occurs even if incident-to settings change.

4. **Re-sync on supervising provider change**: If the supervising provider is updated on an incident-to claim, the rendering provider fields are automatically re-synced to match the new supervising provider.

#### Printed CMS-1500 Form

The supervising provider appears on the printed CMS-1500 (HCFA) form differently depending on whether the claim is marked incident-to:

| Scenario | Box 24J (Rendering NPI) | Box 17 (Referring/Supervising Provider) |
| -------- | ----------------------- | --------------------------------------- |
| **Incident-to claim** | Supervising provider's NPI (via the automatic rendering swap) | Not populated for supervising—the provider already appears in Box 24J |
| **Non-incident-to claim with supervising provider** | Original rendering provider's NPI | Supervising provider with **DQ** qualifier (if no referring or ordering provider exists) |

For non-incident-to claims with a supervising provider who has a valid NPI and no referring or ordering provider, the printed form populates Box 17 with the supervising provider's name, Box 17a with the "DQ" (supervising physician) qualifier, and Box 17b with the supervising provider's NPI.

Box 17 follows a priority order: referring provider (DN) takes precedence over ordering provider (DK), which takes precedence over supervising provider (DQ). The supervising provider only appears in Box 17 when no referring or ordering provider is present.

#### Claim Errors

The following errors prevent claim submission when incident-to is enabled:

| Error | Description | Solution |
| ----- | ----------- | -------- |
| Missing supervising provider | The claim is marked incident-to but has no supervising provider with an NPI. | Add a supervising provider with a valid NPI, or disable incident-to. |
| Supervising provider same as rendering | The supervising provider is the same as the note's original rendering provider. | Set the supervising provider to a different physician, or disable incident-to. |

#### Claim Warnings

The following warnings are displayed for incident-to claims but do not prevent submission:

| Warning | Description | Guidance |
| ------- | ----------- | -------- |
| Non-office place of service | The place of service is not office (11). Incident-to billing is generally not valid in facility settings per 42 CFR 410.26. | Confirm the place of service is correct, or disable incident-to if it does not apply. |
| Non-Medicare payer | The payer is not Medicare. Incident-to rules are a Medicare policy; coverage varies by commercial payer. | Confirm the payer accepts incident-to billing, or disable incident-to if it does not apply. |

#### Implementation Details

- Validates `claim_id` is provided and that the associated claim exists
- The rendering provider swap requires a valid supervising provider with an NPI
- The swap is skipped if the supervising provider's NPI is missing or invalid

#### Example Usage

```python
from canvas_sdk.effects import Effect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.effects.claim import ClaimEffect
from canvas_sdk.v1.data import Note


class IncidentToHandler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.CLAIM_SUPERVISING_PROVIDER_CHANGED)

    def compute(self) -> list[Effect]:
        """When a supervising provider is set on a claim, enable incident-to billing."""
        claim_id = self.event.target.id
        claim_effect = ClaimEffect(claim_id=claim_id)
        return [claim_effect.set_incident_to(True)]
```

### Assign

`assign(*, assignee_id: str | None = None, team_id: str | UUID | None = None) → Effect`

Assigns a claim to a staff member or a team, so the claim has an owner responsible for working it. A claim has one owner at a time: assigning a staff member removes any team assignment, and assigning a team removes any staff assignment. Calling `assign()` with neither parameter clears the assignment, the same as [`unassign()`](#unassign).

When the assignment changes, Canvas emits the [`CLAIM_ASSIGNEE_CHANGED`](/sdk/events/#claims) event. To read the current owner, use the claim's [`assignee` and `team`](/sdk/data-claim/#claim) attributes.

#### Parameters

| Parameter     | Type            | Description                                                         | Required |
| ------------- | --------------- | ------------------------------------------------------------------- | -------- |
| `assignee_id` | `str` or `None` | The `id` of the [Staff](/sdk/data-staff/#staff) member to assign    | No       |
| `team_id`     | `UUID`, `str`, or `None` | The `id` of the [Team](/sdk/data-team/#team) to assign     | No       |

#### Implementation Details

- Pass `assignee_id` to assign a staff member, or `team_id` to assign a team, but not both in the same call.
- Reassigning a claim replaces its current owner.

#### Example Usage

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.claim import ClaimEffect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.v1.data import Team


class AssignNewClaimsHandler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.CLAIM_CREATED)

    def compute(self) -> list[Effect]:
        """Assign each new claim to the billing team."""
        team = Team.objects.filter(name="Billing").first()
        if not team:
            return []
        claim_effect = ClaimEffect(claim_id=self.event.target.id)
        return [claim_effect.assign(team_id=str(team.id))]
```

To assign a staff member instead, pass their `id` as `assignee_id`:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.claim import ClaimEffect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.v1.data import Note


class AssignClaimToProviderHandler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.NOTE_STATE_CHANGE_EVENT_CREATED)

    def compute(self) -> list[Effect]:
        """When a note is locked, assign its claim to the note's provider."""
        if self.event.context["state"] != "LKD":
            return []
        note = Note.objects.get(id=self.event.context["note_id"])
        claim = note.get_claim()
        if not claim or not note.provider:
            return []
        claim_effect = ClaimEffect(claim_id=claim.id)
        return [claim_effect.assign(assignee_id=str(note.provider.id))]
```

### Unassign

`unassign() → Effect`

Clears a claim's assignment, whether the claim is assigned to a staff member or a team. Like [`assign()`](#assign), it emits the [`CLAIM_ASSIGNEE_CHANGED`](/sdk/events/#claims) event when the assignment changes.

#### Example Usage

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.claim import ClaimEffect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.v1.data.claim import ClaimQueue, ClaimQueues


class UnassignSettledClaimsHandler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.CLAIM_QUEUE_MOVED)

    def compute(self) -> list[Effect]:
        """Clear the owner when a claim reaches the Zero Balance queue."""
        queue = ClaimQueue.objects.get(id=self.event.context["queue_entered"]["id"])
        if queue.queue_sort_ordering != ClaimQueues.ZERO_BALANCE:
            return []
        claim_effect = ClaimEffect(claim_id=self.event.target.id)
        return [claim_effect.unassign()]
```

---

## UpdateClaimLineItem

The `UpdateClaimLineItem` effect allows you to update the `charge`, the NDC values, and the `linked_diagnosis_codes` on a specified claim line item.

Build an `UpdateClaimLineItem` with the attributes below, then return its `apply()` from your handler.

### Methods

#### apply() → Effect

Updates the claim line item.

- Validates `claim_line_item_id` is provided and that the associated claim line item exists
- If `linked_diagnosis_codes` is provided, validates that all [ClaimLineItemDiagnosisCode](/sdk/data-claim/#claimlineitemdiagnosiscode) IDs correspond to existing diagnosis codes on the claim line item
- The `linked_diagnosis_codes` list represents the complete set of diagnosis codes that will be linked to the claim line item when the effect is applied. Any diagnosis codes not included in this list will be unlinked. If you wish to add a new code to the existing linked codes, you must first retrieve the current list and include all codes you want to remain linked: `list(claim_line_item.diagnosis_codes.filter(linked=True).values_list("id", flat=True)) + [new_code_id]`

#### NDC values

- `ndc_code` can be hyphenated (4-4-2, 5-3-2, 5-4-1, or 5-4-2 digits) or 11 digits with no hyphens. It is saved as 11 digits. A 10-digit NDC with no hyphens is refused, because nothing says which segment is short.
- `ndc_dosage` and `ndc_measure` are checked when the effect is created, so a wrong type, a dosage of 0, or a unit that isn't an `NDCMeasure` value raises a `ValidationError` in the plugin. Units are case-sensitive: `ML` is accepted and `mL` is not.
- `ndc_code` is checked when Canvas applies the effect. If it is refused, none of the effect's changes are saved, and the plugin's logs give the reason.
- A value left as `None` is not changed.
- The values stay on the claim line item when the note is locked again.

### Attributes

| Attribute                | Type                | Description                                                                                                          | Required |
| ------------------------ | ------------------- | -------------------------------------------------------------------------------------------------------------------- | -------- |
| `claim_line_item_id`     | `UUID` or `str`     | Identifier for the claim line item                                                                                   | Yes      |
| `charge`                 | `float`             | The charge amount to update on the claim line item                                                                   | No       |
| `ndc_code`               | `str`               | NDC of the drug product billed, hyphenated or 11 digits                                                              | No       |
| `ndc_dosage`             | `Decimal`           | Quantity of the drug billed, above 0 and with at most 15 digits                                                      | No       |
| `ndc_measure`            | `NDCMeasure` or `str`| Unit of `ndc_dosage`: an [NDCMeasure](#ndcmeasure) or its value, such as `ML`                                        | No       |
| `linked_diagnosis_codes` | `list[UUID or str]` | List of [ClaimLineItemDiagnosisCode](/sdk/data-claim/#claimlineitemdiagnosiscode) IDs to link to the claim line item | No       |

#### NDCMeasure

`from canvas_sdk.effects.claim_line_item import NDCMeasure`

| Enum                 | Value |
| -------------------- | ----- |
| `MILLILITER`         | `ML`  |
| `UNIT`               | `UN`  |
| `GRAM`               | `GR`  |
| `INTERNATIONAL_UNIT` | `F2`  |
| `MILLIGRAM`          | `ME`  |

### Example Usage

Updating charge amount.

```python
from canvas_sdk.effects import Effect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.v1.data import Note, ClaimLineItem
from canvas_sdk.effects.claim_line_item import UpdateClaimLineItem


class MyHandler(BaseHandler):
    """When a note is unlocked, update the associated claim's line items to have a charge of $0.00.
    When a note is locked, update the associated claim's line items to have a charge of $500.00."""
    RESPONDS_TO = EventType.Name(EventType.NOTE_STATE_CHANGE_EVENT_CREATED)

    def get_line_items(self) -> ClaimLineItem:
        note = Note.objects.get(id=self.event.context["note_id"])
        claim = note.get_claim()
        return claim.get_active_claim_line_items()

    def update_charge(self, id: str, charge: float) -> Effect:
        return UpdateClaimLineItem(claim_line_item_id=id, charge=charge).apply()

    def update_all_items(self, charge: float) -> list[Effect]:
        return [self.update_charge(line_item.id, charge) for line_item in self.get_line_items()]

    def compute(self) -> list[Effect]:
        if self.event.context["state"] == "ULK":
            return self.update_all_items(0.00)
        if self.event.context["state"] == "LKD":
            return self.update_all_items(500.00)
        return []
```

Setting the NDC values.

```python?partial=true
from decimal import Decimal

from canvas_sdk.effects.claim_line_item import NDCMeasure, UpdateClaimLineItem

UpdateClaimLineItem(
    claim_line_item_id=claim_line_item.id,
    ndc_code="00006-4047-41",
    ndc_dosage=Decimal("1.5"),
    ndc_measure=NDCMeasure.MILLILITER,
).apply()
```

Linking and un-linking diagnosis codes.

```python
from canvas_sdk.effects import Effect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.v1.data import Note, ClaimLineItem
from canvas_sdk.effects.claim_line_item import UpdateClaimLineItem


class MyHandler(BaseHandler):
    RESPONDS_TO = [
        EventType.Name(EventType.NOTE_STATE_CHANGE_EVENT_CREATED),
    ]

    def compute(self) -> list[Effect]:
        effects = []
        note = Note.objects.get(id=self.event.context["note_id"])
        if not (claim := note.get_claim()):
            return effects

        state = self.event.context["state"]
        if state == "PSH":
            # only link proc codes starting with "99" to diag codes starting with "I"
            items = claim.line_items.filter(proc_code__startswith="99")
            return self.generate_effects(items, self.get_diags_that_start_with_I)
        if state == "LKD":
            # link all proc codes to all diag codes
            items = claim.line_items.all()
            return self.generate_effects(items, self.get_all_diags)
        if state == "ULK":
            # unlink proc codes starting with "99" from diag codes starting with "I"
            items = claim.line_items.filter(proc_code__startswith="99")
            return self.generate_effects(items, self.get_diags_that_dont_start_with_I)
        if state == "DLT":
            # unlink all proc codes from all diag codes
            items = claim.line_items.all()
            return self.generate_effects(items, self.get_no_diags)

        return effects

    def get_diags_that_start_with_I(self, item: ClaimLineItem) -> list[str]:
        return list(
            item.diagnosis_codes.filter(code__startswith="I").values_list(
                "id", flat=True
            )
        )

    def get_diags_that_dont_start_with_I(self, item: ClaimLineItem) -> list[str]:
        return list(
            item.diagnosis_codes.exclude(code__startswith="I").values_list(
                "id", flat=True
            )
        )

    def get_all_diags(self, item: ClaimLineItem) -> list[str]:
        return list(item.diagnosis_codes.values_list("id", flat=True))

    def get_no_diags(self, item: ClaimLineItem) -> list[str]:
        return []

    def generate_effects(self, items, get_diag_ids) -> list[Effect]:
        return [
            UpdateClaimLineItem(
                claim_line_item_id=item.id, linked_diagnosis_codes=get_diag_ids(item)
            ).apply()
            for item in items
        ]
```

<br/>
<br/>
<br/>
