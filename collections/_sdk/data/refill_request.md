---
title: "RefillRequest"
slug: "data-refill-request"
excerpt: "Canvas SDK RefillRequest"
hidden: false
---

## Introduction

The `RefillRequest` model represents an incoming request to refill a patient's medication — for example, a renewal request received electronically from a pharmacy. Each request carries the raw request payload in its `content` attribute, the associated patient and staff member, the medication codings that describe the requested drug (`RefillRequestCoding`), and the prescription(s) written in response.

An incoming `RefillRequest` is routed to a [staff](/sdk/data-staff/#staff) member — the provider expected to respond to it — and can be marked as `ignored` to drop it from the refill queue. To reassign or ignore a request from a plugin, use the [`UpdateRefillRequest`](/sdk/effect-update-refill-request/) effect. Once acted on, the request links to the responding prescription(s) through its `response` attribute, and each [Prescription](/sdk/data-prescription/#prescription) points back to the request through its `refill_request` field. Because the request originates from the pharmacy, and a pharmacy may route it to a provider other than the original prescriber, `staff` is not the requester; it is also nullable, so it may be unset.

`patient` is the chart the request is filed on, which isn't always the chart the original prescription was written for. Canvas matches an incoming request to the original prescription's chart. If that chart has since been deactivated, Canvas files the request on the one active chart with the same name and date of birth. Canvas leaves `patient` unset when no active chart matches, when more than one matches, or when the request's name and date of birth don't match the deactivated chart. Staff then link the request to a chart manually. Check `patient` for `None` before you use it. The key of the chart Canvas matched the request to is in `content`, as described in [Message content](#message-content).

## Basic usage

To get a refill request by identifier, use the `get` method on the `RefillRequest` model manager:

```python
from canvas_sdk.v1.data.refill_request import RefillRequest

refill_request = RefillRequest.objects.get(id="d2194110-5c9a-4842-8733-ef09ea5ead11")
```

If you have a patient object, the refill requests for a patient can be accessed with the `refill_requests` attribute on a `Patient` object:

```python
from canvas_sdk.v1.data.patient import Patient

patient = Patient.objects.get(id="1eed3ea2a8d546a1b681a2a45de1d790")
refill_requests = patient.refill_requests.all()
```

If you have a patient ID, you can get the refill requests for the patient with the `for_patient` method on the `RefillRequest` model manager:

```python
from canvas_sdk.v1.data.refill_request import RefillRequest

patient_id = "1eed3ea2a8d546a1b681a2a45de1d790"
refill_requests = RefillRequest.objects.for_patient(patient_id)
```

### Pending requests

The `pending` method returns the requests in the refill queue, the ones the refill panel shows. These are the requests that aren't ignored and haven't been answered by a sent response. They're also the requests the [`UpdateRefillRequest`](/sdk/effect-update-refill-request/) effect can update.

A response answers its request once the provider sends it, unless it failed to reach the pharmacy (its `status` is [`PrescriptionStatus.ERROR`](/sdk/data-prescription/#prescriptionstatus)). A request whose only responses are unsent or failed is still pending.

Entering a response in error doesn't retract a message the pharmacy already received. A response with a `message_id` still answers its request after it's entered in error. A response entered in error before the pharmacy received it, with an empty `message_id`, doesn't answer the request.

A response is marked failed only when it didn't reach the pharmacy. Either it failed before Canvas sent it to the pharmacy service, or the pharmacy service or Surescripts rejected it. When the outcome of a send is unknown, the message may have reached the pharmacy. The response then keeps answering its request, and no second response is sent. The outcome is unknown after:

- a timeout
- a dropped connection
- a server error from the pharmacy service

Such a response keeps the status [`PrescriptionStatus.PENDING`](/sdk/data-prescription/#prescriptionstatus) and records the error in its [`error_message`](/sdk/data-prescription/#prescription). Its status doesn't change to error, so [`PRESCRIPTION_ERRORED`](/sdk/events/#prescription-status-events) doesn't fire. Plugins that resend errored prescriptions leave it alone.

Canvas opens a [task](/sdk/data-task/) with the tag `refill-response-unconfirmed` so someone confirms with the pharmacy. The task goes to the first of these who is active: the prescriber, the patient's team lead, or the request's [`staff`](/sdk/data-staff/#staff) member. When none of them is active, the task is unassigned. If nothing arrived, enter the response in error. The request then returns to the queue, so the provider can respond again.

A request that Canvas couldn't match to a patient can be rejected without a note or command. Its task asks only for a call to the pharmacy to confirm that the rejection arrived, since there's no command to enter in error.

```python
from canvas_sdk.v1.data.refill_request import RefillRequest

pending_requests = RefillRequest.objects.pending()
```

`pending` returns a queryset, so you can combine it with other filters, such as the requests for one patient:

```python
from canvas_sdk.v1.data.refill_request import RefillRequest

patient_id = "1eed3ea2a8d546a1b681a2a45de1d790"
pending_requests = RefillRequest.objects.for_patient(patient_id).pending()
```

## Filtering

Refill requests can be filtered by any attribute that exists on the model.

Filtering is done with the `filter` method on the `RefillRequest` model manager.

### By attribute

Specify an attribute with `filter` to filter by that attribute:

```python
from canvas_sdk.v1.data.refill_request import RefillRequest

not_ignored_requests = RefillRequest.objects.filter(ignored=False)
```

The `ignored` attribute is a boolean dismiss flag (default `False`). Marking a request ignored removes it from the refill queue and is used to suppress duplicates — for example, a pharmacy re-sending a request. The example above returns the requests that aren't ignored, including ones that have already been answered. Answered requests leave the queue through their linked `response`, so to get only the requests still in the queue, use [`pending`](#pending-requests). To ignore a request, use the [`UpdateRefillRequest`](/sdk/effect-update-refill-request/) effect.

## Related data

A refill request's medication codings are available through the `codings` reverse relation, and the prescriptions written in response are available through the `response` reverse relation:

```python
from canvas_sdk.v1.data.refill_request import RefillRequest
from logger import log

refill_request = RefillRequest.objects.get(id="d2194110-5c9a-4842-8733-ef09ea5ead11")

for coding in refill_request.codings.all():
    log.info(f"system:  {coding.system}")
    log.info(f"code:    {coding.code}")
    log.info(f"display: {coding.display}")

responding_prescriptions = refill_request.response.all()
```

The `RefillRequestCoding` entries represent the coding of the requested drug (for example, FDB or RxNorm), with an unstructured fallback whose `display` carries the drug description text when no structured code is available.

## Message content

The `message_id` and `content` attributes carry the details of the inbound eRx message.

`message_id` is the eRx (NCPDP SCRIPT / Surescripts) message identifier of the inbound refill-renewal request itself.

`content` is a JSON field holding the parsed inbound NCPDP SCRIPT refill-renewal request payload. It is a free-form, unstructured representation whose exact shape can vary between messages. The information typically available includes:

- the patient as reported by the pharmacy (name, date of birth, gender, phone), along with `patient_key`, the key of the chart Canvas matched the request to. This key can differ from `patient` when that chart was deactivated, and it can be null when Canvas matched no chart.
- the pharmacy (name, NCPDP ID, phone, address)
- the prescriber as reported by the sender (name, NPI, SPI, and a sender-supplied identifier)
- the dispensed and prescribed medication details (drug description, NDC, quantity, days supply, directions, number of refills, substitution allowance, written date, and similar)
- reference identifiers such as the Rx reference number and the message ID of the original prescription it renews — distinct from this request's own `message_id`

`content` is always a JSON object — it defaults to an empty object (`{}`) when no data was captured — so it is safe to call `.get()` on, but individual keys may be absent. Because the shape is not guaranteed, plugins should access `content` defensively, checking that a key is present before relying on it.

## Attributes

### RefillRequest

| Field Name | Type                                                     |
|------------|----------------------------------------------------------|
| id         | UUID                                                     |
| dbid       | Integer                                                  |
| created    | DateTime                                                 |
| modified   | DateTime                                                 |
| patient    | [Patient](/sdk/data-patient/#patient)                    |
| staff      | [Staff](/sdk/data-staff/#staff)                          |
| message_id | String                                                   |
| ignored    | Boolean                                                  |
| content    | JSON                                                     |
| codings    | [RefillRequestCoding](#refillrequestcoding)[]            |
| response   | [Prescription](/sdk/data-prescription/#prescription)[]   |

### RefillRequestCoding

| Field Name     | Type                              |
|----------------|-----------------------------------|
| dbid           | Integer                           |
| created        | DateTime                          |
| modified       | DateTime                          |
| refill_request | [RefillRequest](#refillrequest)   |
| system         | String                            |
| version        | String                            |
| code           | String                            |
| display        | String                            |
| user_selected  | Boolean                           |

<br/>
<br/>
<br/>
