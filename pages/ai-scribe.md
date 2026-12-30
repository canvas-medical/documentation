---
permalink: /product-updates/ai-scribe/
layout: betas
title: "Beta | Hyperscribe V2"
date: 2026-09-20
---

{% include alert.html type="warning" content="<b>Beta participation:</b> Hyperscribe V2 is currently in a limited beta. Use the interest form at the bottom of this page to express interest and receive updates." %}

## Overview

Hyperscribe records a visit and turns the transcript into Canvas commands for the provider to review.

The Hyperscribe panel sits beside the chart while you record. When you finish, Hyperscribe generates a set of proposed commands. You can review the proposals individually, select several, or add them all at once.

Nothing is added to the chart until you add it. Commands go through the same path as commands entered manually, so once they're in the note there is no distinction between a Hyperscribe-generated command and one entered by hand.

## Try it

The panel below is the target beta interface using sample data. It walks through a visit from recording to finished note, with an in-app guide showing what to do next. The interface is still changing during the beta, so expect some differences between this preview and what you see in your instance.

<style>
/* The docs content column is capped at 800px (_scss/_pagelayout.scss), which is not enough
   room for a two-pane EHR. The frame is given a viewport 1/scale wider than the column and
   drawn at `scale`, so the app sees about 1140px. `width: calc(100% / var(--embed-scale))`
   is what keeps it responsive. Change --embed-scale and nothing else. */
.scribe-embed {
  --embed-scale: 0.65;
  --embed-height: 660px;
  width: 100%;
  height: var(--embed-height);
  overflow: hidden;
  border: 1px solid #ccc;
  background: #fff;
}
.scribe-embed iframe {
  width: calc(100% / var(--embed-scale));
  height: calc(var(--embed-height) / var(--embed-scale));
  transform: scale(var(--embed-scale));
  transform-origin: 0 0;
  border: 0;
  display: block;
}
</style>

<div class="scribe-embed">
  <iframe src="/assets/static/ai-scribe-preview.html"
          title="Hyperscribe interface preview"
          allow="clipboard-write"></iframe>
</div>

<a href="/assets/static/ai-scribe-preview.html" target="_blank" rel="noopener">Open in a new tab</a>
for the full-size version.

## What it does

- **Start from your day.** The Hyperscribe v2 pane lists your visits for the day. Select a
  visit's card to open it, then select **Record** when the patient is with you. Opening a
  visit doesn't turn on the microphone.
- **Record from the docked pane.** Pause, resume, and finish the recording while you move
  around Canvas. The recording stays with the visit. You can collapse the pane to its edge
  and still see that it's recording, with **Pause** and **Finish** at hand.
- **Finish ends the recording.** Selecting **Finish** closes the visit's transcript, and
  Hyperscribe drafts the note once from it. You can't resume recording a finished visit.
- **Stay on the visit when you change charts.** If you open another patient's chart while a
  visit is open, Hyperscribe keeps the visit and the recording continues. The pane shows a
  **Patient mismatch** notice with a **Follow chart** button, and it names the patient whose
  visit it holds.
- **Live transcript.** The transcript identifies who said each line and remains available
  after the visit.
- **Visit context.** On the visit's **Context** tab, add what the recording won't have.
  For example, paste a referral letter or outside records, or say why the patient is coming in. Hyperscribe
  uses it when it drafts the note and the suggestions. It isn't written to the chart, and
  you can't change it after you finish the recording.
- **Suggestions.** Suggestions are grouped into History, Exam, and Assessment & Plan.
  Add them individually, select several, or add everything at once. Dismissed suggestions
  move to a **Dismissed** section and can be restored. Until you commit a command in the
  note, you can undo adding it.
- **Updates to existing commands.** If a suggestion matches a command already in the note,
  Hyperscribe offers to update the existing command instead of creating a duplicate. This lets
  Hyperscribe fill the note type's existing template.
- **Editable free text.** Edit free-text values in the pane before adding them to the note.
  Fields backed by a code system, option set, date, or constrained number are shown but remain
  controlled by the note.
- **Evidence.** When a suggestion comes from a specific part of the conversation, Hyperscribe
  shows the relevant transcript text and links back to it.
- **Note instructions.** Administrators set the instructions Hyperscribe writes each part of
  the note with. When an administrator allows it, each provider can replace them with their
  own in the pane's preferences.

## Where Hyperscribe gets its context

- The **transcript**
- The **visit context** you enter for the visit
- The **note and agent instructions** your administrators set, and your own instructions
  when your administrator allows providers to override them
- The **note's existing commands**, letting you leverage already built templates and document as you are recording.
- The **patient's chart**, to identify when a proposal resembles something previously documented

### Audio source

Hyperscribe records from your browser's microphone, the one you allow when the browser asks
for microphone access. The browser's echo cancellation is on for the microphone.

- **In-person visits:** Hyperscribe hears the room through the microphone. Echo cancellation
  can suppress a speaker who is far from the microphone.
- **Virtual visits:** If you wear headphones, the microphone doesn't hear the other
  participant. Select **Include call audio**, or **Record with call audio** before you start
  recording. In the browser's sharing window, pick the tab the call plays in and turn on
  **Share tab audio**. Hyperscribe mixes the call's audio into the recording until you stop
  sharing or leave the visit. If the shared audio stays silent while you speak, the pane
  warns you that it detects no call audio.
- **Phone:** Open **Hyperscribe v2 mic** in the Canvas provider companion app to record a
  visit with your phone's microphone. The pane on your computer shows the transcript as you
  record.

If you run telehealth visits, test your setup before you rely on Hyperscribe for them, or
contact Canvas Support.

## Set up Hyperscribe v2

Administrators configure Hyperscribe v2 for the instance in **Hyperscribe v2 Admin**, which
opens from the provider menu. Each person sees only the tabs they can change:

| Tab | Who sees it | What it sets |
| --- | --- | --- |
| **Engine** | The instance administrator (the root Canvas user) | Which engine transcribes visits, whether each plugin's credentials are set, the installed plugin versions, and how the pane looks and behaves. |
| **Permissions** | The instance administrator and the staff they name | Which note types offer the pane, who can use Hyperscribe v2, and whether providers can override the note instructions. The instance administrator also chooses who else can change settings for everyone. |
| **Note style** | The instance administrator and the staff they name | The instructions Hyperscribe writes each part of the note with, for everyone or for one type of visit. |
| **Agents** | The instance administrator and the staff they name | Extra instructions for each agent that suggests chart entries, grouped as History, Exam, and Assessment & Plan. |

Hyperscribe v2 Admin opens on Engine for the instance administrator and on Permissions for
the staff they name. Other staff see no tabs. They're pointed to the pane's preferences,
where they set their own note instructions when providers are allowed to override them.

Everyone who opens Hyperscribe v2 Admin can select **Open the training**. It opens a guided
practice visit that runs the Hyperscribe v2 pane on a scripted patient, with no patient data.

## Request to join the beta

Complete the form below and our team will reach out with next steps. Participation requires a beta agreement and an up-to-date AI amendment.

<div style="width: 100%; overflow: hidden;"> <iframe src="https://canvas-medical.portal.usepylon.com/forms/hyperscribe-interest" title="Hyperscribe Interest Form" width="100%" height="500" frameborder="0" allow="clipboard-write" style="display: block; border: 0; width: 100%; max-width: 100%;" ></iframe> </div>




