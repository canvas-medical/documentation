---
title: "Labs"
slug: "data-labs"
excerpt: "Canvas SDK Labs"
hidden: false
---

## Introduction

The Canvas SDK provides comprehensive models for working with laboratory data throughout the entire lab workflow—from ordering tests to reviewing results. The primary models include:

- **`LabOrder`**: Represents a lab order placed for a patient, including order details, transmission type, and associated tests
- **`LabTest`**: Individual tests within a lab order, tracking status from creation through processing
- **`LabTestAOE`**: Ask-at-order-entry (AOE) answers recorded on a lab test, accessible via `LabTest.aoes`
- **`LabReport`**: Contains the results returned from the lab, including all values and associated metadata
- **`LabReportRemark`**: Report-level remarks from lab personnel, accessible via `LabReport.remarks`
- **`LabReportProducer`**: A facility or person involved in performing the tests on a lab report, as the lab sent it, accessible via `LabReport.producers`
- **`LabValue`**: Individual test results within a lab report, including values, units, and reference ranges
- **`LabReview`**: Tracks the clinical review process for lab results, including provider comments and patient communication
- **`DiagnosticReport`**: The `DiagnosticReport` linked to a `LabReport`, accessible via `LabReport.diagnostic_reports`

## Basic Usage

To retrieve a `LabReport` model by id, use the `objects.get` method on the model. For example:

```python
from canvas_sdk.v1.data.lab import LabReport

lab_report = LabReport.objects.get(id="bcd287b7-8b04-4540-a1ea-6529eb576565")
```

## Filtering

To retrieve the `LabValue` instances that are associated with the `LabReport`, you can either call the `values` on the `LabReport` instance:

```python
from canvas_sdk.v1.data.lab import LabReport

lab_report = LabReport.objects.get(id="bcd287b7-8b04-4540-a1ea-6529eb576565")
lab_values = lab_report.values.all()
```

Or query the `LabValue` model and pass the `report` argument:

```python
from canvas_sdk.v1.data.lab import LabReport, LabValue

lab_report = LabReport.objects.get(id="bcd287b7-8b04-4540-a1ea-6529eb576565")
lab_values = LabValue.objects.filter(lab_report=lab_report)
```

Additionally, codings for lab values can be attained by querying the `LabValueCoding` model. To retrieve the codings associated with a `LabValue`, you can call `codings` on the `LabValue` instance:

```python
from logger import log
from canvas_sdk.v1.data.lab import LabReport, LabValue

lab_report = LabReport.objects.get(id="bcd287b7-8b04-4540-a1ea-6529eb576565")
lab_values = LabValue.objects.filter(lab_report=lab_report)
for value in lab_values:
    log.info(value.codings.all())
```

Or query the `LabValueCoding` model directly:

```python
from logger import log
from canvas_sdk.v1.data.lab import LabReport, LabValue, LabValueCoding

lab_report = LabReport.objects.get(id="bcd287b7-8b04-4540-a1ea-6529eb576565")
lab_values = LabValue.objects.filter(lab_report=lab_report)
for value in lab_values:
    lab_value_codings = LabValueCoding.objects.filter(value=value)
    log.info(lab_value_codings)
```

### Ordered vs. result tests

A `LabReport` references two kinds of `LabTest` rows, and `LabReport` exposes each as its own property:

- **`ordered_tests`**: `LabTest` rows created when a `LabOrder` is placed. These represent the tests that were requested and are not associated with any `LabValue` records.
- **`result_tests`**: `LabTest` rows created for the results themselves. For FHIR `DiagnosticReport` and Health Gorilla ingested reports, `LabValue` records are attached to these tests.

```python
from canvas_sdk.v1.data.lab import LabReport

lab_report = LabReport.objects.get(id="bcd287b7-8b04-4540-a1ea-6529eb576565")

for test in lab_report.ordered_tests:
    print(f"Ordered: {test.ontology_test_name}")

for test in lab_report.result_tests:
    print(f"Result: {test.ontology_test_name}")
    for value in test.values.all():
        print(f"  {value.value} {value.units}")
```

When iterating many reports at once, the `LabReport` queryset exposes `with_result_tests_and_values()` to prefetch each report's result tests (with their values) and the report's full value list in bulk:

```python
from canvas_sdk.v1.data.lab import LabReport

reports = (
    LabReport.objects
    .filter(patient__id="patient-id")
    .with_result_tests_and_values()
)
```

To query all lab reports for a particular patient, the `patient` argument can be used:

```python
from logger import log
from canvas_sdk.v1.data.lab import LabReport
from canvas_sdk.v1.data.patient import Patient

patient = Patient.objects.get(id="6cbc40b408294a5f9b41f57ba1b2b487")
lab_report = LabReport.objects.filter(patient=patient)
```

## Example

The following plugin code will run every time a new Lab Report is created and log the patient it is for, along with the values and codings from the report's results:

```python
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from logger import log

from canvas_sdk.v1.data.lab import LabReport


class MyHandler(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.LAB_REPORT_CREATED)

    def compute(self):
        lab_report = LabReport.objects.select_related("patient").get(id=self.target)
        if lab_report.patient:
            log.info(f"{lab_report.patient.first_name} {lab_report.patient.last_name}")
        for value in lab_report.values.all():
            log.info(f"{value.value} {value.units}")
            for coding in value.codings.all():
                log.info(coding.system)
                log.info(coding.name)
                log.info(coding.code)
        return []
```

For complete field documentation on all lab models, see the [Attributes](#attributes) section below.

### Working with Lab Orders and Tests

You can also work with lab orders and their associated tests. Here's an example of querying a lab order and checking the status of its tests:

```python
from canvas_sdk.v1.data.lab import LabOrder, LabTest

# Get a lab order by ID
lab_order = LabOrder.objects.get(id="abc123...")

# Access all tests in the order
for test in lab_order.tests.all():
    print(f"Test: {test.ontology_test_name}")
    print(f"Status: {test.status}")
    print(f"Code: {test.ontology_test_code}")

    # Check if results have been received
    if test.report:
        print(f"Report available with {test.report.values.count()} values")
```

### Navigating Between Lab Orders and Reports

Lab orders and lab reports are connected through the `LabTest` model. Here's how to navigate between them:

#### Getting the LabOrder from a LabReport

```python
from canvas_sdk.v1.data.lab import LabReport

# Get a lab report
lab_report = LabReport.objects.get(id="report-id")

# Direct access to all orders via the reverse many-to-many relationship
for lab_order in lab_report.laborder_set.all():
    print(f"Order ID: {lab_order.id}")
    print(f"Ordered by: {lab_order.ordering_provider.full_name if lab_order.ordering_provider else 'N/A'}")
    print(f"Date ordered: {lab_order.date_ordered}")

# Alternatively, access the order through the tests
for test in lab_report.tests.all():
    lab_order = test.order
    print(f"Order ID: {lab_order.id}")
    break  # Usually all tests in a report share the same order
```

#### Getting LabReports from a LabOrder

```python
from canvas_sdk.v1.data.lab import LabOrder

# Get a lab order
lab_order = LabOrder.objects.get(id="order-id")

# Direct access to all reports via the many-to-many relationship
for report in lab_order.reports.all():
    print(f"Report ID: {report.id}")
    print(f"Date performed: {report.date_performed}")
    print(f"Number of values: {report.values.count()}")

# Alternatively, access reports through the tests if you need test-level details
for test in lab_order.tests.all():
    if test.report:
        print(f"Test: {test.ontology_test_name}")
        print(f"Report ID: {test.report.id}")
```

### Working with Diagnostic Reports

A `LabReport` may be linked to one or more `DiagnosticReport` records. The `DiagnosticReport` model exposes its `id`, `status`, the `subject` (Patient), the `lab` foreign key back to the originating `LabReport`, and its code and category codings.

#### Getting the DiagnosticReport(s) from a LabReport

```python
from canvas_sdk.v1.data.lab import LabReport

lab_report = LabReport.objects.get(id="report-id")

for diagnostic_report in lab_report.diagnostic_reports.all():
    print(f"DiagnosticReport ID: {diagnostic_report.id}")
    print(f"Status: {diagnostic_report.status}")
```

#### Following a DiagnosticReport back to its LabReport

```python
from canvas_sdk.v1.data.diagnostic_report import DiagnosticReport

diagnostic_report = DiagnosticReport.objects.get(id="diagnostic-report-id")

# Follow the `lab` foreign key back to the originating LabReport
lab_report = diagnostic_report.lab
if lab_report:
    print(f"LabReport ID: {lab_report.id}")
```

#### Reading a DiagnosticReport's codings

A `DiagnosticReport`'s report codes are available through its `codings` attribute, and its categories through `category_codings`:

```python
from canvas_sdk.v1.data.diagnostic_report import DiagnosticReport
from logger import log

diagnostic_report = DiagnosticReport.objects.get(id="diagnostic-report-id")

for coding in diagnostic_report.codings.all():
    log.info(f"code: {coding.system} {coding.code} {coding.display}")

for category in diagnostic_report.category_codings.all():
    log.info(f"category: {category.system} {category.code} {category.display}")
```

#### Filtering DiagnosticReports by patient

```python
from canvas_sdk.v1.data.diagnostic_report import DiagnosticReport

diagnostic_reports = DiagnosticReport.objects.for_patient("patient-id")
```

#### Reconciling with FHIR

A `DiagnosticReport`'s `id` is the same id used by the FHIR API, so you can start from a `LabReport`, grab its `DiagnosticReport`, and use the FHIR client to read the corresponding FHIR [DiagnosticReport](/api/diagnosticreport/) resource:

```python?partial=true
from canvas_sdk.clients.canvas_fhir import CanvasFhir
from canvas_sdk.v1.data.lab import LabReport

lab_report = LabReport.objects.get(id="report-id")
diagnostic_report = lab_report.diagnostic_reports.first()

# Declare these secrets in the CANVAS_MANIFEST.json and set the values on the
# plugin configuration page.
client = CanvasFhir(
    self.secrets["CANVAS_FHIR_CLIENT_ID"],
    self.secrets["CANVAS_FHIR_CLIENT_SECRET"],
)

# Use the DiagnosticReport's id to read the corresponding FHIR DiagnosticReport resource.
fhir_diagnostic_report = client.read("DiagnosticReport", str(diagnostic_report.id))
```

### Working with Lab Reviews

Lab reviews track the clinical review process for lab results, including provider comments and patient communication. Here's how to work with the LabReport and LabReview relationship:

#### Accessing the Review from a LabReport

```python
from canvas_sdk.v1.data.lab import LabReport

# Get a lab report
lab_report = LabReport.objects.get(id="report-id")

# Check if the report has been reviewed
if lab_report.review:
    lab_review = lab_report.review
    print(f"Review status: {lab_review.status}")
    print(f"Internal comment: {lab_review.internal_comment}")
    print(f"Message to patient: {lab_review.message_to_patient}")

    # Access the provider who reviewed it
    if lab_review.originator:
        print(f"Reviewed by: {lab_review.originator.full_name}")
else:
    print("Report has not been reviewed yet")
```

#### Accessing Reports from a LabReview

```python
from canvas_sdk.v1.data.lab import LabReview

# Get a lab review
lab_review = LabReview.objects.get(id="review-id")

# Access all reports in this review batch
for report in lab_review.reports.all():
    print(f"Report ID: {report.id}")
    print(f"Date performed: {report.date_performed}")
    print(f"Number of values: {report.values.count()}")

    # Check if this report requires signature
    if report.requires_signature:
        print("  ⚠️  Requires provider signature")
```

#### Finding Unreviewed Lab Reports

```python
from canvas_sdk.v1.data.lab import LabReport
from canvas_sdk.v1.data.patient import Patient

# Get all unreviewed lab reports for a patient
patient = Patient.objects.get(id="patient-id")
unreviewed_reports = LabReport.objects.filter(
    patient=patient,
    review__isnull=True,
    deleted=False
)

print(f"Found {unreviewed_reports.count()} unreviewed reports")
for report in unreviewed_reports:
    print(f"Report from {report.date_performed} - {report.values.count()} values")
```

#### Finding Lab Reports Assigned to a Reviewer

A lab report is assigned for review to staff members or to a team. `reviewers` holds the assigned staff members, and `team` holds the assigned team, or `None` when no team is assigned.

```python
from canvas_sdk.v1.data import LabReport, Staff

lab_report = LabReport.objects.get(id="c1a5a35a-4ee2-4a0e-85c0-21739dc8c4a8")

# The staff members and the team the lab report is assigned to
reviewers = lab_report.reviewers.all()
team = lab_report.team

# Every lab report assigned to this staff member
staff = Staff.objects.get(id="4150cd20de8a470aa570a852859ac87e")
assigned = LabReport.objects.filter(reviewers__id=staff.id)
```

### Filtering Lab Results by Abnormal Values

<!-- source: discussion #750 -->
<!-- REVIEW: clinical-accuracy sign-off required -->
A common use case is to alert a care team when an abnormal result arrives. Listen for [`LAB_REPORT_CREATED`](/sdk/events/#labs) (and the other [Lab events](/sdk/events/#labs) or [Imaging Report events](/sdk/events/#imaging-reports)) to react to new results, then inspect each [`LabValue`](#labvalue)'s `abnormal_flag` field — per Canvas, a value is flagged abnormal when `abnormal_flag` is set (non-null and non-empty). A common use case is to identify abnormal lab values that may require clinical attention:

```python
from canvas_sdk.v1.data.lab import LabReport, LabValue
from canvas_sdk.v1.data.patient import Patient

# Get all lab reports for a patient
patient = Patient.objects.get(id="patient-id")
lab_reports = LabReport.objects.filter(patient=patient)

# Find all abnormal values
for report in lab_reports:
    abnormal_values = report.values.filter(abnormal_flag__isnull=False).exclude(abnormal_flag="")

    if abnormal_values.exists():
        print(f"Report from {report.date_performed}:")
        for value in abnormal_values:
            for coding in value.codings.all():
                print(f"  {coding.name}: {value.value} {value.units} (Flag: {value.abnormal_flag})")
```

### Committed records

The `committed` method returns `LabReport`, `LabReview`, `LabOrder`, and `LabOrderReason` records that have been committed and not entered in error:

```python
from canvas_sdk.v1.data.lab import LabReport, LabReview, LabOrder, LabOrderReason

committed_reports = LabReport.objects.committed()
committed_reviews = LabReview.objects.committed()
committed_orders = LabOrder.objects.committed()
committed_order_reasons = LabOrderReason.objects.committed()
```

### Ask-at-order-entry answers

Some lab tests require answers to ask-at-order-entry (AOE) questions when they're ordered. Each answer is a [LabTestAOE](#labtestaoe) record on the test. The answer is held in `boolean_value`, `date_value`, or `text_value`, depending on its `aoe_type`, one of the [LabTestAOEAnswerType](#labtestaoeanswertype) values. A date answer that couldn't be parsed is kept in `text_value`:

```python
from canvas_sdk.v1.data.lab import LabOrder
from logger import log

lab_order = LabOrder.objects.get(id="9e4c0c35-4b8c-4f6b-9a0c-3f0b6d1c2a71")

for test in lab_order.tests.prefetch_related("aoes"):
    for aoe in test.aoes.all():
        if aoe.aoe_type == "boolean":
            answer = aoe.boolean_value
        elif aoe.aoe_type == "date":
            answer = aoe.date_value or aoe.text_value
        else:
            answer = aoe.text_value
        log.info(f"{test.ontology_test_name} {aoe.code} ({aoe.display}): {answer}")
```

<!-- source: discussion #472 -->
<!-- REVIEW: clinical-accuracy sign-off required -->
### POC (point-of-care) Lab Test results

A [POC Lab Test](/sdk/commands/#poclabtest) command records its results as a [`LabReport`](#labreport). The command's `Command` record, with a `schema_key` of `pocLabTest`, points at that report through `anchor_object`, so you can move from the command to its results:

```python
from canvas_sdk.v1.data.command import Command

command = Command.objects.get(id="c1b5a4d2-7e3f-4a8b-9c6d-2f1e0a9b8c7d")
lab_report = command.anchor_object
```

To react to new POC Lab Test results, listen for the [POC Lab Test command events](/sdk/events/#poc-lab-test-command), such as `POC_LAB_TEST_COMMAND__POST_COMMIT`.

### Specimens and performing labs

A lab order's collected specimens are [LabOrderSpecimen](#laborderspecimen) records in `specimens`. An [Observation](/sdk/data-observation/#observation) recorded for a specimen points to it through `specimen`.

When a lab result names the lab that performed a value, the [LabValue](#labvalue) points to a [LabValuePerformer](#labvalueperformer) through `performer`. The values on one report that were performed at the same lab share a performer.

```python
from canvas_sdk.v1.data import LabOrder, LabReport

order = LabOrder.objects.get(id="d2194110-5c9a-4842-8733-ef09ea5ead11")
specimens = order.specimens.filter(deleted=False)

report = LabReport.objects.get(id="f0e1d2c3-b4a5-4968-8776-655443322110")
for value in report.values.select_related("performer"):
    performing_lab = value.performer.name if value.performer else None
```

### Health Gorilla order status

When staff send a lab order electronically, Canvas transmits it to Health Gorilla and records the progress of the send on the order. Canvas sets `transmission_type` to `H` when it starts the send. Health Gorilla returns its result asynchronously, so Canvas checks for the result after the send.

The order's `manual_processing_status` and `manual_processing_comment` show where the send stands:

| `manual_processing_status` | What it means | `manual_processing_comment` |
|----------------------------|---------------|-----------------------------|
| `IN_PROGRESS` | Canvas started the send and is waiting for Health Gorilla's result. | `Awaiting Response` |
| `PROCESSED` | Health Gorilla accepted the order. Canvas also sets `healthgorilla_id`. | `Sent electronically.` |
| `NEEDS_REVIEW` | The order needs staff action before the lab receives it. | The error that stopped the send |

[ManualProcessingStatus](#manualprocessingstatus) also has a `FLAGGED` value, which Canvas doesn't set when it sends an order.

Canvas sets `NEEDS_REVIEW` in these cases:

- Canvas couldn't send the order, for example because it couldn't find a provider with a valid NPI for the order. Canvas also changes `transmission_type` to `M` (manual).
- The patient's registration or coverage is missing information the order needs, such as a mailing address, complete coverage details, or a payer address. `transmission_type` stays `H`.
- Health Gorilla returned an error. When the lab requires some of the tests to be placed in separate orders, the comment lists the groups of tests.
- Health Gorilla's result expired or couldn't be found when Canvas checked for it.

To find the orders that need staff action, filter on `NEEDS_REVIEW` and read the reason from `manual_processing_comment`:

```python
from canvas_sdk.v1.data.lab import LabOrder

needs_review = LabOrder.objects.committed().filter(
    manual_processing_status=LabOrder.ManualProcessingStatus.MANUAL_PROCESSING_STATUS_NEEDS_REVIEW,
)

for order in needs_review:
    reason = order.manual_processing_comment
```

#### Follow-up tasks

When the send itself fails, Canvas creates a [Task](/sdk/data-task/#task) for the first [Team](/sdk/data-team/#team) whose `responsibilities` include `COMPLETE_OPEN_LAB_ORDERS` ([Complete open lab orders](/sdk/data-team/#teamresponsibility)). If no team has that responsibility, Canvas doesn't create a task. The task's `title` depends on the cause:

- `Error Handling: Lab Order ID <order id>` when Canvas couldn't send the order. The task's comment holds the error message.
- `Update registration and resubmit lab order on <date of service>` when the patient's registration or coverage is missing information. The date has the form `YYYY-MM-DD`, and Canvas adds the `Urgent` label when the instance has one.

An error that Canvas finds later, in Health Gorilla's result, sets `NEEDS_REVIEW` without creating either task.

#### Parent orders and replacement orders

`parent_order` doesn't link a replacement order to the order it replaces. Canvas sets `parent_order` only on a sub-order it creates when it splits one order into several for Health Gorilla. The parent's sub-orders are in its `laborder_set`, and the parent's status follows theirs: it moves to `NEEDS_REVIEW` when a sub-order doesn't reach `PROCESSED`.

When staff place a new order to replace one that needs review, Canvas doesn't link the new order to the earlier one. To pair them, compare the orders yourself, for example by `patient` and by the `ontology_test_code` of each order's `tests`.

## Delegations

When staff send a lab report to a provider for signature, Canvas records a [DocumentReviewDelegation](/sdk/data-document-review-delegation/). It records another when the provider signs the report and Canvas returns it. The delegations for a lab report are available through two accessors:

```python
from canvas_sdk.v1.data import LabReport

lab_report = LabReport.objects.get(id="bcd287b7-8b04-4540-a1ea-6529eb576565")

# The full delegation history, oldest first.
history = lab_report.delegations

# The active delegation, or None when no delegation is in effect.
current = lab_report.active_delegation
```

For the report's full timeline, including reassignments, comments, and signatures, see [DocumentHistoryEvent](/sdk/data-document-history-event/).

## The document reference

`LabReport` carries the report's values and review state, not a file. When the report is reviewed, Canvas renders it to a PDF and stores it on a [DocumentReference](/sdk/data-document-reference/#the-related-object) pointing back at the report.

To find it, resolve the [ContentType](/sdk/data-content-type/) at runtime from its stable `app_label` and `model` — never hardcode the per-environment `dbid` — and match `object_id` against the report's `dbid`:

```python
from canvas_sdk.v1.data import ContentType, DocumentReference, LabReport

report = LabReport.objects.get(id="d2194110-5c9a-4842-8733-ef09ea5ead11")

content_type = ContentType.objects.filter(app_label="api", model="labreport").first()

document = DocumentReference.objects.filter(
    content_type=content_type, object_id=report.dbid
).first()

url = document.document_url if document else None
```

{% include alert.html type="info" content="<code>object_id</code> holds the related record's integer <code>dbid</code>, not its UUID <code>id</code>. A report that has not been reviewed yet has no document reference, so handle <code>None</code>." %}

## The latest annotated version

When staff annotate or sign a lab report in Canvas, Canvas saves the result as a new PDF in a [DocumentAnnotation](/sdk/data-document-annotation/) and leaves the original file unchanged. The newest annotation is the version Canvas shows. The [document reference](#the-document-reference) keeps its stored file when the report is annotated, so look for an annotation first and fall back to the document reference when there's none.

Find the annotations through the annotation's link to its document: resolve the [ContentType](/sdk/data-content-type/) at runtime from its stable `app_label` and `model`, never the per-environment `dbid`, and match `object_id` against the report's `dbid`. Annotations made in Data Integration before the report was filed are linked to the report when it's filed, so the same lookup finds them.

```python
from canvas_sdk.v1.data import ContentType, DocumentAnnotation, DocumentReference, LabReport

report = LabReport.objects.get(id="d2194110-5c9a-4842-8733-ef09ea5ead11")

content_type = ContentType.objects.filter(app_label="api", model="labreport").first()

latest = (
    DocumentAnnotation.objects.filter(content_type=content_type, object_id=report.dbid)
    .order_by("created")
    .last()
)

if latest:
    url = latest.document_url
else:
    document = DocumentReference.objects.filter(
        content_type=content_type, object_id=report.dbid
    ).first()
    url = document.document_url if document else None
```

{% include alert.html type="info" content="<code>object_id</code> holds the related record's integer <code>dbid</code>, not its UUID <code>id</code>. A report that no one has annotated has no annotations, so handle <code>None</code>." %}

## Attributes

### LabReport

| Field Name           | Type                                  |
|----------------------|---------------------------------------|
| id                   | UUID                                  |
| dbid                 | Integer                               |
| created              | DateTime                              |
| modified             | DateTime                              |
| review_mode          | [DocumentReviewMode](/sdk/data-enumeration-types/#documentreviewmode) |
| junked               | Boolean                               |
| requires_signature   | Boolean                               |
| assigned_date        | DateTime                              |
| assigned_by          | [CanvasUser](/sdk/data-canvasuser)    |
| reviewers            | [Staff](/sdk/data-staff/#staff)[]     |
| team                 | [Team](/sdk/data-team/#team)          |
| team_assigned_date   | DateTime                              |
| patient              | [Patient](/sdk/data-patient/#patient) |
| transmission_type    | [TransmissionType](#transmissiontype) |
| for_test_only        | Boolean                               |
| external_id          | String                                |
| version              | Integer                               |
| requisition_number   | String                                |
| review               | [LabReview](#labreview)               |
| original_date        | DateTime                              |
| date_performed       | DateTime                              |
| custom_document_name | String                                |
| originator           | [CanvasUser](/sdk/data-canvasuser)    |
| committer            | [CanvasUser](/sdk/data-canvasuser)    |
| entered_in_error     | [CanvasUser](/sdk/data-canvasuser)    |
| values               | [LabValue](#labvalue)[]               |
| tests                | [LabTest](#labtest)[]                 |
| ordered_tests        | [LabTest](#labtest)[]                 |
| result_tests         | [LabTest](#labtest)[]                 |
| remarks              | [LabReportRemark](#labreportremark)[] |
| producers            | [LabReportProducer](#labreportproducer)[] |
| diagnostic_reports   | [DiagnosticReport](#diagnosticreport)[] |
| laborder_set         | [LabOrder](#laborder)[]               |
| delegations          | [DocumentReviewDelegation](/sdk/data-document-review-delegation/)[] (computed; the report's delegations, oldest first) |
| active_delegation    | [DocumentReviewDelegation](/sdk/data-document-review-delegation/) (computed; the delegation in effect, or `None`) |

### LabReportRemark

| Field Name | Type                    |
|------------|-------------------------|
| dbid       | Integer                 |
| created    | DateTime                |
| modified   | DateTime                |
| report     | [LabReport](#labreport) |
| comment    | String                  |

### LabReportProducer

A facility or person involved in performing the tests on a lab report. The name and address are free text, as the lab sent them.

| Field Name           | Type                    |
|----------------------|-------------------------|
| id                   | UUID                    |
| dbid                 | Integer                 |
| created              | DateTime                |
| modified             | DateTime                |
| report               | [LabReport](#labreport) |
| unstructured_name    | String                  |
| unstructured_address | String                  |

### DiagnosticReport

The `DiagnosticReport` linked to a `LabReport`. The `id` is the DiagnosticReport id.

| Field Name | Type                                                  |
|------------|-------------------------------------------------------|
| id         | UUID                                                  |
| dbid       | Integer                                               |
| created    | DateTime                                              |
| modified   | DateTime                                              |
| status     | [DiagnosticReportStatus](#diagnosticreportstatus)     |
| subject    | [Patient](/sdk/data-patient/#patient)                 |
| lab        | [LabReport](#labreport)                               |
| codings    | [DiagnosticReportCodeCoding](#diagnosticreportcodecoding)[] |
| category_codings | [DiagnosticReportCategoryCoding](#diagnosticreportcategorycoding)[] |

### DiagnosticReportCodeCoding

| Field Name        | Type                                  |
|-------------------|---------------------------------------|
| dbid              | Integer                               |
| created           | DateTime                              |
| modified          | DateTime                              |
| system            | String                                |
| version           | String                                |
| code              | String                                |
| display           | String                                |
| user_selected     | Boolean                               |
| diagnostic_report | [DiagnosticReport](#diagnosticreport) |

### DiagnosticReportCategoryCoding

| Field Name        | Type                                  |
|-------------------|---------------------------------------|
| dbid              | Integer                               |
| created           | DateTime                              |
| modified          | DateTime                              |
| system            | String                                |
| version           | String                                |
| code              | String                                |
| display           | String                                |
| user_selected     | Boolean                               |
| diagnostic_report | [DiagnosticReport](#diagnosticreport) |

### LabReview

| Field Name                   | Type                                  |
|------------------------------|---------------------------------------|
| id                           | UUID                                  |
| dbid                         | Integer                               |
| created                      | DateTime                              |
| modified                     | DateTime                              |
| originator                   | [CanvasUser](/sdk/data-canvasuser)    |
| committer                    | [CanvasUser](/sdk/data-canvasuser)    |
| entered_in_error             | [CanvasUser](/sdk/data-canvasuser)    |
| internal_comment             | String                                |
| message_to_patient           | String                                |
| status                       | String                                |
| note                         | [Note](/sdk/data-note/#note)               |
| patient                      | [Patient](/sdk/data-patient/#patient) |
| patient_communication_method | String                                |
| reports                      | [LabReport](#labreport)[]             |

### LabValue

| Field Name         | Type                                |
|--------------------|-------------------------------------|
| id                 | UUID                                |
| dbid               | Integer                             |
| created            | DateTime                            |
| modified           | DateTime                            |
| report             | [LabReport](#labreport)             |
| value              | String                              |
| units              | String                              |
| abnormal_flag      | String                              |
| reference_range    | String                              |
| low_threshold      | String                              |
| high_threshold     | String                              |
| comment            | String                              |
| observation_status | String                              |
| test               | [LabTest](#labtest)                 |
| performer          | [LabValuePerformer](#labvalueperformer) (nullable) |
| codings            | [LabValueCoding](#labvaluecoding)[] |

### LabValuePerformer

The lab that performed a [LabValue](#labvalue).

| Field Name   | Type                    | Notes |
|--------------|-------------------------|-------|
| id           | UUID                    |       |
| dbid         | Integer                 |       |
| created      | DateTime                |       |
| modified     | DateTime                |       |
| name         | String                  |       |
| ordinal      | Integer                 | The performer's position among the performers on a lab report, for display |
| line1        | String                  |       |
| line2        | String                  |       |
| city         | String                  |       |
| state_code   | String                  |       |
| postal_code  | String                  |       |
| contact_name | String                  |       |
| phone        | String                  |       |
| email        | String                  |       |
| values       | [LabValue](#labvalue)[] | The values this lab performed |

### LabValueCoding

| Field Name | Type                  |
|------------|-----------------------|
| dbid       | Integer               |
| created    | DateTime              |
| modified   | DateTime              |
| value      | [LabValue](#labvalue) |
| code       | String                |
| name       | String                |
| system     | String                |

### LabOrder

| Field Name                | Type                                              |
|---------------------------|---------------------------------------------------|
| id                        | UUID                                              |
| dbid                      | Integer                                           |
| created                   | DateTime                                          |
| modified                  | DateTime                                          |
| originator                | [CanvasUser](/sdk/data-canvasuser)                |
| committer                 | [CanvasUser](/sdk/data-canvasuser)                |
| entered_in_error          | [CanvasUser](/sdk/data-canvasuser)                |
| patient                   | [Patient](/sdk/data-patient/#patient)             |
| note                      | [Note](/sdk/data-note/#note)                      |
| assessment                | [Assessment](/sdk/data-assessment/#assessment) |
| ontology_lab_partner      | String                                            |
| ordering_provider         | [Staff](/sdk/data-staff/#staff)                   |
| comment                   | String                                            |
| requisition_number        | String                                            |
| is_patient_bill           | Boolean                                           |
| date_ordered              | DateTime                                          |
| fasting_status            | Boolean                                           |
| specimen_collection_type  | [SpecimenCollectionType](#specimencollectiontype) |
| transmission_type         | [TransmissionType](#transmissiontype)             |
| courtesy_copy_type        | [CourtesyCopyType](#courtesycopytype)             |
| courtesy_copy_number      | String                                            |
| courtesy_copy_text        | String                                            |
| parent_order              | [LabOrder](#laborder)                             |
| healthgorilla_id          | String                                            |
| manual_processing_status  | [ManualProcessingStatus](#manualprocessingstatus) |
| manual_processing_comment | String                                            |
| labcorp_abn_url           | URL                                               |
| reasons                   | [LabOrderReason](#laborderreason)[]               |
| tests                     | [LabTest](#labtest)[]                             |
| reports                   | [LabReport](#labreport)[]                         |
| laborder_set              | [LabOrder](#laborder)[]                           |
| action_events             | [LabOrderActionEvent](/sdk/data-fax/#laborderactionevent)[] |
| specimens                 | [LabOrderSpecimen](#laborderspecimen)[]           |

### LabOrderSpecimen

A specimen collected for a [LabOrder](#laborder).

| Field Name           | Type                                                  | Notes |
|----------------------|-------------------------------------------------------|-------|
| id                   | UUID                                                  |       |
| dbid                 | Integer                                               |       |
| created              | DateTime                                              |       |
| modified             | DateTime                                              |       |
| originator           | [CanvasUser](/sdk/data-canvasuser)                    |       |
| committer            | [CanvasUser](/sdk/data-canvasuser)                    |       |
| entered_in_error     | [CanvasUser](/sdk/data-canvasuser)                    |       |
| deleted              | Boolean                                               |       |
| order                | [LabOrder](#laborder)                                 |       |
| identifier           | String                                                | Up to two characters |
| specimen_type        | String                                                |       |
| quantity             | Float                                                 |       |
| units                | String                                                |       |
| source               | String                                                |       |
| source_additional    | String                                                |       |
| collection_date_time | DateTime                                              |       |
| observations         | [Observation](/sdk/data-observation/#observation)[]   | Observations recorded for the specimen |

### LabOrderReason

| Field Name        | Type                                                  |
|-------------------|-------------------------------------------------------|
| dbid              | Integer                                               |
| created           | DateTime                                              |
| modified          | DateTime                                              |
| originator        | [CanvasUser](/sdk/data-canvasuser)                    |
| committer         | [CanvasUser](/sdk/data-canvasuser)                    |
| entered_in_error  | [CanvasUser](/sdk/data-canvasuser)                    |
| order             | [LabOrder](#laborder)                                 |
| mode              | [LabReasonMode](#labreasonmode)                       |
| reason_conditions | [LabOrderReasonCondition](#laborderreasoncondition)[] |

### LabOrderReasonCondition

| Field Name         | Type                                  |
|--------------------|---------------------------------------|
| dbid               | Integer                               |
| created            | DateTime                              |
| modified           | DateTime                              |
| reason             | [LabOrderReason](#laborderreason)     |
| condition          | [Condition](/sdk/data-condition)      |

### LabTest

Represents an individual test within a lab order. Each `LabTest` tracks the lifecycle of a specific test from order creation through processing and result receipt.

| Field Name                  | Type                                      |
|-----------------------------|-------------------------------------------|
| id                          | UUID                                      |
| dbid                        | Integer                                   |
| created                     | DateTime                                  |
| modified                    | DateTime                                  |
| ontology_test_name          | String                                    |
| ontology_test_code          | String                                    |
| status                      | [LabTestOrderStatus](#labtestorderstatus) |
| report                      | [LabReport](#labreport)                   |
| specimen_type               | String                                    |
| specimen_source_code        | String                                    |
| specimen_source_description | String                                    |
| specimen_source_coding_system | String                                  |
| order                       | [LabOrder](#laborder)                     |
| aoe_code                    | String                                    |
| procedure_class             | String                                    |
| values                      | [LabValue](#labvalue)[]                   |
| aoes                        | [LabTestAOE](#labtestaoe)[]               |

### LabTestAOE

An ask-at-order-entry (AOE) answer on a lab test.

| Field Name    | Type                                        | Description |
|---------------|---------------------------------------------|-------------|
| id            | UUID                                        |             |
| dbid          | Integer                                     |             |
| created       | DateTime                                    |             |
| modified      | DateTime                                    |             |
| test          | [LabTest](#labtest)                         |             |
| code          | String                                      | The AOE question's code |
| display       | String                                      |             |
| aoe_type      | [LabTestAOEAnswerType](#labtestaoeanswertype) | Which field holds the answer |
| boolean_value | Boolean                                     | The answer when `aoe_type` is `boolean` |
| date_value    | Date                                        | The answer when `aoe_type` is `date` |
| text_value    | String                                      | The answer for other types, or a date answer that couldn't be parsed |

## Enumeration types

### DiagnosticReportStatus

| Value              | Label            |
|--------------------|------------------|
| `REGISTERED`       | Registered       |
| `PARTIAL`          | Partial          |
| `PRELIMINARY`      | Preliminary      |
| `FINAL`            | Final            |
| `AMENDED`          | Amended          |
| `CORRECTED`        | Corrected        |
| `APPENDED`         | Appended         |
| `CANCELLED`        | Cancelled        |
| `ENTERED_IN_ERROR` | Entered-in-error |
| `UNKNOWN`          | Unknown          |

### TransmissionType

| Value | Label  |
|-------|--------|
| F     | fax    |
| H     | hl7    |
| M     | manual |

### SpecimenCollectionType

| Value | Label                  |
|-------|------------------------|
| L     | on location            |
| P     | patient service center |
| O     | other                  |

### CourtesyCopyType

| Value | Label  |
|-------|--------|
| A     | account|
| F     | fax    |
| P     | patient|

### ManualProcessingStatus

| Value        | Label        |
|--------------|--------------|
| NEEDS_REVIEW | Needs Review |
| IN_PROGRESS  | In Progress  |
| PROCESSED    | Processed    |
| FLAGGED      | Flagged      |

### LabReasonMode

| Value | Label       |
|-------|-------------|
| MO    | monitor     |
| IN    | investigate |
| SF    | screen for  |
| UNK   | unknown     |

### LabTestAOEAnswerType

| Value         | Label         |
|---------------|---------------|
| `string`      | string        |
| `date`        | date          |
| `choice`      | choice        |
| `boolean`     | boolean       |
| `open-choice` | open-choice   |

### LabTestOrderStatus

| Value | Label                  |
|-------|------------------------|
| NE    | new                    |
| SR    | staged for requisition |
| SE    | sending                |
| SF    | sending failed         |
| PR    | processing             |
| PF    | processing failed      |
| RE    | received               |
| RV    | reviewed               |
| IN    | inactive               |

<br/>
<br/>
<br/>
