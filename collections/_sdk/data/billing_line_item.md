---
title: "BillingLineItem"
slug: "data-billing-line-item"
excerpt: "Canvas SDK BillingLineItem"
hidden: false
---

## Introduction

The `BillingLineItem` model represents billing line items linked to [Notes](/sdk/data-note) that can be found in the note footer. BillingLineItems are also linked to [Patient](/sdk/data-patient/#patient) instances.

## Usage

The `BillingLineItem` model can be used to find all of the billable codes linked to a patient note. For example, to find all of the current billing line items for a note, the `Note.billing_line_items` method can be used:

```python
>>> from canvas_sdk.v1.data.note import Note
>>> from canvas_sdk.v1.data.billing import BillingLineItemStatus
>>> note_1 = Note.objects.get(id="a74592ae8a6c4d0ebe0799d3fb3713d1")
>>> note_1_billing_line_items = note_1.billing_line_items.filter(status=BillingLineItemStatus.ACTIVE)
>>> print([item.cpt for item in note_1_billing_line_items])
['99213', '90703']
```

Alternatively, you could find all the `BillingLineItem` instances for a single `Patient`:

```python
>>> from canvas_sdk.v1.data.patient import Patient
>>> patient_1 = Patient.objects.get(id="aebe4d3f5d18410388dc69c4b5169fc3")
>>> patient_billing_line_items = patient_1.billing_line_items.all()
>>> print([item.cpt for item in patient_billing_line_items])
['99213', '90703', '76942', '67505']
```

You can also access all `BillingLineItemModifier`s associated with a `BillingLineItem`:

```python
>>> from canvas_sdk.v1.data.billing import BillingLineItem, BillingLineItemModifier
>>> line_item = BillingLineItem.objects.get(id="b80b1cdc2e6a4aca90ccebc02e683f35")
>>> line_item_modifiers = line_item.modifiers.all()
>>> print([mod.code for mod in line_item_modifiers])
['25', '59']
```

## Filtering

The `filter` method can be used to filter by desired attributes. The following examples show commonly used operations to filter billing line item data:

**Show a Patient's active BillingLineItems that start with '99-' in order of descending charge amount**

```python
>>> from canvas_sdk.v1.data.patient import Patient
>>> from canvas_sdk.v1.data.billing import BillingLineItemStatus
>>> patient_1 = Patient.objects.get(id="aebe4d3f5d18410388dc69c4b5169fc3")
>>> office_visit_charges = patient_1.billing_line_items.filter(status=BillingLineItemStatus.ACTIVE, cpt__startswith='99').order_by("charge")
>>> print([(item.cpt, item.charge,) for item in office_visit_charges])
[('99215', 200.00), ('99215', 190.00), ('99214', 100.00), ('99213', 80.00)]
```

**Find All Removed BillingLineItems from a Note**

```python
>>> import arrow
>>> from canvas_sdk.v1.data.note import Note
>>> from canvas_sdk.v1.data.billing import BillingLineItemStatus
>>> note_1 = Note.objects.get(id="a74592ae8a6c4d0ebe0799d3fb3713d1")
>>> note_1_removed_items = note_1.billing_line_items.filter(status=BillingLineItemStatus.REMOVED)
>>> print([item.cpt for item in note_1_removed_items])
['11901', '00950']
```

**Find a Patient's BillingLineItems in a Value Set**

To check whether a patient was billed for a kind of encounter, such as when computing an electronic clinical quality measure (eCQM), pass a [Value Set](/sdk/data-value-sets) to the `find` method:

```python
from canvas_sdk.v1.data.patient import Patient
from canvas_sdk.value_set.v2022.encounter import OfficeVisit

patient = Patient.objects.get(id="aebe4d3f5d18410388dc69c4b5169fc3")
office_visit_items = patient.billing_line_items.find(OfficeVisit)
```

A billing line item stores its code in the `cpt` field without a code system, so `find` matches the field against the value set's `CPT`, `HCPCSLEVELII`, and `HCPCS` codes.

**Find the BillingLineItems a Command created**

When a [Perform](/sdk/commands/#perform) command is committed, Canvas adds a billing line item for each CPT code on the [Procedure](/sdk/data-procedure/#procedure) that the command records. The line item's `command_type` is the command's schema key, `perform`. Its `command_id` is the `dbid` of the Procedure, which is the command's [anchor object](/sdk/data-command/#the-anchor-object). `command_id` is not the `dbid` of the [Command](/sdk/data-command/) itself. Match it against the command's `anchor_object_dbid`:

```python
from canvas_sdk.v1.data.billing import BillingLineItem, BillingLineItemStatus
from canvas_sdk.v1.data.command import Command

command = Command.objects.get(id="c1b5a4d2-7e3f-4a8b-9c6d-2f1e0a9b8c7d")
line_items = BillingLineItem.objects.filter(
    note=command.note,
    command_type=command.schema_key,
    command_id=command.anchor_object_dbid,
    status=BillingLineItemStatus.ACTIVE,
)
```

Lab Order, Questionnaire, Physical Exam, Review of Systems, and Structured Assessment commands that add line items follow the same pattern. Their `command_id` is the `dbid` of the command's [LabOrder](/sdk/data-labs/#laborder) or [Interview](/sdk/data-questionnaire/#interview). When any of these commands is entered in error, Canvas sets its line items to `REMOVED`.

Not every line item records the command behind it:

- Line items from an [Immunize](/sdk/commands/#immunize) command have an empty `command_type` and a `command_id` of `None`.
- Line items that staff add in the note footer, or that a plugin adds with the [AddBillingLineItem](/sdk/effect-billing-line-items) effect, have no creating command. Their `command_type` can be empty and their `command_id` can be `None`.

For examples of how to use the BillingLineItem data class with the BillingLineItem effects, check out [this page](/sdk/effect-billing-line-items)

## Attributes

### BillingLineItem

| Field Name        | Type                                                  | Description                                                                                                                                                 |
|-------------------|-------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------|
| id                | UUID                                                  |                                                                                                                                                             |
| dbid              | Integer                                               |                                                                                                                                                             |
| created           | DateTime                                              |                                                                                                                                                             |
| modified          | DateTime                                              |                                                                                                                                                             |
| note              | [Note](/sdk/data-note)                                |                                                                                                                                                             |
| patient           | [Patient](/sdk/data-patient/#patient)                 |                                                                                                                                                             |
| cpt               | String                                                |                                                                                                                                                             |
| charge            | Decimal                                               |                                                                                                                                                             |
| description       | String                                                |                                                                                                                                                             |
| units             | Integer                                               |                                                                                                                                                             |
| charge_description | [ChargeDescriptionMaster](/sdk/data-charge-description-master/#chargedescriptionmaster) | Fee schedule row the charge is priced from. `None` when the origin supplied only a code.                                                                    |
| ndc_code          | String                                                | NDC of the drug product given, in the format its vaccine or lot stores. Empty when no product is recorded, and on a line that bills giving the vaccine, such as `90471`, when another line bills the product. |
| ndc_dosage        | String                                                | Quantity of the drug billed, from the vaccine given.                                                                                                        |
| ndc_measure       | String                                                | Unit of `ndc_dosage`: `ML`, `UN`, `GR`, `F2`, or `ME`.                                                                                                      |
| command_type      | String                                                | Schema key of the command that created the line item, such as `perform`. Can be empty.                                                                      |
| command_id        | Integer                                               | `dbid` of the creating command's [anchor object](/sdk/data-command/#the-anchor-object), such as its Procedure. Not the Command's own `dbid`. Can be `None`. |
| status            | [BillingLineItemStatus](#billinglineitemstatus)       |                                                                                                                                                             |
| assessments       | [Assessment](/sdk/data-assessment)[]                  |                                                                                                                                                             |
| modifiers         | [BillingLineItemModifier](#billinglineitemmodifier)[] |                                                                                                                                                             |
| claimlineitem_set | [ClaimLineItem](/sdk/data-claim/#claimlineitem)[]     |                                                                                                                                                             |

A claim line takes each NDC value from its billing line item, then from the fee schedule row when that value is
empty. The claim line's NDC is converted to 11 digits when it can be. A billing line item NDC that can't be converted
leaves the claim line's NDC empty for a biller to enter. The fee schedule row's NDC isn't used in its place.

Changing `cpt` to a different code clears all three values. Changing only its modifiers keeps them.

### BillingLineItemModifier

| Field Name    | Type                                |
| ------------- | ----------------------------------- |
| dbid          | Integer                             |
| created       | DateTime                            |
| modified      | DateTime                            |
| line_item     | [BillingLineItem](#billinglineitem) |
| system        | String                              |
| version       | String                              |
| code          | String                              |
| display       | String                              |
| user_selected | Boolean                             |

## Enumeration types

### BillingLineItemStatus

| Value   | Label   |
| ------- | ------- |
| ACTIVE  | Active  |
| REMOVED | Removed |
