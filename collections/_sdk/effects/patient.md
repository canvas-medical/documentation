---
title: "Patient Effect"
slug: "effect-patient"
excerpt: "Effects for patients"
hidden: false
---

The `Patient` effect enables the creation and updating of patient records within the Canvas system. This effect captures demographic information, contact details, and clinical associations necessary for patient registration and updates.

Build a `Patient` with the [attributes](#attributes) you want to set, then return one of its two methods from your handler: `create()` for a new patient, or `update()` for an existing one.

## Methods

### create() → Effect

Creates a new patient record.

- `first_name` and `last_name` are required.
- `patient_id` is optional. By default Canvas generates the patient's id; to choose it yourself, see [Supplying a patient id on creation](#supplying-a-patient-id-on-creation).

See [Creating a patient](#creating-a-patient) for an example.

### update() → Effect

Updates an existing patient record.

- `patient_id` is required, and must be the id of an existing patient.
- Only the attributes you set on the effect are changed. Attributes you leave unset keep their current values, and so does the patient's business line, which the effect has no attribute for.
- To remove a patient's default location or default provider, set `default_location_id` or `default_provider_id` to `None`.
- `addresses`, `external_identifiers`, and `previous_names` replace the stored values when you set them, so pass the complete list you want the patient to have. An external identifier you leave out of the list is deleted, unless it has already expired. For how Canvas matches each entry to a stored identifier, see [Updating external identifiers](#updating-external-identifiers).

See [Updating a patient](#updating-a-patient) for an example.

Both methods check that `default_location_id` and `default_provider_id`, when set, refer to an existing practice location and staff member.

## Attributes

| Attribute                | Type                                        | Description                                 | Required |
| ------------------------ | ------------------------------------------- | ------------------------------------------- | -------- |
| `first_name`             | `str`                                       | Patient's first name                        | For `create()` |
| `last_name`              | `str`                                       | Patient's last name                         | For `create()` |
| `middle_name`            | `str` or `None`                             | Patient's middle name                       | No       |
| `birthdate`              | `datetime.date` or `None`                   | Patient's date of birth                     | No       |
| `prefix`                 | `str` or `None`                             | Name prefix (e.g., "Dr.", "Mr.")            | No       |
| `suffix`                 | `str` or `None`                             | Name suffix (e.g., "Jr.", "III")            | No       |
| `sex_at_birth`           | `PersonSex` or `None`                       | Patient's sex assigned at birth             | No       |
| `nickname`               | `str` or `None`                             | Patient's preferred name or nickname        | No       |
| `social_security_number` | `str` or `None`                             | Patient's SSN                               | No       |
| `administrative_note`    | `str` or `None`                             | Administrative notes about the patient      | No       |
| `clinical_note`          | `str` or `None`                             | Clinical notes about the patient            | No       |
| `default_location_id`    | `str` or `None`                             | The `id` of the [PracticeLocation](/sdk/data-practicelocation/#practicelocation) to set as the patient's default practice location | No       |
| `default_provider_id`    | `str` or `None`                             | The `id` of the [Staff](/sdk/data-staff/#staff) member to set as the patient's default provider | No       |
| `active`                 | `bool` or `None`                            | Whether the patient record is active        | No       |
| `deceased`               | `bool` or `None`                            | Whether the patient is deceased             | No       |
| `deceased_datetime`      | `datetime.datetime` or `None`               | Date and time of patient's death            | No       |
| `deceased_cause`         | `str` or `None`                             | Cause of patient's death                    | No       |
| `deceased_comment`       | `str` or `None`                             | Additional comments about patient's death   | No       |
| `biological_race_codes`  | `list[str]` or `None`                       | [CDC race codes](#setting-race-and-ethnicity) describing the patient's biological race (e.g., `"2106-3"`) | No       |
| `cultural_ethnicity_codes` | `list[str]` or `None`                     | [CDC ethnicity codes](#setting-race-and-ethnicity) describing the patient's cultural ethnicity (e.g., `"2186-5"`) | No       |
| `previous_names`         | `list[str]` or `None`                       | List of patient's previous names            | No       |
| `contact_points`         | list[[PatientContactPoint](#patientcontactpoint)] or `None`       | Patient's contact information               | No       |
| `contacts`               | list[[PatientContact](#patientcontact)] or `None`                 | The patient's contacts — emergency contacts, next-of-kin, and other related persons. See [Managing patient contacts](#managing-patient-contacts) | No       |
| `external_identifiers`   | list[[PatientExternalIdentifier](#patientexternalidentifier)] or `None` | Patient's external identifiers              | No       |
| `patient_id`             | `str` or `None`                             | Patient id. Optional on creation, where it must be a 32-character hex string (a UUID4 without hyphens); see [Supplying a patient id on creation](#supplying-a-patient-id-on-creation). | For `update()` |
| `addresses`              | list[[PatientAddress](#patientaddress)] or `None`            | Patient's addresses                         | No       |
| `preferred_pharmacies`   | list[[PatientPreferredPharmacy](#patientpreferredpharmacy)] or `None`  | Patient's preferred pharmacies              | No       |
| `metadata`               | list[[PatientMetadata](#patientmetadata)] or `None`           | Patient metadata                            | No       |

## PatientContactPoint

The `PatientContactPoint` dataclass represents various methods of contacting the patient.

### Attributes

| Attribute     | Type                 | Description                                                       | Required |
| ------------- | -------------------- | ----------------------------------------------------------------- | -------- |
| `system`      | `ContactPointSystem` | Type of contact (e.g., phone, email)                              | Yes      |
| `value`       | `str`                | The contact information value (e.g., phone number, email address) | Yes      |
| `use`         | `ContactPointUse`    | Purpose of the contact point (e.g., home, work)                   | Yes      |
| `rank`        | `int`                | Priority order of contact methods                                 | Yes      |
| `has_consent` | `bool` or `None`     | Whether consent has been given to use this contact method         | No       |

<!-- source: discussion #1410 -->
{% include alert.html type="info" content="If you have already validated a patient's phone or email in a prior workflow, set <code>has_consent=True</code> on the <code>PatientContactPoint</code> when creating the patient. This marks the contact point as okay to text or email and suppresses the additional 'click here' verification message that Canvas would otherwise send." %}

## PatientContact

The `PatientContact` dataclass represents one of the patient's contacts — an emergency contact, next-of-kin, or other related person.

A contact identifies its person in one of two ways, and you must supply one of them: either **inline**, by giving a `name` (with optional phone, email and comments), or by **reference**, by pointing `related_patient` at another Canvas patient. The reference form is what links two patients to each other, and Canvas displays such a contact from the referenced patient's own record rather than from the contact row.

### Attributes

| Attribute            | Type                                                              | Description                                                       | Required |
| -------------------- | ----------------------------------------------------------------- | ----------------------------------------------------------------- | -------- |
| `name`               | `str` or `None`                                                   | The contact's name, when the contact holds the person's details inline | One of `name` or `related_patient` |
| `related_patient`    | `str`, `uuid.UUID` or `None`                                      | The patient id of an existing Canvas patient this contact refers to, used instead of `name` | One of `name` or `related_patient` |
| `contact_identifier` | `str`, `uuid.UUID` or `None`                                      | Identifies an existing contact. Omit it to add a contact; supply it to modify or remove one. See [Managing patient contacts](#managing-patient-contacts) | No       |
| `phone_number`       | `str` or `None`                                                   | The contact's phone number. Exactly 10 digits                      | No       |
| `email`              | `str` or `None`                                                   | The contact's email address                                        | No       |
| `comments`           | `str` or `None`                                                   | Free-text notes about the contact                                  | No       |
| `categories`         | list[[PatientContactCategory](#patientcontactcategory)] or `None` | The contact's categories, including its relationship to the patient. See [Setting a contact's relationship](#setting-a-contacts-relationship) | No       |
| `inactive`           | `bool` or `None`                                                  | Set with `contact_identifier` to remove the contact                | No       |

## PatientContactCategory

The `PatientContactCategory` dataclass expresses one of a contact's categories as a coding: a relationship such as mother or spouse, or a role such as emergency contact.

All three fields are required, and the coding must already exist in the instance. Look one up with the [ContactCategory](/sdk/data-patient/#contactcategory) data model rather than composing a coding by hand; a coding the instance does not have raises a validation error instead of being created.

### Attributes

| Attribute     | Type  | Description                                                       | Required |
| ------------- | ----- | ----------------------------------------------------------------- | -------- |
| `code`        | `str` | The category code (e.g., `"EMC"` for an emergency contact)         | Yes      |
| `code_system` | `str` | The coding system the code belongs to (e.g., `"INTERNAL"`)         | Yes      |
| `name`        | `str` | The category's display name (e.g., `"Emergency contact"`)          | Yes      |

## PatientExternalIdentifier

The `PatientExternalIdentifier` dataclass represents an external identifier (ID) associated with the patient. An example would be the unique patient ID for a third party system integrated with Canvas EMR.

### Attributes

| Attribute | Type  | Description                                                                              | Required |
| --------- | ----- | ---------------------------------------------------------------------------------------- | -------- |
| `system`  | `str` | URL of the system of origin for the external ID (e.g., `http://hl7.org/fhir/sid/us-ssn`) | Yes      |
| `value`   | `str` | The external ID or membership number/value                                               | Yes      |

### Updating external identifiers

When `update()` sends `external_identifiers`, Canvas looks up each entry among the patient's stored identifiers. A `PatientExternalIdentifier` sets only `system` and `value`, so Canvas fills in the identifier's other fields with defaults:

- use: `usual`
- identifier type: none
- issued date: 1970-01-01
- expiration date: 2100-12-31

Canvas keeps a stored identifier only when its system, value, and all of these fields match the entry. Otherwise Canvas adds a new identifier with the default values. The stored identifier is then left out of the list, so Canvas deletes it, unless it has already expired. An expired identifier stays, next to the new one.

{% include alert.html type="warning" content="Setting <code>external_identifiers</code> in an update replaces each identifier that has a non-default use, type, or date. A matching system and value doesn't keep it. Identifiers added through the <a href='/api/patient/'>FHIR Patient API</a> can carry these fields. The replacement has a new id, and the original use, type, and dates are lost. To keep these identifiers, leave <code>external_identifiers</code> unset." %}

An update that leaves `external_identifiers` unset doesn't change the patient's identifiers:

```python
from canvas_sdk.effects.patient import Patient
from canvas_sdk.handlers.base import BaseHandler


class UpdateNicknameHandler(BaseHandler):
    def compute(self):
        # external_identifiers is unset, so the patient's stored identifiers,
        # with their use, type, and dates, stay as they are.
        patient = Patient(
            patient_id="existing-patient-uuid",
            nickname="Jo",
        )

        return [patient.update()]
```

## PatientAddress

The `PatientAddress` dataclass represents a patient's address information.

### Attributes

| Attribute     | Type            | Description                     | Required |
| ------------- | --------------- | ------------------------------- | -------- |
| `line1`       | `str`           | Street address line 1           | Yes      |
| `line2`       | `str` or `None` | Street address line 2           | No       |
| `city`        | `str`           | City name                       | Yes      |
| `state_code`  | `str`           | State code (e.g., "CA", "NY")   | Yes      |
| `postal_code` | `str`           | Postal/ZIP code                 | Yes      |
| `country`     | `str`           | Country code                    | Yes      |
| `use`         | `AddressUse`    | Address type (e.g., home, work) | Yes      |

{% include alert.html type="warning" content="Address updates are <b>replace-based</b>. When updating a patient's addresses, the provided address list will completely replace all existing addresses. If you provide an empty list, all existing addresses will be deleted." %}

## PatientPreferredPharmacy

The `PatientPreferredPharmacy` dataclass represents a patient's preferred pharmacy, and if it's their default pharmacy.

| Attribute  | Type   | Description                       | Required |
| ---------- | ------ | --------------------------------- | -------- |
| `ncpdp_id` | `str`  | The ncpdp ID of the pharmacy      | Yes      |
| `default`  | `bool` | True if it's the default pharmacy | Yes      |

## PatientMetadata

The `PatientMetadata` dataclass represents a custom key-value pair for a patient.

| Attribute | Type  | Description               | Required |
| --------- | ----- | ------------------------- | -------- |
| `key`     | `str` | The key of the metadata   | Yes      |
| `value`   | `str` | The value of the metadata | Yes      |

## Implementation Details

- Structures contact information through the `PatientContactPoint` dataclass
- Structures the patient's contacts through the `PatientContact` dataclass, added or modified per entry according to `contact_identifier` — see [Managing patient contacts](#managing-patient-contacts)
- Structures external identifier through the `PatientExternalIdentifier` dataclass
- Structures address information through the `PatientAddress` dataclass
- Structures metadata through the `PatientMetadata` dataclass

## Example Usage
### Creating a patient


```python
from canvas_sdk.effects.patient import Patient, PatientContactPoint, PatientExternalIdentifier, PatientMetadata
from canvas_sdk.handlers.base import BaseHandler
from canvas_sdk.v1.data.common import ContactPointSystem, ContactPointUse, PersonSex
import datetime


class MyHandler(BaseHandler):
    def compute(self):
        patient = Patient(
            first_name="Jane",
            last_name="Doe",
            middle_name="Marie",
            birthdate=datetime.date(1980, 1, 15),
            sex_at_birth=PersonSex.SEX_FEMALE,
            nickname="Janie",
            default_location_id="location-uuid",
            default_provider_id="provider-uuid",
            contact_points=[
                PatientContactPoint(
                    system=ContactPointSystem.PHONE,
                    value="555-123-4567",
                    use=ContactPointUse.MOBILE,
                    rank=1,
                    has_consent=True
                ),
                PatientContactPoint(
                    system=ContactPointSystem.EMAIL,
                    value="jane.doe@example.com",
                    use=ContactPointUse.WORK,
                    rank=2,
                    has_consent=True
                )
            ],
            external_identifiers=[
                PatientExternalIdentifier(
                    system="http://www.aaa.com",
                    value="pat_id_123456"
                )
            ],
            metadata = [
                PatientMetadata(key="source", value="plugin"),
                PatientMetadata(key="created_on", value=datetime.datetime.now().isoformat())
            ]
        )

        return [patient.create()]
```

### Updating a patient

```python
from canvas_sdk.effects.patient import Patient, PatientAddress, PatientExternalIdentifier
from canvas_sdk.handlers.base import BaseHandler
from canvas_sdk.v1.data.common import AddressUse


class MyHandler(BaseHandler):
    def compute(self):
        # Update an existing patient
        updated_patient = Patient(
            patient_id="existing-patient-uuid",
            first_name="Jane",
            last_name="Smith",  # Changed last name
            addresses=[
                PatientAddress(
                    line1="456 Updated Street",
                    line2="Suite 200",
                    city="Updated City",
                    state_code="CA",
                    postal_code="90210",
                    country="US",
                    use=AddressUse.HOME
                )
            ],
            external_identifiers=[
                PatientExternalIdentifier(
                    system="http://www.updated-system.com",
                    value="new_patient_id_789"
                )
            ]
        )

        return [updated_patient.update()]
```

### Marking a Patient as Inactive or Deceased


```python
from canvas_sdk.effects.patient import Patient
from canvas_sdk.handlers.base import BaseHandler
import datetime


class MyHandler(BaseHandler):
    def compute(self):
        # Mark a patient as inactive
        inactive_patient = Patient(
            patient_id="existing-patient-uuid",
            active=False
        )

        return [inactive_patient.update()]


class DeceasedPatientHandler(BaseHandler):
    def compute(self):
        # Record a patient's death
        deceased_patient = Patient(
            patient_id="existing-patient-uuid",
            deceased=True,
            deceased_datetime=datetime.datetime(2025, 3, 14, 12, 0, 0),
            deceased_cause="Natural causes",
            deceased_comment="Pronounced at home."
        )

        return [deceased_patient.update()]
```

## Supplying a patient id on creation

By default, Canvas generates the patient id (`patient_id`) when you create a patient. You can supply your own instead by passing a 32-character hex string (a UUID4 with its hyphens removed) in the `patient_id` parameter of `Patient`. This lets your plugin generate the id up front and reuse it for follow-up, patient-scoped effects — such as notes or commands — in the same plugin execution, without reading the id back first. It works the same way Notes and Commands accept a pre-generated id.

A supplied id must be a well-formed patient id: a 32-character lowercase hex string, which is a UUID4 with its hyphens removed. Use `generate_patient_id()` to produce one rather than building the format by hand. An id in any other format — for example, a hyphenated or uppercase UUID — raises a validation error on `create()`, as does an id that already belongs to an existing patient. Since `generate_patient_id()` returns a fresh, well-formed id, it satisfies both requirements. If you omit `patient_id`, the server generates the id as before, so existing plugins are unaffected.

Because you generate the id up front, you can also return it to the caller from a [SimpleAPI](/sdk/handlers-simple-api-http/) endpoint — so a client creating the patient gets the id back in the response instead of having to look it up afterward. This example authenticates with the [`APIKeyAuthMixin`](/sdk/handlers-simple-api-http/), which expects a `simpleapi-api-key` secret declared in your manifest:

```python
from canvas_sdk.effects.patient import Patient, generate_patient_id
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import APIKeyAuthMixin, SimpleAPIRoute


class CreatePatientAPI(APIKeyAuthMixin, SimpleAPIRoute):
    PATH = "/patients"

    def post(self) -> list[Response]:
        body = self.request.json()
        new_patient_id = generate_patient_id()

        patient = Patient(
            patient_id=new_patient_id,
            first_name=body["first_name"],
            last_name=body["last_name"],
        )

        # `new_patient_id` can be reused for follow-up patient-scoped effects in
        # the same execution, and is returned so the caller has it immediately
        # without a follow-up lookup.
        return [
            patient.create(),
            JSONResponse({"patient_id": new_patient_id}, status_code=201),
        ]
```

## Managing patient contacts

The `contacts` field writes the patient's contacts — emergency contacts, next-of-kin, and other related persons. What happens to each entry is decided by **`contact_identifier`**, not by whether you called `create()` or `update()`:

| `contact_identifier` | `inactive` | Result                                                        |
| -------------------- | ---------- | ------------------------------------------------------------- |
| omitted              | omitted    | The contact is **added**                                      |
| supplied             | omitted    | The contact it names is **modified**                          |
| supplied             | `True`     | The contact it names is **removed**                            |
| omitted              | `True`     | Validation error — there is no contact to remove               |

So `Patient(...).update()` adds a contact to a patient that already exists, which is the usual case for a plugin populating contacts after intake. Re-sending an identical contact matches the existing one rather than adding a second, so a handler that re-emits the same contact on every event will not accumulate duplicates. On an update, a `contact_identifier` that names no contact on that patient is treated as a mistake and raises rather than being added.

Contacts you leave out of the list are **left alone**. Unlike `addresses`, this field is not replace-based: omitting a contact never deletes it, and removal is always explicit through `inactive`.

An update writes only the fields you send, so changing a phone number does not blank the email or the comments. `name` (or `related_patient`) is the exception — every contact that is not a removal needs one, so resend the existing value when you are changing something else. Pass an empty string to clear a stored value deliberately.

```python
from canvas_sdk.effects.patient import Patient, PatientContact, PatientContactCategory
from canvas_sdk.handlers.base import BaseHandler
from canvas_sdk.v1.data import ContactCategory


class MyHandler(BaseHandler):
    def compute(self):
        # Look the coding up rather than composing one — an unknown coding raises.
        emergency = ContactCategory.objects.get(code="EMC")
        category = PatientContactCategory(
            code=emergency.code,
            code_system=emergency.system,
            name=emergency.name,
        )

        # No contact_identifier, so this adds a contact.
        patient = Patient(
            patient_id="existing-patient-id",
            contacts=[
                PatientContact(
                    name="Jane Doe",
                    phone_number="5551234567",
                    email="jane@example.com",
                    comments="Primary emergency contact",
                    categories=[category],
                )
            ],
        )

        return [patient.update()]
```

### Linking one patient to another

Setting `related_patient` to another patient's key makes that patient the contact. Because your plugin can [supply the patient id on creation](#supplying-a-patient-id-on-creation), it knows the key before the patient exists — so it can create a patient and reference it from a later effect in the same execution:

```python
from canvas_sdk.effects.patient import Patient, PatientContact, generate_patient_id
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        spouse_key = generate_patient_id()

        spouse = Patient(
            patient_id=spouse_key,
            first_name="Alex",
            last_name="Doe",
        )

        # References a patient the previous effect creates. Effects are applied in
        # order, so the key resolves by the time this one is written.
        patient = Patient(
            patient_id="existing-patient-id",
            contacts=[
                PatientContact(
                    related_patient=spouse_key,
                    comments="Spouse — also a patient in Canvas",
                )
            ],
        )

        return [spouse.create(), patient.update()]
```

A `related_patient` contact carries no name of its own; Canvas shows the referenced patient's details instead.

### Setting a contact's relationship

A contact's relationship to the patient is a category in the `http://terminology.hl7.org/CodeSystem/v3-RoleCode` coding system, such as `MTH` (mother). Staff pick it under Categories on the patient's Contacts, and FHIR [RelatedPerson](/api/relatedperson/) and family portal access read it from there. A contact your plugin writes without a relationship category shows no relationship in family portal access.

To set the relationship, look up the coding with the [ContactCategory](/sdk/data-patient/#contactcategory) data model and send it in `categories` with any other categories the contact has:

```python
from canvas_sdk.effects.patient import Patient, PatientContact, PatientContactCategory
from canvas_sdk.handlers.base import BaseHandler
from canvas_sdk.v1.data import ContactCategory

RELATIONSHIP_SYSTEM = "http://terminology.hl7.org/CodeSystem/v3-RoleCode"


class MyHandler(BaseHandler):
    def compute(self):
        mother = ContactCategory.objects.filter(system=RELATIONSHIP_SYSTEM, code="MTH").first()
        emergency = ContactCategory.objects.filter(code="EMC").first()
        if mother is None or emergency is None:
            return []

        patient = Patient(
            patient_id="existing-patient-id",
            contacts=[
                PatientContact(
                    name="Jane Doe",
                    phone_number="5551234567",
                    categories=[
                        PatientContactCategory(
                            code=category.code, code_system=category.system, name=category.name
                        )
                        for category in (mother, emergency)
                    ],
                )
            ],
        )

        return [patient.update()]
```

Family portal access shows the names of the contact's relationship categories, capitalized and joined with commas, as in "Grandparent, Step parent". Other categories, such as an emergency contact, aren't part of the relationship. The relationship categories Canvas provides don't include a legal guardian code.

### Removing a contact

A removal needs the `contact_identifier` of the contact to remove and nothing else — no name or related patient, since neither is meaningful on a delete. Read the identifier from the [PatientContactPerson](/sdk/data-patient/#patientcontactperson) data model:

```python
from canvas_sdk.effects.patient import Patient, PatientContact
from canvas_sdk.handlers.base import BaseHandler
from canvas_sdk.v1.data import PatientContactPerson


class MyHandler(BaseHandler):
    def compute(self):
        patient_key = "existing-patient-key"
        contact = PatientContactPerson.objects.filter(
            patient__id=patient_key, name="Jane Doe"
        ).first()

        if contact is None:
            return []

        patient = Patient(
            patient_id=patient_key,
            contacts=[
                PatientContact(contact_identifier=str(contact.id), inactive=True)
            ],
        )

        return [patient.update()]
```

A single `contacts` list may mix all of these — additions, modifications and removals travel together in one effect.

## Setting Race and Ethnicity

`biological_race_codes` and `cultural_ethnicity_codes` each accept a list of code strings drawn from the [CDC Race and Ethnicity CodeSystem (CDCREC)](https://hl7.org/fhir/us/core/STU3.1.1/CodeSystem-cdcrec.html) — the same code set used by the [FHIR Patient API](/api/patient/). You can set both fields when creating or updating a patient, and you can supply more than one code per field.

Canvas recognizes the full CDCREC code set — both the OMB top-level categories below and the more specific detailed codes that roll up to them (for example, the race code `2108-9` "European" rolls up to `2106-3` "White", and the ethnicity code `2148-5` "Mexican" rolls up to `2135-2` "Hispanic or Latino"). The categories below are the most common values; see the CodeSystem for the complete list of detailed codes.

**Race** (`biological_race_codes`) — OMB top-level categories:

| Code      | Description                               |
| --------- | ----------------------------------------- |
| `1002-5`  | American Indian or Alaska Native          |
| `2028-9`  | Asian                                     |
| `2054-5`  | Black or African American                 |
| `2076-8`  | Native Hawaiian or Other Pacific Islander |
| `2106-3`  | White                                     |
| `2131-1`  | Other Race                                |

**Ethnicity** (`cultural_ethnicity_codes`) — OMB top-level categories:

| Code      | Description            |
| --------- | ---------------------- |
| `2135-2`  | Hispanic or Latino     |
| `2186-5`  | Not Hispanic or Latino |

```python
from canvas_sdk.effects.patient import Patient
from canvas_sdk.handlers.base import BaseHandler


class MyHandler(BaseHandler):
    def compute(self):
        patient = Patient(
            patient_id="existing-patient-uuid",
            biological_race_codes=["2106-3"],      # White
            cultural_ethnicity_codes=["2186-5"]    # Not Hispanic or Latino
        )

        return [patient.update()]
```

## Validation

The effect performs validation before execution to ensure data integrity:

1. **Required Fields**:
   - For creation: Validates that mandatory fields like `first_name` and `last_name` are provided
   - For updates: Requires `patient_id` to be provided and verifies the patient exists in the database
2. **Referenced Entity Validation**: Confirms that any referenced entities exist in the system:
   - Verifies that the specified default practice location exists
   - Ensures that the specified default provider exists
3. **Data Format Validation**: Ensures that provided values conform to expected formats:
   - Date fields must be valid dates
   - Enumerated types like `PersonSex`, `ContactPointSystem`, and `ContactPointUse` must contain valid values
   - On creation, if `patient_id` is supplied it must be a well-formed patient id (a 32-character hex string); otherwise validation raises
   - On creation, a supplied `patient_id` must not already belong to an existing patient; a duplicate id raises a validation error
4. **Update-Specific Validation**:
   - Validates that the patient exists before attempting updates
5. **Contact Validation** (see [Managing patient contacts](#managing-patient-contacts)):
   - Every contact that is not a removal must carry either `name` or `related_patient`
   - A removal (`inactive=True`) must carry `contact_identifier`
   - `contact_identifier` and `related_patient` must be UUIDs; on an update, `contact_identifier` must name a contact that belongs to this patient, and `related_patient` must name an existing patient
   - `phone_number` must be exactly 10 digits, and `email` must be a valid email address
   - `PatientContactCategory` requires `code`, `code_system` and `name`, and the coding must already exist in the instance — an unknown coding raises rather than being created

<br/>
<br/>
<br/>
