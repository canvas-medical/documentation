---
title: "Field Action Value"
slug: "effect-field-action-value"
excerpt: "Supply the text a command field action, such as Use standard sig, fills into its field."
hidden: false
---

Some command fields carry an action button that fills the field with suggested text. The sig field of a prescription shows **Use standard sig**, which fills in First Databank's (FDB) standard sig for the selected drug. Use the `FieldActionValue` effect to supply your own text for that button, such as your organization's preferred sig for a drug, or to hide the button.

Return a `FieldActionValue` from a handler for the [`COMMAND__FIELD_ACTION__VALUE`](/sdk/events/#command__field_action__value) event.

## Where field actions appear

The standard sig action, named `standard_sig`, is on the `sig` field of these commands:

- Prescribe
- Refill
- Adjust Prescription
- Medication Statement
- Change Medication

A plugin can supply the value of an action a field already has. It can't add an action to a field.

## How Canvas picks the value

Canvas sends `COMMAND__FIELD_ACTION__VALUE` each time it shows a field with an action on a staged command, to decide whether to offer the button. It shows the field again after a change to one of the command's other fields saves, so selecting a new drug asks for the sig again. When the user selects the button, Canvas sends the event once more to get the text to fill in. Because the event fires this often, keep your handler fast and free of side effects.

- When a handler returns a `FieldActionValue`, its `value` is what the button fills in. If several handlers return one, Canvas uses the last.
- A `value` of `None` hides the button for that command.
- When no handler returns a `FieldActionValue`, Canvas uses its own value: FDB's standard sig for the drug. FDB writes each sig for an age range, and Canvas offers the sig whatever the patient's age. Its hover preview shows that range in a caption above the sig, such as `FDB standard sig, ages 15 to 65`, so the prescriber can check it before accepting. Selecting the button fills in the sig alone. Canvas offers no value when:
  - The drug has no FDB code, or FDB has no sig for it.
  - FDB gives the sig no age range.
  - The FDB lookup fails or times out.

The [example](#example) below supplies a house sig for some drugs and leaves the rest to FDB.

The button shows only when it has text to fill in, and hovering over it previews that text. A plugin's value previews as written when it is a single line. A value of several lines previews its first line as a gray caption above the rest, like FDB's age range. Selecting the button still fills in the whole value. When the field already holds different text, Canvas asks the user before replacing it. The button is hidden while the field can't be edited.

Canvas saves the filled-in text as an update to the command, the same as an edit the user types. The command's `PRE_UPDATE` and `POST_UPDATE` events, such as `PRESCRIBE_COMMAND__POST_UPDATE` on the [Prescribe command](/sdk/events/#prescribe-command), each fire once for the fill.

## Event context

The event target is the command, and `self.event.target.id` is its id. The context holds:

| Key          | Type   | Description                                                        |
|--------------|--------|--------------------------------------------------------------------|
| `schema_key` | `str`  | The command's schema key, such as `"prescribe"`.                   |
| `field`      | `str`  | The field the action fills, such as `"sig"`.                       |
| `action`     | `str`  | The action's name, such as `"standard_sig"`.                       |
| `fields`     | `dict` | The command's current field values, as saved.                      |

The event also carries the [actor](/sdk/events/#event-actor), the user viewing the command.

## Methods

### apply() → Effect

Returns the effect with the payload `{"data": {"value": ...}}`.

## Attributes

| Attribute | Type          | Description                                                          | Required |
|-----------|---------------|----------------------------------------------------------------------|----------|
| `value`   | `str \| None` | The text the action fills into the field. `None` hides the action.  | Yes      |

## Example

The following handler fills Prescribe's sig with a house sig for drugs in a formulary, keyed by FDB code. For any other drug it returns nothing, so Canvas falls back to FDB's standard sig.

```python?partial=true
from canvas_sdk.effects import Effect
from canvas_sdk.effects.field_action_value import FieldActionValue
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler

FDB_SYSTEM = "http://www.fdbhealth.com/"

# FDB code -> the sig your organization prefers for that drug.
HOUSE_SIGS = {
    "206813": "Take 1 tablet by mouth every 6 hours as needed for pain. Max 6 tablets a day.",
}


class HouseStandardSig(BaseHandler):
    RESPONDS_TO = EventType.Name(EventType.COMMAND__FIELD_ACTION__VALUE)

    def compute(self) -> list[Effect]:
        context = self.event.context
        if context["schema_key"] != "prescribe" or context["action"] != "standard_sig":
            return []

        # The Prescribe command keeps the selected drug in its "prescribe" field.
        medication = context["fields"].get("prescribe") or {}
        codings = (medication.get("extra") or {}).get("coding") or []
        fdb_code = next(
            (str(coding["code"]) for coding in codings if coding.get("system") == FDB_SYSTEM),
            None,
        )

        if fdb_code not in HOUSE_SIGS:
            return []

        return [FieldActionValue(value=HOUSE_SIGS[fdb_code]).apply()]
```

To hide the button instead, return `FieldActionValue(value=None).apply()`.
