---
title: "Staff"
slug: "data-staff"
excerpt: "Canvas SDK Staff"
hidden: false
---

## Introduction

The `Staff` model represents a staff member in a Canvas instance.

To get a `Staff` object by it's identifier, use the `get` method:

```python
from canvas_sdk.v1.data.staff import Staff

staff = Staff.objects.get(id="4150cd20de8a470aa570a852859ac87e")
```

<!-- source: discussion #548 -->
To list every staff member, use `Staff.objects.all()`. When you need a stable cross-system mapping, prefer the immutable `dbid` (integer) and `id` (UUID) attributes over names, which can change:

```python
from canvas_sdk.v1.data.staff import Staff

staff = Staff.objects.all()

staff_dbids = [s.dbid for s in staff]
staff_ids = [s.id for s in staff]
```

<!-- source: discussion #780 -->
A command's `committer` is a [`CanvasUser`](/sdk/data-canvasuser), not a `Staff` record, so its `dbid` is the user's `dbid` — not the staff `dbid`. To resolve a committer back to the `Staff` record, look it up by `user`, not `dbid`:

```python?partial=true
from canvas_sdk.v1.data.staff import Staff

# command_instance.committer is a CanvasUser
staff = Staff.objects.get(user=command_instance.committer)
```

`Staff` objects are commonly used in related models, for example the `Task` model.
To see all of a staff member's assigned or created tasks, the following code can be used:

```python
from canvas_sdk.v1.data.staff import Staff

staff = Staff.objects.get(id="4150cd20de8a470aa570a852859ac87e")

staff.assignee_tasks.all()
# <QuerySet [<Task: Task object (3)>]>

staff.creator_tasks.all()
# <QuerySet [<Task: Task object (7)>]>
```

To show a Staff member's contact points (email, phone, etc.), the `telecom` attribute can be used. For example:

```python
from canvas_sdk.v1.data.staff import Staff

staff = Staff.objects.get(id="4150cd20de8a470aa570a852859ac87e")

[(t.system, t.value,) for t in staff.telecom.all()]
# [('phone', '8005551416'), ('email', 'support@canvasmedical.com')]
```

To show a `Staff` full name, credentialed name, the topmost clinical role or top role abbreviation use the properties `full_name`, `credentialed_name`, `top_clinical_role` or `top_role_abbreviation`.

```python
from canvas_sdk.v1.data.staff import Staff

staff = Staff.objects.get(id="4150cd20de8a470aa570a852859ac87e")
staff.full_name
# Larry Weed

staff.credentialed_name
# Larry Weed MD

staff.top_clinical_role.name
# Physician

staff.top_role_abbreviation
# MD
```

When a staff member holds more than one role, `top_clinical_role` looks only at roles in a clinical domain — those whose `domain` is `CLINICAL` or `HYBRID` — and returns the one with the highest `domain_privilege_level`. Administrative roles are never selected, even if they carry a higher privilege level. If the staff member has no clinical or hybrid roles, both `top_clinical_role` and `top_role_abbreviation` are `None`. Because `credentialed_name` appends `top_role_abbreviation`, it reflects the same highest-privilege clinical role.

To get `Staff` licenses. 

```python
from canvas_sdk.v1.data.staff import Staff

staff = Staff.objects.get(id="4150cd20de8a470aa570a852859ac87e")
staff.licenses.all()
# <QuerySet [<StaffLicense: CA License for Larry Weed>]>

```

## Finding staff who can e-prescribe

Canvas treats a staff member as able to e-prescribe when all three are true:

- **Active:** `active` is `True`.
- **Set up with Surescripts:** `spi_number` is set. This is the staff member's Surescripts prescriber ID.
- **A prescriber role:** the `internal_code` of their [`top_clinical_role`](#staffrole) is one of your instance's prescriber roles. The organization's [`PRESCRIBER_STAFF_ROLES` setting](/sdk/data-organization/#organizationsetting) lists them, and they default to `MD`, `DO`, `NP`, and `PA`.

The same rule decides who can be [assigned a refill request](/sdk/effect-update-refill-request/#choosing-an-assignee). To list these staff members:

```python
from canvas_sdk.v1.data.organization import Organization
from canvas_sdk.v1.data.staff import Staff

roles_setting = (
    Organization.objects.first().settings.filter(name="PRESCRIBER_STAFF_ROLES").first()
)
PRESCRIBER_ROLES = set(roles_setting.value) if roles_setting else {"MD", "DO", "NP", "PA"}


def can_eprescribe(staff: Staff) -> bool:
    role = staff.top_clinical_role
    return bool(
        staff.active
        and staff.spi_number
        and role is not None
        and role.internal_code in PRESCRIBER_ROLES
    )


prescribers = [
    staff
    for staff in Staff.objects.filter(active=True)
    .exclude(spi_number="")
    .prefetch_related("roles")
    if can_eprescribe(staff)
]
```

`prefetch_related("roles")` loads every staff member's roles in one query, since `top_clinical_role` reads them.

## Accessing the staff signature

The `signature_url` property returns a presigned S3 URL for securely accessing the staff member's signature file, when one is on file. If no signature has been uploaded, the property returns `None`.

```python
from canvas_sdk.v1.data.staff import Staff

staff = Staff.objects.get(id="4150cd20de8a470aa570a852859ac87e")

# Returns a presigned S3 URL (valid for 1 hour) or None
url = staff.signature_url
```

## Checking ID.me identity verification

When a staff member verifies their identity with ID.me, Canvas records the verification as a [`StaffIdentityVerification`](#staffidentityverification). Use these records to find out whether a prescriber has verified their identity, and when.

For how prescribers verify in Canvas, see [Verifying Your Identity with ID.me](https://help.canvasmedical.com/articles/2418476962-verifying-your-identity-with-id-me) in the Canvas Help Center. For how administrators prepare staff records and follow each prescriber's status, see [Verifying Prescriber Identity with ID.me](https://help.canvasmedical.com/articles/7242198818-verifying-prescriber-identity-with-id-me-administrators).

A staff member can verify more than once, so a staff member with at least one verification is verified. The `identity_verifications` accessor lists the newest `verified_at` first, so `first()` returns the latest verification, or `None` if the staff member has never verified:

```python
from canvas_sdk.v1.data.staff import Staff
from logger import log

staff = Staff.objects.get(id="4150cd20de8a470aa570a852859ac87e")

latest = staff.identity_verifications.first()
if latest:
    log.info(f"Verified with ID.me on {latest.verified_at}")
else:
    log.info("Not verified with ID.me")
```

To list every staff member with at least one verification in one query, filter `Staff` on the accessor:

```python
from canvas_sdk.v1.data.staff import Staff

verified_staff = Staff.objects.filter(identity_verifications__isnull=False).distinct()
```

When the name ID.me verified differs from the staff member's name in Canvas, the verification still counts, and its `name_mismatch` is `True`. Filter on it to find staff whose name in Canvas may need updating:

```python
from canvas_sdk.v1.data.staff import Staff

staff_to_update = Staff.objects.filter(identity_verifications__name_mismatch=True).distinct()
```

## Reading the auth groups a role assigns

A [Role](#role) is a role defined on your instance, such as a registered nurse or a physician. Each role can have role groups, and each [RoleGroup](#rolegroup) lists the [auth groups](#authgroup) Canvas adds a staff member to when they're given that role. When the role is taken away, Canvas removes those auth groups unless another of the staff member's roles also assigns them. Auth groups given to a staff member directly, outside any role, stay when their roles change, unless the change also removes that group. Changes to a role's groups apply to the staff who already hold it. Canvas gives an auth group added to the role to every holder. It takes an auth group removed from the role from each holder whose other roles don't assign it.

Each of a staff member's [StaffRole](#staffrole) records links to the `Role` it holds through `role`. To list the auth groups behind each of a staff member's roles:

```python
from canvas_sdk.v1.data import Staff

staff = Staff.objects.get(id="4150cd20de8a470aa570a852859ac87e")

staff_roles = staff.roles.select_related("role").prefetch_related("role__role_groups__groups")
for staff_role in staff_roles:
    for role_group in staff_role.role.role_groups.all():
        print(staff_role.role.name, [group.name for group in role_group.groups.all()])
```

To find the roles that assign a given auth group, start from the [AuthGroup](#authgroup):

```python
from canvas_sdk.v1.data import AuthGroup

group = AuthGroup.objects.get(name="Nurses")
roles = {role_group.role.name for role_group in group.role_groups.select_related("role")}
```

## Checking a staff member's permissions

A Canvas permission is named `app_label.codename`, for example `api.view_note`. To check whether a staff member holds one, call `has_permission` with the full name. It returns `True` or `False`:

```python
from canvas_sdk.v1.data import Staff

staff = Staff.objects.get(id="4150cd20de8a470aa570a852859ac87e")

if staff.has_permission("api.view_note"):
    ...
```

How `has_permission` decides:

- A staff member holds the permissions of their [auth groups](#authgroup) and any granted to their login directly. An active superuser holds every permission.
- A staff member with no login, or whose login or staff record is deactivated, holds no permissions.
- A name Canvas doesn't have, such as a misspelled one, returns `False` without an error.
- Each call runs one query against the current grants, so a change to the staff member's groups applies to the next call.

Each permission a staff member holds is a [StaffPermission](#staffpermission) record. To list a staff member's permissions, or to find the staff who hold a permission:

```python
from canvas_sdk.v1.data import Staff

staff = Staff.objects.get(id="4150cd20de8a470aa570a852859ac87e")
permissions = set(staff.permissions.values_list("permission", flat=True))

note_viewers = Staff.objects.filter(permissions__permission="api.view_note")
```

In plugin tests, grant a permission with `StaffPermissionFactory`:

```python
from canvas_sdk.test_utils.factories import StaffFactory, StaffPermissionFactory


def test_staff_can_view_notes() -> None:
    staff = StaffFactory.create()
    StaffPermissionFactory.create(staff=staff, permission="api.view_note")

    assert staff.has_permission("api.view_note")
```

`StaffPermissionFactory` doesn't check that the staff member is active, as Canvas does, so a test with a deactivated staff member still finds the permission.

## Attributes

### Staff

| Field Name                   | Type                                                                                            | Description                                                                                                                                         |
|------------------------------|-------------------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------|
| id                           | UUID                                                                                            | A 32-character dashless UUID. It's the same value as the `id` of the staff member's FHIR [Practitioner](/api/practitioner/) resource.               |
| dbid                         | Integer                                                                                         |                                                                                                                                                     |
| created                      | DateTime                                                                                        |                                                                                                                                                     |
| modified                     | DateTime                                                                                        |                                                                                                                                                     |
| prefix                       | String                                                                                          |                                                                                                                                                     |
| suffix                       | String                                                                                          |                                                                                                                                                     |
| first_name                   | String                                                                                          |                                                                                                                                                     |
| middle_name                  | String                                                                                          |                                                                                                                                                     |
| last_name                    | String                                                                                          |                                                                                                                                                     |
| maiden_name                  | String                                                                                          |                                                                                                                                                     |
| nickname                     | String                                                                                          |                                                                                                                                                     |
| previous_names               | JSON                                                                                            |                                                                                                                                                     |
| birth_date                   | Date                                                                                            |                                                                                                                                                     |
| sex_at_birth                 | [PersonSex](/sdk/data-enumeration-types/#personsex)                                             |                                                                                                                                                     |
| sexual_orientation_term      | String                                                                                          |                                                                                                                                                     |
| sexual_orientation_code      | String                                                                                          |                                                                                                                                                     |
| gender_identity_term         | String                                                                                          |                                                                                                                                                     |
| gender_identity_code         | String                                                                                          |                                                                                                                                                     |
| preferred_pronouns           | String                                                                                          |                                                                                                                                                     |
| biological_race_codes        | Array[String]                                                                                   |                                                                                                                                                     |
| biological_race_terms        | Array[String]                                                                                   |                                                                                                                                                     |
| cultural_ethnicity_codes     | Array[String]                                                                                   |                                                                                                                                                     |
| cultural_ethnicity_terms     | Array[String]                                                                                   |                                                                                                                                                     |
| last_known_timezone          | TimeZone                                                                                        |                                                                                                                                                     |
| active                       | Boolean                                                                                         |                                                                                                                                                     |
| primary_practice_location    | [PracticeLocation](/sdk/data-practicelocation/)                                                 |                                                                                                                                                     |
| npi_number                   | String                                                                                          |                                                                                                                                                     |
| nadean_number                | String                                                                                          |                                                                                                                                                     |
| group_npi_number             | String                                                                                          |                                                                                                                                                     |
| bill_through_organization    | Boolean                                                                                         |                                                                                                                                                     |
| tax_id                       | String                                                                                          |                                                                                                                                                     |
| tax_id_type                  | [TaxIDType](/sdk/data-enumeration-types/#taxidtype)                                             |                                                                                                                                                     |
| spi_number                   | String                                                                                          |                                                                                                                                                     |
| personal_meeting_room_link   | URL                                                                                             |                                                                                                                                                     |
| language                     | Language                                                                                        |                                                                                                                                                     |
| language_secondary           | Language                                                                                        |                                                                                                                                                     |
| schedule_column_ordering     | Integer                                                                                         |                                                                                                                                                     |
| state                        | JSON                                                                                            |                                                                                                                                                     |
| user                         | [CanvasUser](/sdk/data-canvasuser)                                                              |                                                                                                                                                     |
| signature                    | File (S3 key)                                                                                   |                                                                                                                                                     |
| supervising_team             | [Staff](#staff)[]                                                                               |                                                                                                                                                     |
| default_supervising_provider | [Staff](#staff)                                                                                 |                                                                                                                                                     |
| notes                        | Note[]                                                                                          |                                                                                                                                                     |
| supervised_notes             | Note[]                                                                                          |                                                                                                                                                     |
| creator_tasks                | [Task](/sdk/data-task/#task)[]                                                                  |                                                                                                                                                     |
| assignee_tasks               | [Task](/sdk/data-task/#task)[]                                                                  |                                                                                                                                                     |
| comments                     | [TaskComment](/sdk/data-task/#taskcomment)[]                                                    |                                                                                                                                                     |
| care_team_memberships        | [CareTeamMembership](/sdk/data-care-team/#careteammembership)[]                                 |                                                                                                                                                     |
| teams                        | [Team](/sdk/data-team/#team)[]                                                                  |                                                                                                                                                     |
| telecom                      | [StaffContactPoint](#staffcontactpoint)[]                                                       |                                                                                                                                                     |
| external_identifiers         | [StaffExternalIdentifier](#staffexternalidentifier)[]                                           |                                                                                                                                                     |
| metadata                     | [StaffMetadata](#staffmetadata)[]                                                               |                                                                                                                                                     |
| addresses                    | [StaffAddress](#staffaddress)[]                                                                 |                                                                                                                                                     |
| photos                       | [StaffPhoto](#staffphoto)[]                                                                     |                                                                                                                                                     |
| roles                        | [StaffRole](#staffrole)[]                                                                       |                                                                                                                                                     |
| permissions                  | [StaffPermission](#staffpermission)[]                                                           | The permissions the staff member holds                                                                                                              |
| licenses                     | [StaffLicense](#stafflicense)[]                                                                 |                                                                                                                                                     |
| lab_account_numbers          | [StaffLabAccountNumber](/sdk/data-lab-partner-and-test/#stafflabaccountnumber)[]                | The staff lab account numbers linked to this staff member. Doesn't include those set to apply to all staff at a location                         |
| letters                      | [Letter](/sdk/data-letter/#letter)[]                                                            |                                                                                                                                                     |
| interventions                | [Intervention](/sdk/data-campaign/#intervention)[]                                              |                                                                                                                                                     |
| imaging_orders               | [ImagingOrder](/sdk/data-imaging/#imagingorder)[]                                               |                                                                                                                                                     |
| service_requests             | [ServiceRequest](/sdk/data-service-request/#servicerequest)[]                                   | The service requests this staff member requested                                                                                                    |
| dme_orders                   | [DmeOrder](/sdk/data-dme/#dmeorder)[]                                                           |                                                                                                                                                     |
| detected_issue_mitigations   | [DetectedIssueMitigation](/sdk/data-detected-issue/#detectedissuemitigation)[]                  |                                                                                                                                                     |
| immunizations_given          | [Immunization](/sdk/data-immunization/#immunization)[]                                          |                                                                                                                                                     |
| consolidated_immunizations_given| [ConsolidatedImmunization](/sdk/data-immunization/#consolidatedimmunization)[]                  |                                                                                                                                                     |
| supervising_prescriptions    | [Prescription](/sdk/data-prescription/#prescription)[]                                          |                                                                                                                                                     |
| refill_requests              | [RefillRequest](/sdk/data-refill-request/#refillrequest)[]                                      |                                                                                                                                                     |
| default_patients             | [Patient](/sdk/data-patient/#patient)[]                                                         |                                                                                                                                                     |
| medication_history_responses | [MedicationHistoryResponse](/sdk/data-medication-history/#medicationhistoryresponse)[]          |                                                                                                                                                     |
| transmissions_delivered      | [MessageTransmission](/sdk/data-message/#messagetransmission)[]                                 |                                                                                                                                                     |
| integration_task_reviews     | [IntegrationTaskReview](/sdk/data-integration-task/#integrationtaskreview)[]                    |                                                                                                                                                     |
| document_annotations         | [DocumentAnnotation](/sdk/data-document-annotation/#documentannotation)[]                       | The document annotations the staff member saved |
| signed_document_annotations  | [DocumentAnnotation](/sdk/data-document-annotation/#documentannotation)[]                       | The document annotations that carry the staff member's signature |
| assignee_note_tasks          | [NoteTask](/sdk/data-task/#notetask)[]                                                          |                                                                                                                                                     |
| assigned_claims              | [Claim](/sdk/data-claim/#claim)[]                                                               |                                                                                                                                                     |
| appointment_set              | [Appointment](/sdk/data-appointment/#appointment)[]                                             |                                                                                                                                                     |
| prescription_set             | [Prescription](/sdk/data-prescription/#prescription)[]                                          |                                                                                                                                                     |
| note_set                     | [Note](/sdk/data-note/#note)[]                                                                  |                                                                                                                                                     |
| prescription_change_requests | [PrescriptionChangeRequest](/sdk/data-prescription-change-request/#prescriptionchangerequest)[] |                                                                                                                                                     |
| google_calendar_busy_blocks  | [GoogleCalendarBusyBlock](/sdk/data-google-calendar/#googlecalendarbusyblock)[]                 |                                                                                                                                                     |
| google_calendar_connection   | [GoogleCalendarConnection](/sdk/data-google-calendar/#googlecalendarconnection)                 |                                                                                                                                                     |
| identity_verifications       | [StaffIdentityVerification](#staffidentityverification)[]                                       |                                                                                                                                                     |
| full_name                    | String (computed)                                                                               | The staff member's first and last name, for example `Larry Weed`                                                                                    |
| credentialed_name            | String (computed)                                                                               | The staff member's full name suffixed with their topmost credential abbreviation, for example `Larry Weed MD`                                       |
| top_clinical_role            | [StaffRole](#staffrole) (computed)                                                              | The staff member's highest-ranking clinical role, selected by privilege level when they hold more than one, or `None` if they have no clinical role |
| top_role_abbreviation        | String (computed)                                                                               | The public credential abbreviation of `top_clinical_role`, for example `MD`, or `None` if there is no clinical role                                 |
| photo_url                    | String (computed)                                                                               | The URL of the staff member's photo, or a placeholder image URL                                                                                     |
| signature_url                | String (computed)                                                                               | A presigned S3 URL for the staff member's signature file, valid for 1 hour, or `None` if no signature is on file                                    |

### StaffContactPoint

| Field Name | Type                                                                  |
| ---------- | --------------------------------------------------------------------- |
| id         | UUID                                                                  |
| dbid       | Integer                                                               |
| created    | DateTime                                                              |
| modified   | DateTime                                                              |
| system     | [ContactPointSystem](/sdk/data-enumeration-types/#contactpointsystem) |
| value      | String                                                                |
| use        | String                                                                |
| use_notes  | String                                                                |
| rank       | Integer                                                               |
| state      | [ContactPointState](/sdk/data-enumeration-types/#contactpointstate)   |
| staff      | [Staff](#staff)                                                       |

### StaffAddress

| Field Name  | Type                                                    |
| ----------- | ------------------------------------------------------- |
| id          | UUID                                                    |
| dbid        | Integer                                                 |
| created     | DateTime                                                |
| modified    | DateTime                                                |
| line1       | String                                                  |
| line2       | String                                                  |
| city        | String                                                  |
| district    | String                                                  |
| state_code  | String                                                  |
| postal_code | String                                                  |
| use         | [AddressUse](/sdk/data-enumeration-types/#addressuse)   |
| type        | [AddressType](/sdk/data-enumeration-types/#addresstype) |
| longitude   | Float                                                   |
| latitude    | Float                                                   |
| start       | Date                                                    |
| end         | Date                                                    |
| country     | String                                                  |
| state       | String                                                  |
| staff       | [Staff](#staff)                                         |

### StaffLicense

| Field Name                          | Type                         |
|-------------------------------------|------------------------------|
| id                                  | UUID                         |      
| dbid                                | Integer                      |
| created                             | DateTime                     |
| modified                            | DateTime                     |
| staff                               | [Staff](#staff)              |
| issuing_authority_long_name         | String                       |
| issuing_authority_url               | URL                          |
| license_or_certification_identifier | String                       |
| issuance_date                       | Date                         |
| expiration_date                     | Date                         |
| license_type                        | [LicenseType](#license-type) |
| primary                             | Boolean                      |
| state                               | String                       |

### StaffPhoto

| Field Name | Type            |
| ---------- | --------------- |
| dbid       | Integer         |
| created    | DateTime        |
| modified   | DateTime        |
| staff      | [Staff](#staff) |
| url        | String          |
| title      | String          |

### StaffRole

| Field Name             | Type                       |
| ---------------------- | -------------------------- |
| dbid                   | Integer                    |
| created                | DateTime                   |
| modified               | DateTime                   |
| staff                  | [Staff](#staff)            |
| role                   | [Role](#role)              |
| internal_code          | String                     |
| public_abbreviation    | String                     |
| domain                 | [RoleDomain](#role-domain) |
| name                   | String                     |
| domain_privilege_level | Integer                    |
| permissions            | JSON                       |
| role_type              | [RoleType](#role-type)     |

### Role

| Field Name             | Type                                  |
| ---------------------- | ------------------------------------- |
| id                     | UUID                                  |
| dbid                   | Integer                               |
| created                | DateTime                              |
| modified               | DateTime                              |
| internal_code          | String                                |
| public_abbreviation    | String                                |
| domain                 | [RoleDomain](#role-domain)            |
| name                   | String                                |
| domain_privilege_level | Integer                               |
| permissions            | JSON                                  |
| role_type              | [RoleType](#role-type)                |
| role_groups            | QuerySet[[RoleGroup](#rolegroup)]     |
| staff_roles            | QuerySet[[StaffRole](#staffrole)]     |

### RoleGroup

The auth groups a [Role](#role) assigns to every staff member who holds it.

| Field Name | Type                                |
| ---------- | ----------------------------------- |
| id         | UUID                                |
| dbid       | Integer                             |
| role       | [Role](#role)                       |
| groups     | QuerySet[[AuthGroup](#authgroup)]   |

### AuthGroup

A named group of permissions that staff users belong to.

| Field Name  | Type                              |
| ----------- | --------------------------------- |
| dbid        | Integer                           |
| name        | String                            |
| role_groups | QuerySet[[RoleGroup](#rolegroup)] |

### RoleGroupGroup

The join between a [RoleGroup](#rolegroup) and an [AuthGroup](#authgroup). Reach the auth groups through the role group's `groups` attribute rather than querying this model.

| Field Name | Type                    |
| ---------- | ----------------------- |
| dbid       | Integer                 |
| role_group | [RoleGroup](#rolegroup) |
| group      | [AuthGroup](#authgroup) |

### StaffPermission

A permission a staff member holds, one record per staff member and permission, however many auth groups grant it.

| Field Name | Type            | Description                                                                                  |
| ---------- | --------------- | -------------------------------------------------------------------------------------------- |
| dbid       | Integer         | A key only. Look records up by `staff` and `permission`, because a lookup by `dbid` is slow. |
| staff      | [Staff](#staff) |                                                                                              |
| permission | String          | The permission as `app_label.codename`, for example `api.view_note`                          |

### StaffExternalIdentifier

| Field Name      | Type            |
| --------------- | --------------- |
| id              | UUID            |
| dbid            | Integer         |
| created         | DateTime        |
| modified        | DateTime        |
| staff           | [Staff](#staff) |
| use             | String          |
| identifier_type | String          |
| system          | String          |
| value           | String          |
| issued_date     | Date            |
| expiration_date | Date            |

```python
from canvas_sdk.v1.data.staff import Staff
from logger import log

staff_id = "4150cd20de8a470aa570a852859ac87e"
staff = Staff.objects.get(id=staff_id)

for identifier in staff.external_identifiers.all():
    log.info(f"Staff external identifier: {identifier.system}, {identifier.value}")
    # https://www.example.com - employee-001
```

<!-- source: discussion #1684 -->
`StaffExternalIdentifier` is the supported way to store and read an external system's ID on a Staff/Practitioner record (the equivalent of `PatientExternalIdentifier` for staff). Plugins read it from this data module and write to it with the [`CreateStaffExternalIdentifier`](/sdk/effect-staff-external-identifier/) effect. The FHIR `Practitioner.identifier` field carries only the NPI: Canvas stores the first identifier's value as the practitioner's NPI and ignores the rest, so an external ID sent there would replace the NPI. Use `StaffExternalIdentifier` instead.

### StaffMetadata

| Field Name | Type            |
| ---------- | --------------- |
| id         | UUID            |
| dbid       | Integer         |
| created    | DateTime        |
| modified   | DateTime        |
| staff      | [Staff](#staff) |
| key        | String          |
| value      | String          |

```python
from canvas_sdk.v1.data.staff import Staff
from logger import log

staff_id = "4150cd20de8a470aa570a852859ac87e"
staff = Staff.objects.get(id=staff_id)

for metadata in staff.metadata.all():
    log.info(f"{metadata.key}={metadata.value}")
```

`StaffMetadata` is a free-form key/value store on a staff member, mirroring
`PatientMetadata`. The `(staff, key)` pair is unique, so a given key has at most
one value per staff member; use the [`StaffMetadata` effect](/sdk/effect-staff-metadata/)
to upsert it from a plugin.

### StaffIdentityVerification

| Field Name    | Type            | Description                                                                                                                |
| ------------- | --------------- | -------------------------------------------------------------------------------------------------------------------------- |
| dbid          | Integer         |                                                                                                                            |
| created       | DateTime        |                                                                                                                            |
| modified      | DateTime        |                                                                                                                            |
| staff         | [Staff](#staff) | The staff member who verified their identity                                                                               |
| verified_at   | DateTime        | When the staff member completed the ID.me verification                                                                     |
| policy_scope  | String          | The ID.me policy, or assurance level, the verification met, for example `http://idmanagement.gov/ns/assurance/ial/2/aal/2` |
| name_mismatch | Boolean         | `True` when the name ID.me verified differs from the staff member's name in Canvas                                         |

## Enumeration types

### License Type

| Value         | Description   |
|---------------|---------------|
| CLIA          | CLIA          |
| DEA           | DEA           |
| PTAN          | PTAN          |
| STATE_LICENSE | State License |
| TAXONOMY      | Taxonomy      |
| SPI           | SPI           |
| OTHER         | Other         |

### Role Domain

| Value          | Abbreviation | Description    |
| -------------- | ------------ | -------------- |
| CLINICAL       | CLI          | Clinical       |
| ADMINISTRATIVE | ADM          | Administrative |
| HYBRID         | HYB          | Hybrid         |

### Role Type

| Value        | Description  |
| ------------ | ------------ |
| NON_LICENSED | Non-Licensed |
| LICENSED     | Licensed     |
| PROVIDER     | Provider     |

<br/>
<br/>
<br/>
