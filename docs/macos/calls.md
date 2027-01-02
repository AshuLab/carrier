# Calls

A voice call with Carrier: the person talks, and an operator answers aloud, reads their sessions and writes to them.
Why it is built this way: [ADR 0114](../adr/sessions/0114-a-voice-call-is-a-session-that-speaks-and-the-voice-stays-on-the-mac.md) and [ADR 0115](../adr/sessions/0115-each-call-is-a-session-of-its-own-with-its-own-folder-and-age.md).

## Making a call

You need a Claude or Codex account in Carrier on this Mac, a microphone, and about 700 MB free for the models.

1. Press **Call** at the foot of the sidebar, or in the menu bar.
   The first time, Carrier says how much it has to download and asks before it does; then macOS asks for the microphone.
2. Wait for the greeting, then talk: "how are my sessions going?", "what did the login one find?", "tell it to open the pull request", "start a session that updates the dependencies".
3. Say "stop" to stop what it is doing, talk over it to cut it, or press the microphone to mute.
4. Hang up with the red handset.
   The conversation stays in Settings › Calls › History.

To call from any app, record a shortcut for Call in Settings › Calls: it has none at first, because its keys would be taken from every app.

A call uses the quota of the account that answers.
The operator can write to your sessions only in answer to something you said, and what it needs permission for shows in the call.

## What the person sees

- **Call** is at the sidebar's foot, between Settings and Usage.
  In a call it grows to hold mute, the time with the voice moving at its sides, and hang up.
  It says what the call is doing, or why it stopped, until the person hangs up.
- **The floating control** is the same one over the other apps, on every Space, while the sidebar is not in sight.
  It shows what the operator says as it says it, never takes the keyboard, and can be dragged.
- **The menu bar** has a dark pill with a handset and the time during a call, yellow and with a hand while it asks for permission, and a Call group in its menu that does all of this with the floating control off.
- **A permission** the operator needs shows in the control itself, in the sidebar, floating or in the menu, with Reject and Allow.
  A question leads to the conversation, where its answers are.
- **The conversation** opens in a window of its own, from the time of the call, a right click on it, the menu bar or Settings › Calls.
  It is the conversation of any session, whole, with no terminal and no files; the operator is in no list, count, notice or picker, on the iPhone either.
  Its title is the day, the time and how long the call lasted, and the arrows beside it go to the call before and the one after.
  It has no message box: a call is spoken.
  Show the message box (Settings › Calls, off at first) puts one in the call under way and in the last one; the ones before are only read.
  A permission or a question shows in the conversation with the box or without it.
  If it still waits for a permission once the call is over, the menu bar icon's yellow dot says so.
  With no box, Stop shows at the foot while the operator works, and there is no Reply: words selected in it can be copied, or asked about in a new session, which opens on Scratch; and the dictation shortcut opens its widget.
- **The history** (Settings › Calls › History) has every call this Mac keeps, by day, each named by the first thing the person said.
  The search looks at that, at the last answer and at the provider, not at the whole conversation.
  A call opens in its window, and its trash deletes it after asking; the one under way cannot be deleted.
  Delete calls after chooses 7, 30 or 90 days or Never, counted from the last time the call was used.
- **Shortcuts** work in any app: Call has none until the person records one, ⌥⇧M mutes and ⌥⇧H hangs up.
  Mute and Hang up take their keys only during a call, so Call and Hang up can share theirs.
- **Talking over the voice** cuts it, and the operator is told from which sentence on it was not heard.
  A noise, "ajá" or "ok" lets it go on.
  "Stop" said alone stops what the operator is doing.
  The words for all this are those of the call's language and the English ones people drop into any; Spanish and English share one list (`CallWords`).
- **Headphones with a mute gesture** (some AirPods and Beats) mute the call.
- **Settings › Calls** has the provider and the model that answer, the floating control with its words, its corner and a preview, the shortcuts and the message box.
  Automatic takes the provider's fast model (Haiku or Luna).
  Only Claude and Codex are offered: the other agents cannot write to other sessions.
  What a call still needs is said at the top, with a button: a provider, models to download, or one that failed, with why.
  Two things have a screen of their own: History, and Voice and models.
- **Voice and models** has the language, the voices (each with a sample), and the models that speak and the ones that hear, in the table of the Dictation page (`SpeechModelsTable`).
  Download gets a model without choosing it; its radio chooses it.
  A voice can be heard once its model is downloaded, and what is still to download is said under the language.
- **The languages** are the voice model's: Kokoro speaks Spanish, English and French; Qwen3 and Built-in (Supertonic 3) those and German, Italian, Portuguese and Russian.
  Automatic takes the Mac's language when the voice speaks it, or English.
  A chosen language the voice model lacks shows as Automatic and comes back with a model that has it.
  Japanese, Chinese and Korean are left out: the voices speak them and the models that hear do not.
  A call keeps the voice model and the language it began with; a change applies to the next one.
- **Settings › Audio**, after Dictation and Calls in the Voice group of the sidebar, has the microphone and the speaker of dictation and calls, shared or each its own, and a test of each.
  Automatic uses the system's, and so does a picked device that is not connected.
  A call goes on when its device changes, after about a second of silence.

## What leaves the Mac

The audio does not: listening and speaking run on the Mac, and no recording is kept.
What the person says goes as text to the chosen provider and stays in the operator's session.
In a call from a phone the sound goes from the phone to the host, and no further ([what leaves the phone](../ios/calls.md#what-leaves-the-phone)).

## The operator

It is a session marked as a call (`call` in its [plan](../specs/sessions-service.md), with the language and the call before it), at low effort, in `auto` on Claude and `workspace-write` on Codex.
It has the instructions of any session, with how to speak in place of how to write (`CALL` in `src/sessions/instructions.ts`).
It reaches the 20 sessions used last; the previous call takes the place of one of them.
Each call opens a session of its own, in `<folder>/sessions/calls/<id>`, and archives the others.
A session it starts with no project named is a scratch session.
The clock deletes them, archived or not, after `callDeleteAfterDays` ([configuration](../configuration.md#the-session-clock)).
When the person hangs up, the app tells the host how long it lasted (`endCall`) and names the session by the first sentence they said (`callName`).
The calls of 0.42.0 or before were scratch sessions: they stay in their folder, are in the history with no length, and follow the same age.
A call whose app was closed halfway shows no length.
With no call and its window closed nobody would see it ask for permission, so a turn that asks then is stopped (`settle`).

### News of other sessions

The operator hears of a session when its turn ends, when it fails and when it waits for the person; never of what its agent writes between tools.

1. The call keeps the news until nobody is talking (`tellNews`), and gives up to four sessions at a time.
2. The host writes the message (`tellCall`): the last message of the turn, the error, or what it waits for, in a `news` block ([message context](../message-context.md)).
   It leaves out a session that is working again or that the person stopped.
3. The operator sums it up in one to three spoken sentences, and ends with the question if there is one.

That turn is not the person's: until they answer, the operator can read sessions but not write to them, stop them or create others.
If the message cannot be given, the call says a fixed phrase, "finished" or "needs your permission", which does not tell a failure apart.

### Messages to other sessions

- To an idle session, a message starts a turn.
- To one that is working, it goes into the running turn without stopping it (`steerFromCall`).
- It is refused while the session waits for an approval, or when its turn has more permission than the operator.
  Nothing is queued: the operator says why and offers to send it later.

The receiver is told that the person asked for it aloud, in the operator's words.

## The models

| Part | Model | Download |
| --- | --- | --- |
| Hears when the person talks | Silero VAD | about 1 MB, with the first call |
| Writes what they said, by default | Parakeet Ultra | 632 MB |
| Writes what they said, in less space | Parakeet TDT v3 | 483 MB |
| Speaks, by default | Kokoro: 3 voices in Spanish, 4 in English, 1 in French | about 90 MB |
| Speaks, more natural | Qwen3-TTS 0.6B: 9 voices | about 1 GB |
| Writes what they said, Built-in | Parakeet Ultra or TDT v3 on the audio core | 672 MB |
| Speaks, Built-in | Supertonic 3 on the audio core: 10 voices | 145 MB |

The Built-in models are the audio core's ([dictation](dictation.md#speech-models)): they run on the processor and work the same on Mac, Linux and the web.
With them the core finds where the person talks, and echo cancellation, what counts as a murmur and who takes the word stay the app's.

The models that hear are dictation's, with the same files (`<Carrier folder>/app/cache/models`, `ModelStore`), so one is never downloaded twice.
Only these two, and the audio core's two Parakeet, are offered (`hearingModels`): the others know only English, or were not tried in a call.
On 31 sentences read by the system's voices, clean and with noise, both wrote each in about 55 ms.
They got the same words wrong in English (4%); in Spanish with noise Ultra got 19% wrong and TDT v3 23%.
That is a small sample of made voices, so it says which is safer with noise and not how well either hears a person.

Calling downloads what is missing after asking (`mayDownload`), in an alert that lists only the models it lacks, each with what it is for and its size (`callDownloadAlert`); the pointer over Call only loads what is on disk.
The trash of a model deletes its files after asking, and says how much it frees; not during a call or while a model loads.
The one in use can be deleted: the next call that needs it asks to download it again.
A model that hears goes from dictation too, and the one dictation uses can only be deleted after dictation uses another.
Deleted in Settings › Dictation, it also leaves the memory of the call (`CallModels.forget`).
The models leave memory five minutes after the last use.
The voices are in `~/Library/Caches/dev.ashulab.carrier/call-models`, for a development build too, outside the Carrier folder, so a throwaway folder does not download them again; it does download the one that hears.
The Parakeet Ultra that 0.42.0 kept there is moved to dictation's folder when the app starts (`shareOldEars`), but not when `CARRIER_HOME` is set: a throwaway folder never takes the installed app's model.

## Where it lives in the code

- `Carrier/Features/Call/`: the call (`CallController`), its session (`CallController+Connect`), the models in memory (`CallModels`), the bar, the floating control (`CallWidget`), what it asks for (`CallRequestView`), the window (`CallWindow`), the history (`CallHistoryGroup`), the shortcuts, the Calls page (`CallsTab`) and its Voice and models screen (`CallVoiceGroups`).
- `SessionRow.call` marks the operator: `AllSessions`, `PanelModel`, `SessionsList` and `sessionChoices` leave it out.
- `Carrier/Features/Audio/`: the Audio page.
- `Carrier/Platform/`: `CallAudio` (microphone and speaker, with Apple's echo cancellation), `CallListener`, `CallVoices` and `AudioHardware`; over the audio core, `CarrierCallEars` and `CarrierMouth`.
- `CarrierCore/Call/` and `CarrierCore/Audio/`: the rules, with no audio in them: the languages and what Carrier says in each (`CallLanguage`), who takes the word, unfinished sentences, what is said aloud, the past calls (`CallLog`), which device is used.
- `src/sessions/`: `tellCall`, `steerFromCall`, `endCall` and the age (`agesOf`) in `sessions.ts`, `callDeleteAfterDays` in `config.ts` and `CALL` in `instructions.ts`.

The tests are in the folders of the same name, and in `sessions.test.ts` for the host.
Those with the real models and devices run only with `CARRIER_IT_CALL`, a folder for the images and recordings they make.
The ones that call also need `CARRIER_HOME` in `/tmp/carrier.*` with its sessions service running.
A failure goes to the app's standard error (`callLog`), never what was said.

## Limits

- A call from the iPhone or the iPad is another one, with its own choices ([calls from the iPhone](../ios/calls.md)).
- Not tried yet: an Intel Mac, a noisy room, echo with the speakers on, the mute gesture of real AirPods, and unplugging a microphone during a call.
  With echo or noise, use headphones.
- A voice or a noise in the background can be taken for the person, and the operator answers it: it does not tell one voice from another.
- Only Spanish and English have been used in real calls: the other languages' phrases and words to cut in are not checked by a native speaker.
- Half a second of silence ends the person's turn, so a long pause to think cuts it.
