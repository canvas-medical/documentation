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

#### add_member(staff_id: str, role_system: str, role_code: str, lead: bool = False) → Effect

Adds a staff member to the patient's care team under a role. Returns a `CARE_TEAM__ADD_MEMBER` effect.

Identify the role by its coding: pass the `system` and `code` of an active [CareTeamRole](/sdk/data-care-team/#careteamrole). To list the roles your instance has, read `CareTeamRole.objects.filter(active=True)`, as [CareTeam](/sdk/data-care-team/#usage) shows.

| Parameter     | Type   | Description                                                                   |
| ------------- | ------ | ----------------------------------------------------------------------------- |
| `staff_id`    | `str`  | The id of the [staff member](/sdk/data-staff/#staff) to add.                  |
| `role_system` | `str`  | The role's coding system, such as `http://snomed.info/sct`.                   |
| `role_code`   | `str`  | The role's code in that system, such as `446050000`.                          |
| `lead`        | `bool` | Whether the member becomes the patient's care team lead. Defaults to `False`. |

The effect applies when:

- Exactly one active care team role has the given `role_system` and `role_code`.
- The staff member doesn't already have an active membership on the patient's care team.
- No other active member of the patient's care team holds the role.

If any of these isn't met when Canvas applies the effect, the care team doesn't change and the plugin isn't notified. To confirm the change, handle the care team membership events or read the patient's [care team](/sdk/data-care-team/) afterward.

When the staff member had an earlier membership that is no longer active, Canvas reactivates that membership with the new role instead of creating another one. With `lead=True`, the current lead stops being the lead and the new member takes over.

A new membership fires [CARE_TEAM_MEMBERSHIP_CREATED](/sdk/events/#care_team_membership_created). A reactivated membership, and a lead that loses the lead flag, fire [CARE_TEAM_MEMBERSHIP_UPDATED](/sdk/events/#care_team_membership_updated).

#### deactivate_member(staff_id: str) → Effect

Deactivates a staff member's active membership on the patient's care team. Returns a `CARE_TEAM__DEACTIVATE_MEMBER` effect.

| Parameter  | Type  | Description                                                                                    |
| ---------- | ----- | ---------------------------------------------------------------------------------------------- |
| `staff_id` | `str` | The id of a [staff member](/sdk/data-staff/#staff) with an active membership on the care team. |

Canvas sets the membership's `status` to `inactive` and clears its `lead` flag. The membership stays on the patient's record, so a later `add_member` for the same staff member reactivates it. The change fires [CARE_TEAM_MEMBERSHIP_UPDATED](/sdk/events/#care_team_membership_updated).

### Attributes

| Attribute    | Type  | Description                                                                  | Required |
| ------------ | ----- | ---------------------------------------------------------------------------- | -------- |
| `patient_id` | `str` | The id of the [patient](/sdk/data-patient/#patient) whose care team changes. | Yes      |

Patient and staff ids are dashless UUID strings, such as `5350cd20de8a470aa570a852859ac87e`.

### Validation

When a plugin builds the effect, the SDK checks that the patient and the staff member exist. For `add_member`, it also checks that exactly one active role has the given `role_system` and `role_code`. A missing patient or staff member is an error on `patient_id` or `staff_id`. A coding that matches no active role, or more than one, is an error on `role_code`.

### Changing a member's role

`add_member` doesn't change an active member's role. It also doesn't take a role from the member who holds it. To change roles, return a `deactivate_member` effect, then the `add_member` effects:

- To change a member's role, deactivate the member, then add them with the new role. Canvas reactivates their membership with that role.
- To give a role to another staff member, deactivate the member who holds it, then add the new staff member with that role. To keep the earlier member on the care team, add them again with another role.

Deactivating a member clears their `lead` flag, so pass `lead=True` again when you re-add the care team lead.

Canvas applies each effect separately, and an effect that fails doesn't stop the ones after it. If a later effect fails, the earlier ones stay applied, which can leave a member deactivated and the role unfilled. [Confirm the change](#confirming-a-change) after the handler runs.

### Confirming a change

Canvas applies a care team effect after the handler returns it, so the handler doesn't learn the result. When an effect doesn't meet the conditions for its method, the care team stays as it was, and the error appears in the [plugin logs](/sdk/plugin-logs/). A SimpleAPI handler's response is sent either way.

To confirm a change, read the patient's memberships through [CareTeamMembership](/sdk/data-care-team/#careteammembership). Read each membership's role from its `role` field, such as `membership.role.display`.

### Example Usage

The first handler adds a staff member to each new patient's care team as the primary care physician and care team lead. It identifies the role by its SNOMED CT coding. The second handler deactivates a staff member's active care team memberships when the staff member is deactivated.

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.care_team import CareTeamEffect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.v1.data import Staff
from canvas_sdk.v1.data.care_team import CareTeamMembershipStatus


class AssignPrimaryCarePhysician(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.PATIENT_CREATED)

    def compute(self) -> list[Effect]:
        """Add a primary care physician as the new patient's care team lead."""
        staff = Staff.objects.filter(active=True).first()
        if staff is None:
            return []

        effect = CareTeamEffect(patient_id=self.target)
        return [
            effect.add_member(
                staff_id=staff.id,
                role_system="http://snomed.info/sct",
                role_code="446050000",
                lead=True,
            )
        ]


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
