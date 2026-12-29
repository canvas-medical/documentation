---
title: "Posting"
slug: "data-posting"
excerpt: "Canvas SDK Posting and related models"
hidden: false
---

## Introduction

This module defines models related to payments and postings associated with healthcare claims.

## Basic usage

To retrieve a posting by ID:

```python
from canvas_sdk.v1.data.posting import BasePosting

posting = BasePosting.objects.get(dbid=1234)
```

To retrieve all active postings for a given claim:

```python
from canvas_sdk.v1.data.claim import Claim

claim = Claim.objects.get(id="<uuid>")
claim_postings = claim.postings.active()
```

Payments, adjustments, and transfers each record the claim line item the amount was posted to. To find the charge behind a payment, go through its claim line item:

```python
from canvas_sdk.v1.data import NewLineItemPayment

payment = NewLineItemPayment.objects.select_related("claim_line_item").get(dbid=1234)
claim_line_item = payment.claim_line_item
print(claim_line_item.proc_code)

# None when the claim line item has no billing line item
charge = claim_line_item.billing_line_item
```

On a remit, each coverage posting also records the amount the payer allowed on each claim line item and the remark codes the payer sent with it:

```python
from canvas_sdk.v1.data import CoveragePosting

posting = CoveragePosting.objects.get(dbid=1234)

for allowed in posting.lineitemalloweds.active():
    print(allowed.claim_line_item.proc_code, allowed.amount)

for remark in posting.remark_codes.all():
    print(remark.claim_line_item.proc_code, remark.remark_code)
```

{% include alert.html type="warning" content="<b>Deprecation Notice:</b> The <code>billing_line_item</code> attribute on <code>NewLineItemPayment</code>, <code>NewLineItemAdjustment</code>, and <code>LineItemTransfer</code> is deprecated. It can return an unrelated charge, because the stored ID belongs to a claim line item, not a billing line item. Use <code>claim_line_item.billing_line_item</code> instead. <code>billing_line_item_id</code> holds the same claim line item ID as <code>claim_line_item_id</code>." %}

To see the [card charges](#creditcardcharge) behind a [payment collection](#paymentcollection), and whether each one went through:

```python
from canvas_sdk.v1.data import CreditCardChargeState, PaymentCollection

collection = PaymentCollection.objects.get(id="f47ac10b-58cc-4372-a567-0e02b2c3d479")

for charge in collection.credit_card_charges.select_related("payment_method"):
    card = charge.payment_method
    last_four = card.card_last_four_digits if card else None
    print(charge.state, charge.provider, last_four)

failed = collection.credit_card_charges.filter(state=CreditCardChargeState.FAILED)
```

## Card refunds

A [CardRefund](#cardrefund) records a refund of a [card charge](#creditcardcharge) back to the card, sent to the charge's payment provider. Its [scope](#cardrefundscope) says whether it refunds what the charge paid on one claim or everything left on the charge.

To list the refunds made on a claim, and the card each one went back to:

```python
from canvas_sdk.v1.data import CardRefundStatus, Claim

claim = Claim.objects.get(id="b2c3d4e5-f6a7-4b8c-9d0e-1f2a3b4c5d6e")

for refund in claim.card_refunds.select_related("credit_card_charge"):
    charge = refund.credit_card_charge
    print(refund.amount, refund.reason, refund.status, charge.card_brand, charge.card_last4)

succeeded = claim.card_refunds.filter(status=CardRefundStatus.SUCCEEDED)
```

A whole-payment refund has no claim, so `claim.card_refunds` leaves it out. To get every refund of a charge, whatever its scope, start from the charge. A refund's `claims` lists the claims it took money back from:

```python
from canvas_sdk.v1.data import CreditCardCharge

charge = CreditCardCharge.objects.get(id="c3d4e5f6-a7b8-4c9d-8e1f-2a3b4c5d6e7f")
print(charge.card_brand, charge.card_last4)

for refund in charge.refunds.all():
    print(refund.scope, refund.amount, refund.status, refund.succeeded_at)
    for claim in refund.claims:
        print(claim.id)
```

What `claims` holds depends on whether the refund has posted:

- Once it has posted, the claim of each of its postings, each claim once. Claims stay listed after a bank returns the refund and Canvas enters its postings in error.
- Before that, the refund's `claim` for a `claim` refund. A `whole_payment` refund lists no claims until it posts, because Canvas doesn't know yet how it splits across claims.

Once the provider accepts a refund, Canvas posts it as a negative patient payment on each claim it refunds. Those postings and the refund's receipt belong to the refund's own [PaymentCollection](#paymentcollection), whose `total_collected` is negative. Until then, the refund's `payment_collection` is `None`.

To tell whether a collection is a refund's own, read its `card_refund` and catch `CardRefund.DoesNotExist`, which it raises instead of returning `None`:

```python
from canvas_sdk.v1.data import CardRefund, PaymentCollection

collection = PaymentCollection.objects.get(id="d4e5f6a7-b8c9-4d0e-9f1a-2b3c4d5e6f7a")

try:
    refund = collection.card_refund
except CardRefund.DoesNotExist:
    refund = None
```

A bank can still return a refund for up to 30 days after it succeeds. Canvas then sets the refund's `status` to `failed` or `canceled` and enters its postings and receipt in error, but `payment_collection` stays set. To count only refunds that went through, filter on `status`, not on `payment_collection`.

## Remits

A remit is a payer's payment and explanation for one or more claims. Canvas stores each one as a [BaseRemittanceAdvice](#baseremittanceadvice), which is either an [ElectronicRemittanceAdvice](#electronicremittanceadvice) received from a clearinghouse or a [ManualRemittanceAdvice](#manualremittanceadvice) posted by hand. Query the subtype to get only one kind, along with its own fields:

```python
from canvas_sdk.v1.data import ElectronicRemittanceAdvice

for era in ElectronicRemittanceAdvice.objects.filter(payer_name="Acme Health"):
    print(era.era_id, era.received_time, era.total_paid)
```

A remit lists the claims it covers in `claims`, and a claim lists its remits in `remits`. The file a remit was posted from is a [NewRemittanceDocument](#newremittancedocument), reached through the remit's `document`:

```python
from canvas_sdk.v1.data import BaseRemittanceAdvice, NewRemittanceDocument

remit = BaseRemittanceAdvice.objects.get(id="d2194110-5c9a-4842-8733-ef09ea5ead11")
claims = remit.claims.all()

try:
    # Presigned S3 URL to the remit file, or None if there is no file
    url = remit.document.document_url
except NewRemittanceDocument.DoesNotExist:
    url = None
```

## Attributes

### BasePosting

Base model for aggregating multiple line item-level transactions (payments, adjustments, transfers) associated with a claim.

| Field Name                         | Type                                    | Description                              |
|------------------------------------|-----------------------------------------|------------------------------------------|
| dbid                               | Integer                                 |                                          |
| corrected\_posting                 | BasePosting                             |                                          |
| claim                              | [Claim](/sdk/data-claim/#claim)         |                                          |
| payment\_collection                | [PaymentCollection](#paymentcollection) |                                          |
| description                        | String                                  |                                          |
| entered\_in\_error                 | [CanvasUser](/sdk/data-canvasuser/)     |                                          |
| created                            | DateTime                                |                                          |
| modified                           | DateTime                                |                                          |
| correction\_postings               | QuerySet[[BasePosting](#baseposting)]   |                                          |
| lineitemalloweds                   | QuerySet[[LineItemAllowed](#lineitemallowed)] | Allowed amounts per claim line item |
| paid\_amount                       | Decimal (computed)                      | Total paid                               |
| contractual\_adjusted\_amount      | Decimal (computed)                      | Adjustments marked as write-offs         |
| non\_write\_off\_adjusted\_amount  | Decimal (computed)                      | Non-write-off adjustments                |
| transferred\_amount                | Decimal (computed)                      | Total transferred                        |
| transferred\_to\_patient\_amount   | Decimal (computed)                      | Portion transferred to the patient       |
| transferred\_to\_coverage\_amount  | Decimal (computed)                      | Portion transferred to another coverage  |
| adjusted\_and\_transferred\_amount | Decimal (computed)                      | Combined adjusted and transferred amount |
| posted\_amount                     | Decimal (computed)                      | Total of payments and write-offs         |

### CoveragePosting

Represents an insurance payment or adjustment associated with a claim's coverage.

| Field Name         | Type                                            |
|--------------------|-------------------------------------------------|
| remittance         | [BaseRemittanceAdvice](#baseremittanceadvice)   |
| claim\_coverage    | [ClaimCoverage](/sdk/data-claim/#claimcoverage) |
| crossover\_carrier | String                                          |
| crossover\_id      | String                                          |
| payer\_icn         | String                                          |
| position\_in\_era  | Integer                                         |
| remark\_codes      | QuerySet[[RemarkCode](#remarkcode)]             |

### PatientPosting

Represents patient-side payments or adjustments, including links to copays or patient-level discounts.

| Field Name         | Type                                          | Description               |
|--------------------|-----------------------------------------------|---------------------------|
| claim\_patient     | [ClaimPatient](/sdk/data-claim/#claimpatient) |                           |
| patient\_payment   | [BulkPatientPosting](#bulkpatientposting)     |                           |
| copay              | [BulkPatientPosting](#bulkpatientposting)     |                           |
| discounted\_amount | Decimal (computed)                            | Discount applied          |
| charges\_amount    | Decimal (computed)                            | Discount plus paid amount |

### BulkPatientPosting

 Aggregates bulk patient payments on multiple claims.

| Field Name            | Type                                        | Description               |
|-----------------------|---------------------------------------------|---------------------------|
| id                    | UUID                                        |                           |
| dbid                  | Integer                                     |                           |
| payment\_collection   | [PaymentCollection](#paymentcollection)     |                           |
| total\_paid           | Decimal                                     |                           |
| created               | DateTime                                    |                           |
| modified              | DateTime                                    |                           |
| discount              | [Discount](#discount)                       |                           |
| payer                 | [Patient](/sdk/data-patient/)               |                           |
| postings              | QuerySet[[PatientPosting](#patientposting)] |                           |
| copays                | QuerySet[[PatientPosting](#patientposting)] |                           |
| total\_posted\_amount | Decimal (computed)                          | Sum of all posted amounts |
| discounted\_amount    | Decimal (computed)                          | Sum of discounted amounts |

### BaseRemittanceAdvice

Represents shared data for both electronic and manual remittance advice.

| Field Name            | Type                                          | Description               |
|-----------------------|-----------------------------------------------|---------------------------|
| id                    | UUID                                          |                           |
| dbid                  | Integer                                       |                           |
| payment\_collection   | [PaymentCollection](#paymentcollection)       |                           |
| total\_paid           | Decimal                                       |                           |
| created               | DateTime                                      |                           |
| modified              | DateTime                                      |                           |
| transactor            | [Transactor](/sdk/data-coverage/#transactor)  |                           |
| era\_id               | String                                        |                           |
| claims                | QuerySet[[Claim](/sdk/data-claim/#claim)]     | Claims the remit covers, including claims whose remit processing was skipped |
| postings              | QuerySet[[CoveragePosting](#coverageposting)] |                           |
| document              | [NewRemittanceDocument](#newremittancedocument) | File the remit was posted from |
| total\_posted\_amount | Decimal (computed)                            | Sum of all posted amounts |

### ElectronicRemittanceAdvice

An electronic remit (ERA) received from a clearinghouse. It has every [BaseRemittanceAdvice](#baseremittanceadvice) field, plus:

| Field Name     | Type     |
|----------------|----------|
| check\_type    | String   |
| payer\_name    | String   |
| provider\_name | String   |
| provider\_npi  | String   |
| download\_date | Date     |
| received\_time | DateTime |

### ManualRemittanceAdvice

A remit posted by hand. It has the [BaseRemittanceAdvice](#baseremittanceadvice) fields and no others.

### BaseRemittanceAdviceClaim

Links a remit to a claim it covers. Read the link through `remit.claims` or `claim.remits` rather than querying this model.

```python
from canvas_sdk.v1.data import Claim

claim = Claim.objects.get(id="9d2e0f58-338b-11ec-8d3d-0242ac130003")
remits = claim.remits.all()
```

| Field Name | Type                                          |
|------------|-----------------------------------------------|
| dbid       | Integer                                       |
| remittance | [BaseRemittanceAdvice](#baseremittanceadvice) |
| claim      | [Claim](/sdk/data-claim/#claim)               |

### NewRemittanceDocument

The file a manual or electronic remit was posted from.

| Field Name         | Type                                          | Description                                          |
|--------------------|-----------------------------------------------|------------------------------------------------------|
| dbid               | Integer                                       |                                                      |
| remittance         | [BaseRemittanceAdvice](#baseremittanceadvice) |                                                      |
| document           | File (S3 key)                                 |                                                      |
| document\_url      | String (computed)                             | Presigned URL for the file, or `None` when unset     |
| originator         | [CanvasUser](/sdk/data-canvasuser/)           |                                                      |
| committer          | [CanvasUser](/sdk/data-canvasuser/)           |                                                      |
| entered\_in\_error | [CanvasUser](/sdk/data-canvasuser/)           |                                                      |
| created            | DateTime                                      |                                                      |
| modified           | DateTime                                      |                                                      |

### PaymentCollection

Captures metadata about the method and details of a collected payment.

| Field Name       | Type                              | Description |
|------------------|-----------------------------------|-------------|
| id               | UUID                              | |
| dbid             | Integer                           | |
| total\_collected | Decimal                           | |
| method           | [PostingMethods](#postingmethods) | |
| check\_number    | String                            | |
| check\_date      | Date                              | |
| deposit\_date    | Date                              | |
| description      | String                            | |
| created          | DateTime                          | |
| modified         | DateTime                          | |
| postings         | QuerySet[[BasePosting](#baseposting)] | |
| receipt          | [Receipt](/sdk/data-receipt/#receipt) | |
| credit\_card\_charges | QuerySet[[CreditCardCharge](#creditcardcharge)] | |
| card\_refund     | [CardRefund](#cardrefund)         | The refund this collection belongs to. Raises `CardRefund.DoesNotExist` on a collection that isn't a refund's |

### CreditCardCharge

A card charge made through a payment provider for a payment collection. Deleted charges aren't returned.

| Field Name           | Type                                                  | Description |
|----------------------|-------------------------------------------------------|-------------|
| id                   | UUID                                                  | |
| dbid                 | Integer                                               | |
| created              | DateTime                                              | |
| modified             | DateTime                                              | |
| payment\_collection  | [PaymentCollection](#paymentcollection)               | |
| payment\_method      | [PaymentCard](/sdk/data-payment-card/#paymentcard)    | The card charged, or `None` when the card has since been removed |
| state                | [CreditCardChargeState](#creditcardchargestate)       | Defaults to `Pending` |
| provider             | String                                                | The payment provider, for example `stripe` |
| card\_brand          | String                                                | The brand of the card charged, for example `visa`. On a charge made before Canvas saved the card, blank until a refund of the charge is submitted. Such a charge stays blank when it is a Stripe charge from before March 2025 or isn't in the `Charged` [state](#creditcardchargestate). Always blank on a charge made through a [custom payment processor](/sdk/handlers-payment-processors/) |
| card\_last4          | String                                                | The last four digits of the card charged. Blank when `card_brand` is |
| originator           | [CanvasUser](/sdk/data-canvasuser/#user)                   | |
| editors              | Integer[]                                             | The `dbid` of each [CanvasUser](/sdk/data-canvasuser/#user) who edited the charge |
| committer            | [CanvasUser](/sdk/data-canvasuser/#user)                   | |
| entered\_in\_error   | [CanvasUser](/sdk/data-canvasuser/#user)                   | |
| deleted              | Boolean                                               | |
| refunds              | QuerySet[[CardRefund](#cardrefund)]                   | Refunds of the charge |

### CardRefund

A refund of a [card charge](#creditcardcharge), sent to the charge's payment provider. Deleted refunds aren't returned.

| Field Name           | Type                                                  | Description |
|----------------------|-------------------------------------------------------|-------------|
| id                   | UUID                                                  | |
| dbid                 | Integer                                               | |
| created              | DateTime                                              | |
| modified             | DateTime                                              | |
| credit\_card\_charge | [CreditCardCharge](#creditcardcharge)                 | The charge refunded |
| payment\_collection  | [PaymentCollection](#paymentcollection)               | The refund's own negative collection, which holds its postings and receipt. `None` until the provider accepts the refund |
| scope                | [CardRefundScope](#cardrefundscope)                   | |
| claim                | [Claim](/sdk/data-claim/#claim)                       | The claim refunded, or `None` for a `whole_payment` refund |
| claims               | QuerySet[[Claim](/sdk/data-claim/#claim)] (computed)  | The claims the refund took money back from. Empty for a `whole_payment` refund that hasn't posted |
| amount               | Decimal                                               | The amount refunded, as a positive number |
| reason               | String                                                | `requested_by_patient`, `duplicate`, or `fraudulent` |
| note                 | String                                                | Blank when no note was entered |
| status               | [CardRefundStatus](#cardrefundstatus)                 | Defaults to `submitting` |
| provider             | String                                                | The payment provider, for example `stripe` |
| failure\_reason      | String                                                | Why a `failed` or `canceled` refund didn't go through, otherwise blank. A message for staff when the provider declined the refund. The provider's code, such as `lost_or_stolen_card`, when the card's bank returned a refund the provider had accepted |
| plugin\_name         | String                                                | The plugin that made the refund, or `None` when it was made in Canvas |
| succeeded\_at        | DateTime                                              | When the refund succeeded, or `None` |
| originator           | [CanvasUser](/sdk/data-canvasuser/#user)              | Who started the refund. Canvas when a plugin refunded with no person behind it |
| committer            | [CanvasUser](/sdk/data-canvasuser/#user)              | |
| entered\_in\_error   | [CanvasUser](/sdk/data-canvasuser/#user)              | |
| deleted              | Boolean                                               | |

### NewLineItemPayment

Represents a payment applied to a claim line item.

| Field Name          | Type                                            |
|---------------------|-------------------------------------------------|
| dbid                | Integer                                         |
| posting             | [BasePosting](#baseposting)                     |
| billing\_line\_item | [BillingLineItem](/sdk/data-billing-line-item/) (deprecated) |
| claim\_line\_item   | [ClaimLineItem](/sdk/data-claim/#claimlineitem) |
| amount              | Decimal                                         |
| charged             | Decimal                                         |
| entered\_in\_error  | [CanvasUser](/sdk/data-canvasuser/)             |
| created             | DateTime                                        |
| modified            | DateTime                                        |

### NewLineItemAdjustment

Represents an adjustment applied to a claim line item.

| Field Name                       | Type                                            |
|----------------------------------|-------------------------------------------------|
| dbid                             | Integer                                         |
| posting                          | [BasePosting](#baseposting)                     |
| billing\_line\_item              | [BillingLineItem](/sdk/data-billing-line-item/) (deprecated) |
| claim\_line\_item                | [ClaimLineItem](/sdk/data-claim/#claimlineitem) |
| amount                           | Decimal                                         |
| code                             | String                                          |
| group                            | String                                          |
| deviated\_from\_posting\_ruleset | Boolean                                         |
| write\_off                       | Boolean                                         |
| entered\_in\_error               | [CanvasUser](/sdk/data-canvasuser/)             |
| created                          | DateTime                                        |
| modified                         | DateTime                                        |

### LineItemTransfer

Represents a transfer of a claim line item balance to another coverage or patient.

| Field Name                       | Type                                            |
|----------------------------------|-------------------------------------------------|
| dbid                             | Integer                                         |
| posting                          | [BasePosting](#baseposting)                     |
| billing\_line\_item              | [BillingLineItem](/sdk/data-billing-line-item/) (deprecated) |
| claim\_line\_item                | [ClaimLineItem](/sdk/data-claim/#claimlineitem) |
| amount                           | Decimal                                         |
| code                             | String                                          |
| group                            | String                                          |
| deviated\_from\_posting\_ruleset | Boolean                                         |
| transfer\_to                     | [ClaimCoverage](/sdk/data-claim/#claimcoverage) |
| transfer\_to\_patient            | Boolean                                         |
| entered\_in\_error               | [CanvasUser](/sdk/data-canvasuser/)             |
| created                          | DateTime                                        |
| modified                         | DateTime                                        |

### LineItemAllowed

Represents the amount a payer allowed on a claim line item. Call `active()` to leave out amounts entered in error.

| Field Name          | Type                                            |
|---------------------|-------------------------------------------------|
| dbid                | Integer                                         |
| posting             | [BasePosting](#baseposting)                     |
| billing\_line\_item | [BillingLineItem](/sdk/data-billing-line-item/) (deprecated) |
| claim\_line\_item   | [ClaimLineItem](/sdk/data-claim/#claimlineitem) |
| amount              | Decimal                                         |
| entered\_in\_error  | [CanvasUser](/sdk/data-canvasuser/)             |
| created             | DateTime                                        |
| modified            | DateTime                                        |

### RemarkCode

Represents a remark code a payer sent in an 835 remit for a claim line item on a coverage posting.

`remark_code` holds the code exactly as the payer sent it. Payers send codes from the X12 [Remittance Advice Remark Codes](https://x12.org/codes/remittance-advice-remark-codes) list, such as `N381` or `M15`, which X12 updates several times a year, so look up a code's meaning there rather than hardcoding a list.

| Field Name        | Type                                            |
|-------------------|-------------------------------------------------|
| dbid              | Integer                                         |
| posting           | [CoveragePosting](#coverageposting)             |
| claim\_line\_item | [ClaimLineItem](/sdk/data-claim/#claimlineitem) |
| remark\_code      | String                                          |
| created           | DateTime                                        |
| modified          | DateTime                                        |

### Discount

Represents a discount applied to a claim or patient posting, linked by adjustment group and code.

| Field Name       | Type      |
|------------------|-----------|
| dbid             | Integer   |
| name             | String    |
| adjustment_group | String    |
| adjustment_code  | String    |
| discount         | Decimal   |
| created          | DateTime  |
| modified         | DateTime  |
| patient_postings | QuerySet[[BulkPatientPosting](#bulkpatientposting)] |

## Enumeration types

### PostingMethods

| Value | Label |
|-------|-------|
| cash  | Cash  |
| check | Check |
| card  | Card  |
| other | Other |

### CreditCardChargeState

| Value      | Label      |
|------------|------------|
| Pending    | Pending    |
| Charged    | Charged    |
| Successful | Successful |
| Failed     | Failed     |

### CardRefundStatus

Where a [card refund](#cardrefund) stands with its payment provider.

| Value      | Label      | Description |
|------------|------------|-------------|
| submitting | Submitting | Sent to the provider, with no answer yet. Nothing has posted |
| pending    | Pending    | Accepted by the provider and not finished. Its postings exist |
| succeeded  | Succeeded  | Finished by the provider |
| failed     | Failed     | Declined or failed at the provider, including a refund the bank returned after it succeeded |
| canceled   | Canceled   | Canceled at the provider |

### CardRefundScope

What a [card refund](#cardrefund) covers.

| Value         | Label         | Description |
|---------------|---------------|-------------|
| claim         | Claim         | What the charge paid on one claim |
| whole\_payment | Whole payment | Everything left on the charge |

