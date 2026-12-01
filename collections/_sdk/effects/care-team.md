---
title: "Care Team"
slug: "effect-care-team"
excerpt: "Add a staff member to a patient's care team, or deactivate a member, from a plugin."
hidden: false
---

The care team effects change who is on a patient's [care team](/sdk/data-care-team/). A plugin can assign a staff member to a patient under a role, make that member the care team lead, and later deactivate the membership. Canvas records these changes the same way as edits made in the chart's care team editor.

## CareTeamEffect

An effect class for performing actions on a patient's care team. Instantiate it with a `patient_id`, then call a method to add or deactivate a member.

### Methods

#### add_member(staff_id: UUID \| str, role_id: int, lead: bool = False) → Effect

Adds a staff member to the patient's care team under a role. Returns a `CARE_TEAM__ADD_MEMBER` effect.

| Parameter  | Type          | Description                                                                                                  |
| ---------- | ------------- | ------------------------------------------------------------------------------------------------------------ |
| `staff_id` | `UUID \| str` | The id of the [staff member](/sdk/data-staff/#staff) to add.                                                 |
| `role_id`  | `int`         | The `dbid` of an active [CareTeamRole](/sdk/data-care-team/#careteamrole).                                   |
| `lead`     | `bool`        | Whether the member becomes the patient's care team lead. Defaults to `False`.                                |

The effect applies when:

- The staff member doesn't already have an active membership on the patient's care team.
- No other active member of the patient's care team holds the role.

When the staff member had an earlier membership that is no longer active, Canvas reactivates that membership with the new role instead of creating another one. With `lead=True`, the current lead stops being the lead and the new member takes over.

A new membership fires [CARE_TEAM_MEMBERSHIP_CREATED](/sdk/events/#care_team_membership_created). A reactivated membership, and a lead that loses the lead flag, fire [CARE_TEAM_MEMBERSHIP_UPDATED](/sdk/events/#care_team_membership_updated).

#### deactivate_member(staff_id: UUID \| str) → Effect

Deactivates a staff member's active membership on the patient's care team. Returns a `CARE_TEAM__DEACTIVATE_MEMBER` effect.

| Parameter  | Type          | Description                                                                                   |
| ---------- | ------------- | --------------------------------------------------------------------------------------------- |
| `staff_id` | `UUID \| str` | The id of a [staff member](/sdk/data-staff/#staff) with an active membership on the care team. |

Canvas sets the membership's `status` to `inactive` and clears its `lead` flag. The membership stays on the patient's record, so a later `add_member` for the same staff member reactivates it. The change fires [CARE_TEAM_MEMBERSHIP_UPDATED](/sdk/events/#care_team_membership_updated).

### Attributes

| Attribute    | Type          | Description                                                                    | Required |
| ------------ | ------------- | ------------------------------------------------------------------------------ | -------- |
| `patient_id` | `UUID \| str` | The id of the [patient](/sdk/data-patient/#patient) whose care team changes.   | Yes      |

Patient and staff ids are dashless UUIDs, such as `5350cd20de8a470aa570a852859ac87e`. A `UUID` object is converted to that form for you.

### Validation

When a plugin builds the effect, the SDK checks that the patient and the staff member exist. For `add_member`, it also checks that the role exists and is active. Each failed check is reported as an error on its own field: `patient_id`, `staff_id`, or `role_id`.

### Confirming a change

Canvas applies a care team effect after the handler returns it, so the handler doesn't learn the result. When an effect doesn't meet the conditions for its method, the care team stays as it was, and the error appears in the [plugin logs](/sdk/plugin-logs/). A SimpleAPI handler's response is sent either way.

To confirm a change, read the patient's memberships through [CareTeamMembership](/sdk/data-care-team/#careteammembership). Read each membership's role from its `role` field, such as `membership.role.display`, not from `role_display`.

### Example Usage

The first handler adds a staff member to each new patient's care team as the primary care physician and care team lead. It looks up the role by its SNOMED CT code, then passes the role's `dbid` to `add_member`. The second handler deactivates a staff member's active care team memberships when the staff member is deactivated.

```python?partial=true
from canvas_sdk.effects import Effect
from canvas_sdk.effects.care_team import CareTeamEffect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.v1.data import Staff
from canvas_sdk.v1.data.care_team import CareTeamMembershipStatus, CareTeamRole


class AssignPrimaryCarePhysician(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.PATIENT_CREATED)

    def compute(self) -> list[Effect]:
        """Add a primary care physician as the new patient's care team lead."""
        role = CareTeamRole.objects.get(
            code="446050000", system="http://snomed.info/sct", active=True
        )
        staff = Staff.objects.filter(active=True).first()
        if staff is None:
            return []

        effect = CareTeamEffect(patient_id=self.target)
        return [effect.add_member(staff_id=staff.id, role_id=role.dbid, lead=True)]


class RemoveFromCareTeam(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.STAFF_DEACTIVATED)

    def compute(self) -> list[Effect]:
        """Deactivate a staff member's active care team memberships when they leave."""
        staff = Staff.objects.get(id=self.target)
        memberships = staff.care_team_memberships.filter(
            status=CareTeamMembershipStatus.ACTIVE
        )

        return [
            CareTeamEffect(patient_id=membership.patient.id).deactivate_member(staff_id=staff.id)
            for membership in memberships
        ]
```

<br/>
<br/>
<br/>
