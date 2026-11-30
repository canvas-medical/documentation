---
title: "CareTeam"
slug: "data-care-team"
excerpt: "Canvas SDK CareTeam"
hidden: false
---

## Introduction

The `CareTeam` model represents a collection of [Staff](/sdk/data-staff/#staff) that are responsible for the care of a [Patient](/sdk/data-patient/#patient).

## Usage

There are 2 data models associated with Care Teams - `CareTeamMembership` and `CareTeamRole`. The `CareTeamRole` model stores all of the available roles that are available to be filled by staff members (i.e. _Physician_, _Nurse Practitioner_, etc.). For example, the following code will show the names of active roles that are available in a Canvas instance:

```python
>>> from canvas_sdk.v1.data.care_team import CareTeamRole
>>> active_care_team_roles = CareTeamRole.objects.filter(active=True)
>>> role_names = [role.display for role in active_care_team_roles]
>>> print(role_names)
['Primary care physician', 'Physician', 'Physician assistant', 'Nurse practitioner', 'Health coach', 'Care coordinator']
```

The `CareTeamMembership` model connects patients, staff members and their associated roles to make up the assembly of a patient's Care Team. To retrieve staff members and their respective roles on a patient's care team, the `care_team_memberships` attribute available on a [Patient](/sdk/data-patient/#patient) instance can be used:

```python
>>> from canvas_sdk.v1.data.patient import Patient
>>> patient_1 = Patient.objects.get(id="a74592ae8a6c4d0ebe0799d3fb3713d1")
>>> patient_1_care_team = patient_1.care_team_memberships.all()
>>> print([(ctm.role.display, ctm.staff,) for ctm in patient_1_care_team])
[('Primary care physician', <Staff: Steven Magee>), ('Nurse practitioner', <Staff: Annalies Hines>), ('Physician assistant', <Staff: Erik McDonald>)]
```

To add a staff member to a patient's care team or deactivate a member from a plugin, return a [CareTeamEffect](/sdk/effect-care-team/#careteameffect).

### External care team members

A care team can also include external members — providers who are not [Staff](/sdk/data-staff#staff) on the Canvas instance. An external membership has no `staff`. Instead, its `organizational_entity` links to an [OrganizationalEntity](/sdk/data-organizational-entity/#organizationalentity) that describes the external provider. When that entity is a [ServiceProvider](/sdk/data-serviceprovider/#service-provider), the membership's `service_provider` property resolves directly to it, so you can read the provider's contact details — such as `business_fax` — without leaving the plugin.

```python
>>> from canvas_sdk.v1.data.patient import Patient
>>> patient_1 = Patient.objects.get(id="a74592ae8a6c4d0ebe0799d3fb3713d1")
>>> external_member = patient_1.care_team_memberships.filter(staff__isnull=True).first()
>>> external_member.service_provider.business_fax
'18005551234'
```

The `service_provider` property returns `None` for internal (staff-backed) memberships, and for external members whose organizational entity is not a `Service Provider`.

## Filtering

The `filter` method can be used to filter by desired attributes. The following examples show commonly used operations to filter care team data:

**Find a patient's care team lead**

```python
>>> from canvas_sdk.v1.data.patient import Patient
>>> from canvas_sdk.v1.data.care_team import CareTeamMembershipStatus
>>> patient_1 = Patient.objects.get(id="a74592ae8a6c4d0ebe0799d3fb3713d1")
>>> patient_1_care_team_lead = patient_1.care_team_memberships.filter(lead=True, status=CareTeamMembershipStatus.ACTIVE).first()
>>> assert patient_1_care_team_lead is not None
>>> print((patient_1_care_team_lead.staff, patient_1_care_team_lead.role,))
(<Staff: Steven Magee>, <CareTeamRole: Primary care physician>)
```

**Find all Patients that have a Certain Staff Member on their Care Team**

```python
>>> from canvas_sdk.v1.data.staff import Staff
>>> from canvas_sdk.v1.data.care_team import CareTeamMembershipStatus
>>> staff_member = Staff.objects.get(id="3640cd20de8a470aa570a852859ac87e")
>>> staff_care_teams = staff_member.care_team_memberships.filter(status=CareTeamMembershipStatus.ACTIVE)
>>> print([(ctm.patient, ctm.lead,) for ctm in staff_care_teams])
[(<Patient: Danny Boy>, True), (<Patient: Sally Mae>, False)]
```

## Attributes

### CareTeamRole

| Field Name    | Type                                                            |
| ------------- | --------------------------------------------------------------- |
| dbid          | Integer                                                         |
| created       | DateTime                                                        |
| modified      | DateTime                                                        |
| system        | String                                                          |
| version       | String                                                          |
| code          | String                                                          |
| display       | String                                                          |
| user_selected | BooleanField                                                    |
| active        | Boolean                                                         |
| care_teams    | [CareTeamMembership](/sdk/data-care-team/#careteammembership)[] |

### CareTeamMembership

| Field Name            | Type                                                                                | Description                                                                                                           |
|-----------------------|-------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------|
| id                    | UUID                                                                                |                                                                                                                       |
| dbid                  | Integer                                                                             |                                                                                                                       |
| created               | DateTime                                                                            |                                                                                                                       |
| modified              | DateTime                                                                            |                                                                                                                       |
| patient               | [Patient](/sdk/data-patient/#patient)                                               |                                                                                                                       |
| staff                 | [Staff](/sdk/data-staff#staff)                                                      |                                                                                                                       |
| role                  | [CareTeamRole](#careteamrole)                                                       |                                                                                                                       |
| organizational_entity | [OrganizationalEntity](/sdk/data-organizational-entity/#organizationalentity)       |                                                                                                                       |
| status                | [CareTeamMembershipStatus](#careteammembershipstatus)                               |                                                                                                                       |
| lead                  | Boolean                                                                             |                                                                                                                       |
| role_code             | String                                                                              |                                                                                                                       |
| role_system           | String                                                                              |                                                                                                                       |
| role_display          | String                                                                              |                                                                                                                       |
| service_provider      | [ServiceProvider](/sdk/data-serviceprovider/#service-provider) \| `None` (computed) | The external provider for this membership, resolved through its `organizational_entity`; `None` for internal members. |

For external (non-staff) members, `staff` is empty and `organizational_entity` links to the external provider.

## Enumeration types

### CareTeamMembershipStatus

| Value            | Label            |
| ---------------- | ---------------- |
| proposed         | Proposed         |
| active           | Active           |
| suspended        | Suspended        |
| inactive         | Inactive         |
| entered-in-error | Entered in Error |
