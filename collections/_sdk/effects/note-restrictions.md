---
title: "Note Restrictions Effect"
slug: "effect-note-restrictions"
excerpt: "Control access to notes in real time using plugin-driven restriction effects."
hidden: false
---

The `NoteRestrictionsEffect` and `NoteRestrictionsUpdatedEffect` allow plugins to restrict access to notes and push real-time permission updates to connected clients.

- **`NoteRestrictionsEffect`** — returned by a plugin in response to a `GET_NOTE_RESTRICTIONS` event. It tells the Canvas UI whether the requesting user should see a banner, have the note content blurred, or have editing disabled.
- **`NoteRestrictionsUpdatedEffect`** — emitted by a plugin at any time to signal that restrictions for a specific note have changed, causing all connected clients viewing that note to immediately refetch their restrictions.

---

## NoteRestrictionsEffect

To restrict a note for the requesting user, build a `NoteRestrictionsEffect` and return its `apply()` from your handler.

### Methods

#### apply() → Effect

Applies the restrictions to the user who opened the note. No attribute is required; an effect with none set leaves the note unrestricted.

### How it works

Every time a note is opened (or its restrictions are refetched), Canvas fires a `GET_NOTE_RESTRICTIONS` event targeting that note's external ID. Plugins that subscribe to this event can return a `NoteRestrictionsEffect` to control what the user sees.

If no plugin returns a `NoteRestrictionsEffect`, the note is unrestricted by default.

### Event payload

| Property          | Value        | Description                                                                                                                                        |
|-------------------|--------------|----------------------------------------------------------------------------------------------------------------------------------------------------|
| `event.target.id` | `str` (UUID) | The `id` of the note being accessed. Use this to look up the note or its metadata.                                            |
| `event.actor.id`  | `str` (int)  | The database ID of the authenticated user requesting the note. Use `Staff.objects.filter(user__dbid=event.actor.id)` to resolve to a staff record. |
| `event.context`   | `{}`         | Empty — no additional context is provided.                                                                                                         |

### Attributes

| Attribute         | Type            | Description                                                                                                                                                     | Required |
|-------------------|-----------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------|----------|
| `restrict_access` | `bool`          | Whether the requesting user is restricted from editing this note. Defaults to `False`.                                                                          | No       |
| `blur_content`    | `bool`          | Whether the note body should be blurred for the requesting user. Takes effect only when `restrict_access` is `True`. Defaults to `False`.                       | No       |
| `banner_message`  | `str` \| `None` | Message shown in the warning banner at the top of the note. The banner appears only when `restrict_access` is `True`. If `None`, a default "This note is currently restricted." message is displayed. Defaults to `None`. | No       |

### What the restrictions control

- **`restrict_access` stops edits.** Before saving a change to the note's body or to a letter in the note, Canvas sends `GET_NOTE_RESTRICTIONS` for the user making the change and refuses the change when `restrict_access` is `True`. In the chart, the note also opens read-only for that user. For these checks Canvas waits up to 10 seconds for an answer. If the plugin runner errors or doesn't answer in time, the change is allowed.
- **`blur_content` and `banner_message` change only the display.** The chart blurs the note body in the user's browser and shows the banner. The note's content is still sent to the browser, so the user can read it with the browser's developer tools.
- **Other ways of reading the note don't check restrictions.** For example, the FHIR API returns a note's data without sending `GET_NOTE_RESTRICTIONS`.

{% include alert.html type="warning" content="A note restriction is not a read permission. Blurring a note does not prevent the restricted user from receiving its content." %}

### Example

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.note.restrictions import NoteRestrictionsEffect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler


class NoteAccessHandler(BaseHandler):
    """Restrict access to notes based on custom business logic."""

    RESPONDS_TO = EventType.Name(EventType.GET_NOTE_RESTRICTIONS)

    def compute(self) -> list[Effect]:
        note_id = self.event.target.id
        actor_id = self.event.actor.id

        if not self.user_can_access(note_id, actor_id):
            return [
                NoteRestrictionsEffect(
                    restrict_access=True,
                    blur_content=True,
                    banner_message="You do not have permission to view this note.",
                ).apply()
            ]

        return []

    def user_can_access(self, note_id: str, actor_id: str) -> bool:
        # Custom access logic here
        ...
```

---

## NoteRestrictionsUpdatedEffect

To push a restriction change to everyone viewing a note, build a `NoteRestrictionsUpdatedEffect` and return its `apply()` from your handler.

### Methods

#### apply() → Effect

Tells every client viewing the note to refetch its restrictions.

- `note_id` is required.

### How it works

When a plugin performs an action that changes whether a note is restricted (e.g. writing an edit lock to `NoteMetadata`, updating an access rule), it can emit a `NoteRestrictionsUpdatedEffect`. Canvas will broadcast a WebSocket notification to all clients currently viewing that note, causing them to refetch their restrictions immediately — no page reload required.

### Attributes

| Attribute | Type         | Description                                         | Required |
|-----------|--------------|-----------------------------------------------------|----------|
| `note_id` | `str` (UUID) | The id of the note whose restrictions have changed. | Yes      |

### Example

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.note.restrictions import NoteRestrictionsUpdatedEffect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.v1.data import NoteMetadata


class NoteAccessChangedHandler(BaseHandler):
    """Broadcast a real-time restriction update after note metadata changes."""

    RESPONDS_TO = EventType.Name(EventType.NOTE_METADATA_UPDATED)

    def compute(self) -> list[Effect]:
        note_id = (
            NoteMetadata.objects
            .filter(id=self.event.target.id)
            .values_list("note__id", flat=True)
            .first()
        )
        if not note_id:
            return []

        return [NoteRestrictionsUpdatedEffect(note_id=str(note_id)).apply()]
```

---

## Common use cases

- **Concurrent edit protection**: prevent multiple providers from editing the same note simultaneously. The second user sees a banner and disabled inputs until the first provider's session expires.
- **Role-based note type access**: restrict certain note types, such as sensitive clinical notes, to a specific set of staff members.
- **Sensitive note hiding**: blur the content of notes that hold sensitive information, so other users don't see it on screen. The blur is a display setting, as described in [What the restrictions control](#what-the-restrictions-control).

For full working implementations of these patterns, see the [**note-timeline-restrictions**](https://github.com/canvas-medical/canvas-plugins/tree/main/example-plugins/note-timeline-restrictions) example plugin, which covers concurrent edit locking, role-based access via a dashboard, automatic lock expiry via a cron job, and real-time updates.

<br/>
<br/>
<br/>
