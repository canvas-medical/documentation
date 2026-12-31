---
title: "Assessment"
slug: "data-assessment"
excerpt: "Canvas SDK Assessment"
hidden: false
---

## Introduction

The `Assessment` model represents a clinical assessment or evaluation of a patient's medical `Condition`.

## Basic usage

To get an assessment by identifier, use the `get` method on the `Assessment` model manager:

```python
from canvas_sdk.v1.data.assessment import Assessment

assessment = Assessment.objects.get(id="b80b1cdc-2e6a-4aca-90cc-ebc02e683f35")
```

If you have a patient object, the assessments for a patient can be accessed with the `assessments` attribute on a `Patient` object:

```python
from canvas_sdk.v1.data.patient import Patient

patient = Patient.objects.get(id="1eed3ea2a8d546a1b681a2a45de1d790")
assessments = patient.assessments.all()
```

## Filtering

Assessments can be filtered by any attribute that exists on the model.

Filtering for assessments is done with the `filter` method on the `Assessment` model manager.

### By attribute

Specify an attribute with `filter` to filter by that attribute:

```python
from canvas_sdk.v1.data.assessment import Assessment, AssessmentStatus

assessments = Assessment.objects.filter(patient__id="1eed3ea2a8d546a1b681a2a45de1d790", status=AssessmentStatus.STATUS_IMPROVING)
```

### Committed assessments

The `committed` method returns assessments that have been committed and not entered in error:

```python
from canvas_sdk.v1.data.assessment import Assessment

committed_assessments = Assessment.objects.committed()
```

## Attributes

### Assessment

| Field Name          | Type                                                    |
| ------------------- | ------------------------------------------------------- | --- |
| id                  | UUID                                                    |
| dbid                | Integer                                                 |
| created             | DateTime                                                |
| modified            | DateTime                                                |
| originator          | [CanvasUser](/sdk/data-canvasuser)                      |     |
| entered_in_error    | [CanvasUser](/sdk/data-canvasuser)                      |
| committer           | [CanvasUser](/sdk/data-canvasuser)                      |
| patient             | [Patient](/sdk/data-patient/#patient)                   |
| note                | [Note](/sdk/data-note/#note)                            |
| condition           | [Condition](/sdk/data-condition/#condition)             |
| interview           | [Interview](/sdk/data-questionnaire/#interview)         |
| status              | [AssessmentStatus](#assessment-status)                  |
| narrative           | String                                                  |
| background          | String                                                  |
| care_team           | String                                                  |
| treatments_stated   | [MedicationStatement](/sdk/data-medication-statement)[] |
| billinglineitem_set | [BillingLineItem](/sdk/data-billing-line-item)[]        |
| referrals           | [Referral](/sdk/data-referral)[]                        |

### Commands linked to an assessment

Plan- and Procedures-section commands, the order, medication, and educational material commands, and the Structured Assessment command can be linked to the assessment of an Assess command in the same note. The assessment a Diagnose command creates can't take links, and neither can the assessment of an Assess command entered in error. The command holds the link on its own `assessment` field, and each accessor below reads the link back from the assessment's side.

A link only joins a command and an assessment in the same note. When a command moves to another note without its assessment, or an assessment moves without the commands linked to it, Canvas clears those links. A command and its assessment that move together stay linked. [Carrying a command forward](/sdk/commands/#command-actions) into a new note copies its data but not its link, so the new command starts with no `assessment`.

Linking a prescription or an order also adds the assessed condition to the command's diagnosis codes. That includes an ICD-10 code the [Assess command](/sdk/commands/#assess) picked that isn't on the patient's chart yet. Each command's `assessment_id` parameter in the [commands module](/sdk/commands/) gives the details.

The link records which codes it added. Clearing the link, or moving it to another assessment, removes only those codes:

- A code the command listed before the link stays, because the link didn't add it.
- A code the link added and someone has since removed stays removed.
- Setting the link to the assessment it already has leaves the codes as they are.

When Canvas clears a link automatically, because the assessment is deleted or entered in error or a move puts the two in different notes, the codes stay on the command.

On an instance in the [revamped note beta program](/product-updates/note-revamp/), a [printed note](/sdk/commands/#command-actions) in the revamped format lists each linked command indented under its assessment.

| Field Name                   | Type                                                                          |
| ---------------------------- | ----------------------------------------------------------------------------- |
| follow_ups                   | [FollowUp](/sdk/data-follow-up/#followup)[]                                   |
| goals                        | [Goal](/sdk/data-goal/#goal)[]                                                |
| immunizations                | [Immunization](/sdk/data-immunization/#immunization)[]                        |
| instructions                 | [Instruction](/sdk/data-instruction/#instruction)[]                           |
| linked_change_medications    | [ChangeMedication](/sdk/data-change-medication/#changemedication)[]           |
| linked_dme_orders            | [DmeOrder](/sdk/data-dme/#dmeorder)[]                                         |
| linked_educational_materials | [EducationalMaterial](/sdk/data-educational-material/#educationalmaterial)[]  |
| linked_imaging_orders        | [ImagingOrder](/sdk/data-imaging/#imagingorder)[]                             |
| imaging_orders               | [ImagingOrder](/sdk/data-imaging/#imagingorder)[]                             |
| linked_interviews            | [Interview](/sdk/data-questionnaire/#interview)[]                             |
| linked_lab_orders            | [LabOrder](/sdk/data-labs/#laborder)[]                                        |
| linked_prescriptions         | [Prescription](/sdk/data-prescription/#prescription)[]                        |
| linked_referrals             | [Referral](/sdk/data-referral/#referral)[]                                    |
| note_tasks                   | [NoteTask](/sdk/data-task/#notetask)[]                                        |
| plans                        | [Plan](/sdk/data-plan/#plan)[]                                                |
| procedures                   | [Procedure](/sdk/data-procedure/#procedure)[]                                 |
| stopped_medications          | [StopMedicationEvent](/sdk/data-stop-medication-event/#stopmedicationevent)[] |
| updategoals                  | [UpdateGoal](/sdk/data-goal/#updategoal)[]                                    |

Use `linked_referrals` for referrals linked this way. The `referrals` accessor above reads a referral's separate `assessments` list instead.

`linked_interviews` returns the Structured Assessments linked to this assessment. The `interview` field above is a different relation: it holds the Structured Assessment that produced this assessment when it was committed.

A linked [Close Goal](/sdk/commands/#closegoal) command arrives on `updategoals` rather than through an accessor of its own, because [both the Update Goal and Close Goal commands record an `UpdateGoal`](/sdk/data-goal/#goal-updates-and-closures).

## Enumeration types

### Assessment Status

| Value                | Label        |
| -------------------- | ------------ |
| STATUS_IMPROVING     | Improved     |
| STATUS_STABLE        | Unchanged    |
| STATUS_DETERIORATING | Deteriorated |

<br/>
<br/>
<br/>
