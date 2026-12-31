---
title: "Questionnaire"
slug: "data-questionnaire"
excerpt: "Canvas SDK Questionnaire"
hidden: false
---

## Introduction

The `Questionnaire` model represents a structured set of questions intended to guide the collection of answers from end-users.

The `Interview` model represents answers to a structured set of questions represented by a `Questionnaire`.

## Basic usage

To get a questionnaire or interview by identifier, use the `get` method on the `Questionnaire` or `Interview` model managers:

```python
from canvas_sdk.v1.data.questionnaire import Interview, Questionnaire

questionnaire = Questionnaire.objects.get(id="b80b1cdc-2e6a-4aca-90cc-ebc02e683f35")
interview = Interview.objects.get(id="75df6d7f-d58d-443b-9fa0-ce43b4d7b2a0")
```

If you have a patient object, the interviews for a patient can be accessed with the `interviews` attribute on a `Patient` object:

```python
from canvas_sdk.v1.data.patient import Patient

patient = Patient.objects.get(id="1eed3ea2a8d546a1b681a2a45de1d790")
interviews = patient.interviews.all()
```

If you have a patient ID, you can get the interviews for the patient with the `for_patient` method on the `Interview` model manager:

```python
from canvas_sdk.v1.data.questionnaire import Interview

patient_id = "1eed3ea2a8d546a1b681a2a45de1d790"
interviews = Interview.objects.for_patient(patient_id)
```

## Questionnaire questions

The questions for a questionnaire can be accessed with the `questions` attribute on an `Questionnaire` object:

```python
from canvas_sdk.v1.data.questionnaire import Questionnaire
from logger import log

questionnaire = Questionnaire.objects.get(id="b80b1cdc-2e6a-4aca-90cc-ebc02e683f35")

for question in questionnaire.questions.all():
    log.info(f"system: {question.code_system}")
    log.info(f"code: {question.code}")
    log.info(f"name: {question.name}")
```

## Interview responses

The interview responses for an interview can be accessed with the `interview_responses` attribute on an `Interview` object:

```python
from canvas_sdk.v1.data.questionnaire import Interview
from logger import log

interview = Interview.objects.get(id="75df6d7f-d58d-443b-9fa0-ce43b4d7b2a0")

for interview_response in interview.interview_responses.all():
    log.info(f"response option: {interview_response.response_option_value}")
```

{% include alert.html type="info" content="A date question writes its answer to <code>response_option_date</code> as a real date, and to <code>response_option_value</code> as the same date in ISO-8601 form. Use <code>response_option_date</code> to compare or to filter, because date lookups such as <code>__gte</code> and <code>__year</code> work only on it. It is <code>None</code> for every other question type, and also when nobody answered the date question." %}

## Questionnaire results

A `QuestionnaireResult` holds what a questionnaire produced in an interview: its narrative, its score, its code, and whether it's abnormal. Reach results from an interview, a questionnaire, or a patient through their `questionnaire_results` attribute.

An interview whose questionnaire Canvas scores typically has one result. Canvas records it when the interview's command is committed, by scoring the patient's answers. Canvas doesn't record a result for a questionnaire it doesn't score, but a plugin can record one with the [CreateQuestionnaireResult](/sdk/effect-questionnaires/#creating-a-questionnaire-result) effect.

A Questionnaire Builder edit doesn't carry the scoring function over to the new version it publishes. The Questionnaire Builder has no scoring setting, so the new version's `scoring_function_name` is empty, even when the version it replaces had one. Canvas doesn't score that version. A scored instrument such as the PHQ-9 or GAD-7 keeps saving answers, but Canvas records no result for it and raises no error. A version whose `source` is `questionnaire_builder` and whose `scoring_function_name` is empty records no results until an administrator sets its scoring function again.

The `narrative` is the text Canvas displays to users as the interview's result in its command, for example `Score of 7`. Nearly every result has one. `score` is `None` when Canvas couldn't score the answers, for example when a scored question was left unanswered, and it can be `None` on a result a plugin records. Read `narrative` when you want what the provider saw.

To read the results that count, the same ones Canvas shows on the chart, use `committed()`. It returns the results whose interview is committed and not entered in error:

```python
from canvas_sdk.v1.data.questionnaire import QuestionnaireResult
from logger import log

results = QuestionnaireResult.objects.committed().filter(
    patient__id="1eed3ea2a8d546a1b681a2a45de1d790"
)

for result in results:
    log.info(f"{result.questionnaire.name}: {result.narrative} (abnormal: {result.abnormal})")
```

## Filtering

Questionnaires and interviews can be filtered by any attribute that exists on the models.

Filtering for questionnaires and interviews is done with the `filter` method on the `Questionnaire` and `Interview` model managers.

### By attribute

Specify an attribute with `filter` to filter by that attribute:

```python
from canvas_sdk.v1.data.questionnaire import Interview, Questionnaire

questionnaires = Questionnaire.objects.filter(name="Tobacco")
interviews = Interview.objects.filter(progress_status="F")
```

### By the plugin that created it

`plugin_name` holds the name of the plugin that created a questionnaire version, and is an empty string when no plugin did. Canvas sets it when a plugin installs a questionnaire from its [manifest](/sdk/effect-questionnaires/#manifest-yaml-template) or publishes one with the [CreateQuestionnaire](/sdk/effect-questionnaires/#createquestionnaire-effect) effect. A version that replaces another through any other route, such as an edit in the Questionnaire Builder, keeps the `plugin_name` of the version it replaces. Each archived version keeps its own value.

Use it to tell your plugin's questionnaires apart from other plugins' forms and from forms built in Canvas. To leave another plugin's forms out of a list, exclude its name. Questionnaires that no plugin created stay in the results:

```python
from canvas_sdk.v1.data.questionnaire import Questionnaire

questionnaires = Questionnaire.objects.exclude(plugin_name__in=["other_plugin"])
```

For versions that existed before Canvas began recording `plugin_name`, Canvas filled in the value from each plugin's questionnaire configuration. These versions keep an empty value:

- Versions that a `CreateQuestionnaire` effect published.
- Versions from a plugin that was uninstalled by then.
- Versions created before the plugin was installed.
- Versions of a form that a Questionnaire Builder edit renamed.

<a id="questionnaire-sources"></a>

### By how it was created

`source` records how a questionnaire version was created, as one of the [QuestionnaireSource](#questionnairesource) values. Canvas records it on every new version. It names the route that produced the version, such as a plugin install, a CreateQuestionnaire effect, or a Questionnaire Builder edit.

`source` describes only the version it's on. A new version never copies it from the version it replaces, and an archived version keeps its own value. This is where `source` differs from [`plugin_name`](#by-the-plugin-that-created-it), which a Questionnaire Builder edit carries over from the version it replaces. So when someone edits your plugin's form in the Questionnaire Builder, the new version has your plugin's `plugin_name` and the `source` `questionnaire_builder`. The edit doesn't carry over the scoring function, so the new version has an empty `scoring_function_name` and Canvas [records no results](#questionnaire-results) for it.

To follow a questionnaire from its first version to its latest, read the `source` of each of its versions, oldest first. The current version has the questionnaire's name. When a new version replaces one, Canvas archives the earlier version and adds ` (v<dbid>)` to its name, such as `Tobacco (v42)`, where the number is that version's `dbid`. So match both names:

```python
from canvas_sdk.v1.data.questionnaire import Questionnaire
from logger import log

name = "Tobacco"
versions = (
    Questionnaire.objects.filter(name=name)
    | Questionnaire.objects.filter(name__startswith=f"{name} (v")
).order_by("created")

for version in versions:
    log.info(f"{version.created}: {version.source}")
```

To find the versions of your plugin's forms that someone edited in the Questionnaire Builder, filter on both fields:

```python
from canvas_sdk.v1.data.questionnaire import Questionnaire, QuestionnaireSource

edited = Questionnaire.objects.filter(
    plugin_name="my_plugin",
    source=QuestionnaireSource.QUESTIONNAIRE_BUILDER,
)
```

For versions that existed before Canvas began recording `source`, Canvas set `plugin_yaml` on each version that an installed plugin's questionnaire configuration points at. Every other earlier version has `unknown`.

### By ValueSet

See [Value Sets](/sdk/data-value-sets/) for the library of built-in value sets and how to create your own.

Filtering by ValueSet works a little differently. The `find` method on the model manager is used to perform `ValueSet` filtering:

```python
from canvas_sdk.v1.data.questionnaire import Questionnaire
from canvas_sdk.value_set.v2022.assessment import TobaccoUseScreening

questionnaires = Questionnaire.objects.find(TobaccoUseScreening)
```

`Interview` also supports `find`, which returns the interviews whose questionnaire has a code in the value set:

```python
from canvas_sdk.v1.data.questionnaire import Interview
from canvas_sdk.value_set.v2022.assessment import TobaccoUseScreening

interviews = Interview.objects.find(TobaccoUseScreening)
```

For interviews, `find` matches against the related `Questionnaire` through the `questionnaires` relation. Questionnaires store their code system by name (for example, `"LOINC"`) rather than by URL, and `find` handles this for you. It also composes with `for_patient`:

```python
from canvas_sdk.v1.data.questionnaire import Interview
from canvas_sdk.value_set.v2022.assessment import TobaccoUseScreening

interviews = (
    Interview.objects
    .for_patient("1eed3ea2a8d546a1b681a2a45de1d790")
    .find(TobaccoUseScreening)
)
```

## Attributes

### ResponseOptionSet

| Field Name  | Type                                |
|-------------|-------------------------------------|
| dbid        | Integer                             |
| created     | DateTime                            |
| modified    | DateTime                            |
| status      | String                              |
| name        | String                              |
| code_system | String                              |
| code        | String                              |
| type        | String — one of the [question types](#question-types) below |
| use_in_shx  | Boolean                             |
| options     | [ResponseOption](#responseoption)[] |
| questions   | [Question](#question)[]             |

<a id="question-types"></a>

#### Question types

`type` holds the code for the kind of question the option set describes. It decides how the question
renders in a note and which value an answer carries.

| `type` | Question | Answer |
|:-------|:---------|:-------|
| `TXT`  | Free text | Text, on the response's `response_option_value`. |
| `INT`  | Integer | A whole number. |
| `DEC`  | Decimal | A decimal number. |
| `DATE` | Date | A calendar date, on the response's `response_option_date`. |
| `SING` | Single select | One [ResponseOption](#responseoption). |
| `MULT` | Multi select | One or more [ResponseOption](#responseoption) records. |

`TXT` and `DATE` questions are not scored, so they are skipped when a questionnaire calculates a
score. Authoring a questionnaire in a plugin sets this through the question's `responses_type` — see
[Response types](/sdk/effect-questionnaires/#response-types).

### ResponseOption

| Field Name            | Type                                                           |
|-----------------------|----------------------------------------------------------------|
| dbid                  | Integer                                                        |
| created               | DateTime                                                       |
| modified              | DateTime                                                       |
| status                | String                                                         |
| name                  | String                                                         |
| code                  | String                                                         |
| code_description      | String                                                         |
| value                 | String                                                         |
| response_option_set   | [ResponseOptionSet](#responseoptionset)                        |
| ordering              | Integer                                                        |
| interview_responses   | [InterviewQuestionResponse](#interviewquestionresponse)[] |
| enablement_conditions | [QuestionEnablementCondition](#questionenablementcondition)[]  |

`enablement_conditions` holds the conditions that test for this response option, which is how you find the questions a given answer unlocks.

### Question

| Field Name           | Type                                                           |
|----------------------|----------------------------------------------------------------|
| id                   | UUID                                                           |
| dbid                 | Integer                                                        |
| created              | DateTime                                                       |
| modified             | DateTime                                                       |
| status               | String                                                         |
| name                 | String                                                         |
| response_option_set  | [ResponseOptionSet](#responseoptionset)                        |
| acknowledge_only     | Boolean                                                        |
| show_prologue        | Boolean                                                        |
| code_system          | String                                                         |
| code                 | String                                                         |
| enable_behavior      | String — `all` or `any`                                        |
| interview_responses  | [InterviewQuestionResponse](#interviewquestionresponse)[] |
| dependent_conditions | [QuestionEnablementCondition](#questionenablementcondition)[]  |
| triggers_condition   | [QuestionEnablementCondition](#questionenablementcondition)[]  |

`enable_behavior` decides whether all of the question's [enablement conditions](#questionenablementcondition) must be met for it to be enabled, or only one of them. It is empty on a question authored without an `enabled_behavior`, so handle an empty value when reading it.

The read-side attribute here is `enable_behavior` (no "d"). When authoring a questionnaire through the effect or the manifest schema, the matching config field is spelled `enabled_behavior` (with a "d"). The difference is intentional.

A question sits on both sides of the branching, so it carries a relation for each direction:

- `dependent_conditions`: the conditions that decide whether this question is enabled.
- `triggers_condition`: the conditions on other questions that test this question's answer.

### QuestionEnablementCondition

A `QuestionEnablementCondition` controls when a `Question` is enabled, following FHIR's `enableWhen` pattern. Import it with `from canvas_sdk.v1.data import QuestionEnablementCondition`. Here `question` is the question the condition governs, and `dependent_on` is the question whose answer is tested.

| Field Name    | Type                                          |
|---------------|-----------------------------------------------|
| dbid          | Integer                                       |
| created       | DateTime                                      |
| modified      | DateTime                                      |
| status        | String                                        |
| question      | [Question](#question)                         |
| dependent_on  | [Question](#question)                         |
| operator      | String — `=`, `!=`, `exists`, or `not_exists` |
| answer_option | [ResponseOption](#responseoption)             |
| answer_value  | String                                        |

`operator` takes the same comparison operators as a questionnaire's enabled conditions (see [Enablement operators](/sdk/effect-questionnaires/#enablement-operators)). `answer_option` references the [ResponseOption](#responseoption) matched, the read-side counterpart of a condition's `value_code`; `answer_value` holds a literal value matched, the counterpart of a condition's `value_string`.

### Questionnaire

| Field Name                | Type                                                           |
|---------------------------|----------------------------------------------------------------|
| id                        | UUID                                                           |
| dbid                      | Integer                                                        |
| created                   | DateTime                                                       |
| modified                  | DateTime                                                       |
| status                    | String                                                         |
| name                      | String                                                         |
| expected_completion_time  | Float                                                          |
| can_originate_in_charting | Boolean                                                        |
| use_case_in_charting      | String — one of the [use cases](#use-cases-in-charting) below  |
| scoring_function_name     | String. See [Questionnaire results](#questionnaire-results)    |
| scoring_code_system       | String                                                         |
| scoring_code              | String                                                         |
| code_system               | String                                                         |
| code                      | String                                                         |
| search_tags               | String                                                         |
| source                    | [QuestionnaireSource](#questionnairesource)                    |
| questions                 | [Question](#question)[]                                        |
| use_in_shx                | Boolean                                                        |
| carry_forward             | String                                                         |
| plugin_name               | String. See [By the plugin that created it](#by-the-plugin-that-created-it) |
| interview_responses       | [InterviewQuestionResponse](#interviewquestionresponse)[] |
| item_groups               | [QuestionnaireItemGroup](#questionnaireitemgroup)[]            |
| questionnaire_results     | [QuestionnaireResult](#questionnaireresult)[]                  |

<a id="use-cases-in-charting"></a>

#### Use cases in charting

`use_case_in_charting` on a questionnaire or an interview holds a code from `QuestionnaireUseCase`:

| `use_case_in_charting` | `QuestionnaireUseCase` member | Used as |
|:-----------------------|:------------------------------|:--------|
| `QUES` | `QUESTIONNAIRE` | Questionnaire |
| `ROS`  | `REVIEW_OF_SYSTEMS` | Review of Systems |
| `EXAM` | `PHYSICAL_EXAM` | Physical Exam |
| `SA`   | `STRUCTURED_ASSESSMENT` | Structured Assessment |

### QuestionnaireItemGroup

A group of items in a questionnaire. A group sits at the top level of the questionnaire, under another group (`parent_group`), or under a question (`parent_question_map`), never under both.

| Field Name          | Type                                                  |
|---------------------|-------------------------------------------------------|
| id                  | UUID                                                  |
| dbid                | Integer                                               |
| created             | DateTime                                              |
| modified            | DateTime                                              |
| questionnaire       | [Questionnaire](#questionnaire)                       |
| parent_group        | [QuestionnaireItemGroup](#questionnaireitemgroup)     |
| parent_question_map | [QuestionnaireQuestionMap](#questionnairequestionmap) |
| ordering            | Integer                                               |
| child_item_groups   | [QuestionnaireItemGroup](#questionnaireitemgroup)[]   |

### QuestionnaireQuestionMap

| Field Name    | Type                            |
|---------------|---------------------------------|
| dbid          | Integer                         |
| created       | DateTime                        |
| modified      | DateTime                        |
| status        | String                          |
| questionnaire | [Questionnaire](#questionnaire) |
| question      | [Question](#question)           |

### Interview

| Field Name           | Type                                                           |
|----------------------|----------------------------------------------------------------|
| id                   | UUID                                                           |
| dbid                 | Integer                                                        |
| committer            | [CanvasUser](/sdk/data-canvasuser)                             |
| entered_in_error     | [CanvasUser](/sdk/data-canvasuser)                             |
| status               | String                                                         |
| name                 | String                                                         |
| language_id          | Integer                                                        |
| use_case_in_charting | String — one of the [use cases](#use-cases-in-charting)        |
| patient              | [Patient](/sdk/data-patient/#patient)                          |
| note_id              | Integer                                                        |
| appointment_id       | Integer                                                        |
| assessment           | [Assessment](/sdk/data-assessment/#assessment)                 |
| questionnaires       | [Questionnaire](#questionnaire)[]                              |
| progress_status      | String                                                         |
| skipped_questions    | [Question](#question)[]                                        |
| created              | DateTime                                                       |
| modified             | DateTime                                                       |
| interview_responses  | [InterviewQuestionResponse](#interviewquestionresponse)[] |
| assessments          | [Assessment](/sdk/data-assessment/#assessment)[]               |
| questionnaire_results | [QuestionnaireResult](#questionnaireresult)[]                 |

An interview has two relations to assessments:

- `assessment` is the assessment in the same note that a [Structured Assessment](/sdk/commands/#structuredassessment) is linked to through its `assessment_id`. It's `None` when the interview isn't linked. See [Commands linked to an assessment](/sdk/data-assessment/#commands-linked-to-an-assessment).
- `assessments` holds the assessments that a Structured Assessment produces when it's committed.

`skipped_questions` holds the questions of the interview's questionnaire that were skipped, so they have no response.

### InterviewSkippedQuestion

The join between an interview and a [Question](#question) skipped in it. Reach the skipped questions through the interview's `skipped_questions` attribute rather than querying this model.

```python
from canvas_sdk.v1.data.questionnaire import Interview

interview = Interview.objects.get(id="75df6d7f-d58d-443b-9fa0-ce43b4d7b2a0")
skipped = [question.name for question in interview.skipped_questions.all()]
```

| Field Name | Type                    |
|------------|-------------------------|
| dbid       | Integer                 |
| interview  | [Interview](#interview) |
| question   | [Question](#question)   |

### InterviewQuestionnaireMap

The join between an [Interview](#interview) and the questionnaires it covers. Reach them through the interview's `questionnaires` attribute rather than querying this model.

```python
from canvas_sdk.v1.data.questionnaire import Interview

interview = Interview.objects.get(id="75df6d7f-d58d-443b-9fa0-ce43b4d7b2a0")
questionnaire_names = [questionnaire.name for questionnaire in interview.questionnaires.all()]
```

| Field Name    | Type                            |
|---------------|---------------------------------|
| dbid          | Integer                         |
| created       | DateTime                        |
| modified      | DateTime                        |
| status        | String                          |
| interview     | [Interview](#interview)         |
| questionnaire | [Questionnaire](#questionnaire) |

### InterviewQuestionResponse

| Field Name            | Type                              |
|-----------------------|-----------------------------------|
| dbid                  | Integer                           |
| created               | DateTime                          |
| modified              | DateTime                          |
| status                | String                            |
| interview             | [Interview](#interview)           |
| questionnaire         | [Questionnaire](#questionnaire)   |
| question              | [Question](#question)             |
| response_option       | [ResponseOption](#responseoption) |
| response_option_value | String                            |
| response_option_date  | Date                              |
| questionnaire_state   | String                            |
| interview_state       | String                            |
| comment               | String                            |

### QuestionnaireResult

The score a questionnaire produced in an interview. Use `QuestionnaireResult.objects.committed()` to keep only results whose interview is committed and not entered in error.

| Field Name    | Type                                  |
|---------------|---------------------------------------|
| dbid          | Integer                               |
| created       | DateTime                              |
| modified      | DateTime                              |
| interview     | [Interview](#interview)               |
| questionnaire | [Questionnaire](#questionnaire)       |
| patient       | [Patient](/sdk/data-patient/#patient) |
| score         | Float, or `None` when there's no score |
| abnormal      | Boolean                               |
| narrative     | String                                |
| code_system   | String                                |
| code          | String                                |

## Enumeration types

### QuestionnaireSource

| Value                   | Label                          | Version created by |
|-------------------------|--------------------------------|--------------------|
| `plugin_yaml`           | Plugin manifest YAML           | A plugin install, from the plugin's [manifest YAML template](/sdk/effect-questionnaires/#manifest-yaml-template) |
| `sdk_effect`            | SDK CreateQuestionnaire effect | A plugin's [CreateQuestionnaire](/sdk/effect-questionnaires/#createquestionnaire-effect) effect |
| `questionnaire_builder` | Questionnaire Builder          | An edit published in the Questionnaire Builder |
| `google_sheet`          | Google Sheet loader            | The Google Sheet loader |
| `promotion`             | Configuration promotion        | A configuration promotion from a development instance |
| `canvas_internal`       | Canvas internal                | Canvas, through any other route |
| `unknown`               | Unknown                        | Not recorded. See [versions created before `source`](#questionnaire-sources). |

<br/>
<br/>
<br/>
