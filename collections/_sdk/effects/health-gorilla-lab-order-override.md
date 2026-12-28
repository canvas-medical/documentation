---
title: "Health Gorilla Lab Order Override"
slug: "effect-health-gorilla-lab-order-override"
excerpt: "Inject FHIR-shaped values into the outbound Health Gorilla lab-order payload from a plugin handler."
hidden: true
---

The `HealthGorillaLabOrderOverride` effect lets a plugin inject FHIR-shaped values
(account numbers, bill-to, performer organization, sub-tenant, location)
into Canvas's outbound Health Gorilla lab-order payload at order-send time.
It is returned from a handler of the
[`LAB_ORDER_COMMAND__PRE_SEND`](/sdk/events/) event, which fires from Canvas
right before the FHIR `RequestGroup` is built and POSTed to Health Gorilla.

This is the supported way to drive lab-order routing from plugin-owned
state (for example, a partner-specific lab account selected in a custom
chart UI) without putting any partner/tenant concept into Canvas core.

Build a `HealthGorillaLabOrderOverride` with the [attributes](#attributes) you want to override, then return its `apply()` from your handler.

## Methods

### apply() → Effect

Overrides the outbound lab-order payload with every attribute you set. No attribute is required.

## Behavior

Each field on the effect is independently optional. A field set to a
non-`None` value overrides Canvas's default resolution for that field; a
field left as `None` (the default) means **no override** — Canvas falls
through to its existing resolution path for that field.

Multiple plugins may return overrides for the same order. When two effects
set the same field, the later one wins.

## Attributes

| Attribute                       | Type   | Description                                                                                                              | Required |
| ------------------------------- | ------ | ------------------------------------------------------------------------------------------------------------------------ | -------- |
| practitioner_account_number     | str    | Stamped on the contained `Practitioner.identifier` (Account Number).                                                     | No       |
| organizational_account_number   | str    | Stamped on the contained authorizing `Organization.identifier` (Account Number).                                         | No       |
| hg_organization_id              | str    | Health Gorilla facility id (`f-...`) used for the `requestgroup-performer` reference. Skips the lab-name catalog lookup. | No       |
| hg_tenant_id                    | str    | Health Gorilla sub-tenant Organization id. With `hg_tenant_id` alone, adds a `requestgroup-authorizedBy` reference to `Organization/t-{tenant_id}`. With both `hg_tenant_id` and `hg_location_id` set, the reference is `Organization/tl-{tenant_id}-{location_id}` (the HG sub-tenant location form). | No       |
| hg_location_id                  | str    | Health Gorilla tenant-location id. Combined with `hg_tenant_id` to produce a `tl-` `requestgroup-authorizedBy` reference. Has no effect on its own. Get the id from the Health Gorilla [Location search](#find-a-locations-id). | No       |
| hg_practitioner_id              | str    | Health Gorilla Practitioner id, appended as an additional identifier on the contained Practitioner with system `https://www.healthgorilla.com`. Use when the ordering provider is registered with HG and you want to surface that registration on the outbound order alongside the NPI. | No       |
| bill_to_code                    | [BillToCode](#billtocode) | Explicit `Account.type` coding. Overrides the existing coverage-derived inference.                  | No       |

### BillToCode

`bill_to_code` is constrained to one of four Health-Gorilla–recognized codes.
It is a Pydantic `Literal`, so attempting to construct the effect with any
other value raises a `ValidationError` at construction time.

| Value         | HG `Account.type.coding.code` | Display       |
| ------------- | ----------------------------- | ------------- |
| `self`        | `self`                        | Client        |
| `patient`     | `patient`                     | Patient       |
| `guarantor`   | `guarantor`                   | Guarantor     |
| `thirdParty`  | `thirdParty`                  | Third Party   |

When `bill_to_code` is `patient` or `guarantor`, Canvas attaches the
appropriate `guarantor` reference to the FHIR `Account` automatically.

## Example

```python
from canvas_generated.messages.events_pb2 import EventType
from canvas_sdk.effects.lab_order import HealthGorillaLabOrderOverride
from canvas_sdk.handlers import BaseHandler


class InjectPartnerLabAccount(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.LAB_ORDER_COMMAND__PRE_SEND)

    def compute(self):
        # Resolve the selected lab account from plugin-owned state — for
        # example, a custom-model row keyed off the note's partner_slug
        # stored in note.related_data.
        account = self.resolve_lab_account_for_note(self.event.target)
        if account is None:
            return []

        return [HealthGorillaLabOrderOverride(
            practitioner_account_number=account.practitioner_account_number,
            organizational_account_number=account.organizational_account_number,
            hg_organization_id=account.hg_organization_id,
            hg_tenant_id=account.tenant_id or None,
            hg_location_id=account.location_id or None,
            bill_to_code="self",
        ).apply()]
```

## Route orders by practice location

When several Canvas practice locations share one Health Gorilla tenant, return `hg_tenant_id` and `hg_location_id` for each order so the requisition prints the ordering site's address. An order without a `requestgroup-authorizedBy` reference prints the tenant's default location, whichever practice location placed it.

{% include alert.html type="info" content="The location sets the address on the printed requisition, not the practice name. Health Gorilla prints the top-level organization name on every requisition, so orders from different locations show the same name. If each location needs its own practice name on the requisition, ask Health Gorilla about a separate account for each one." %}

### Find a location's id

List the tenant's locations with the Health Gorilla FHIR API [Location search](https://developer.healthgorilla.com/reference/location). The request needs a Health Gorilla OAuth token with the `location.read` scope:

```text
GET {base}/fhir/R4/Location?organization=t-{tenantID}
```

Each location in the result has an `id` of the form `tl-{tenantID}-{locationID}`. Set `hg_location_id` to the `{locationID}` part. Canvas builds the `tl-{tenantID}-{locationID}` reference from `hg_tenant_id` and `hg_location_id`.

### Map practice locations in plugin configuration

Declare the tenant id and the location map as [variables](/sdk/canvas_manifest/#variables) in `CANVAS_MANIFEST.json`:

```json
{
  "variables": [
    {"name": "HG_TENANT_ID"},
    {"name": "HG_LOCATION_IDS"}
  ]
}
```

Set `HG_LOCATION_IDS` with [`canvas config set`](/sdk/canvas_cli/#canvas-config-set) to a JSON object that maps each [PracticeLocation](/sdk/data-practicelocation/#practicelocation) `id` to its Health Gorilla location id, for example:

```json
{"<practice-location-id>": "<health-gorilla-location-id>"}
```

The handler reads the order's practice location from its note's [`location`](/sdk/data-note/#note) and returns the matching ids:

```python
import json

from canvas_generated.messages.events_pb2 import EventType
from canvas_sdk.effects.lab_order import HealthGorillaLabOrderOverride
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.v1.data.lab import LabOrder


class RouteLabOrderByLocation(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.LAB_ORDER_COMMAND__PRE_SEND)

    def compute(self):
        order = LabOrder.objects.get(id=self.event.target.id)
        location = order.note.location if order.note else None
        if location is None:
            return []

        hg_location_ids = json.loads(self.secrets["HG_LOCATION_IDS"])
        hg_location_id = hg_location_ids.get(str(location.id))
        if hg_location_id is None:
            # No mapping: Health Gorilla uses the tenant's default location.
            return []

        return [HealthGorillaLabOrderOverride(
            hg_tenant_id=self.secrets["HG_TENANT_ID"],
            hg_location_id=hg_location_id,
        ).apply()]
```

To route the account numbers in the [example](#example) by location as well, pass the mapped `hg_location_id` to that effect in place of `account.location_id`.

## Related

- [`LAB_ORDER_COMMAND__PRE_SEND`](/sdk/events/) event — fires this effect's host
- [Health Gorilla multi-tenant Organization model](https://developer.healthgorilla.com/docs/organization-2)
- [HG `RequestGroup` profile](https://developer.healthgorilla.com/docs/requestgroup)
