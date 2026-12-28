# Calls from the iPhone and the iPad

The phone button at the top of a host's page calls Carrier on that host: the person talks, and an operator answers aloud, reads the sessions of that host and writes to them.
The operator, the news of other sessions and the messages to them are those of [the Mac's calls](../macos/calls.md#the-operator).
The call itself runs on the host and the phone is its microphone and speaker ([ADR 0121](../adr/audio/0121-a-call-from-a-phone-runs-on-the-host-and-the-phone-is-its-microphone-and-speaker.md)).

## What it needs

- A host that answers, with this version of Carrier or a later one, and a Claude or Codex account on it.
  The button is off while the host does not answer.
- The microphone: iOS asks the first time.
- The speech models on the host. The first call downloads what is missing there, without asking, and says so meanwhile; the phone downloads nothing.

## What the person sees

- **The eclipse** (`Eclipse`, drawn by a Metal shader) shows how the call goes.
  The black disc never changes: only its halo moves, a fine thread of light while it connects, and another motion and color to listen, think, speak and ask.
- **A tap on it** shows what Carrier says, and another hides it.
- **The controls** mute, open a box to write instead of talking, and hang up.
- **A permission** the operator needs shows with Reject and Allow.
- **Why it ended** stays on screen when it ends by itself.

`CallShape` (`ios/Carrier/Call/CallScreen.swift`) gives each part its room: the eclipse over the controls, or each in a half when the room is wide and there are words, a question or a box in a low room.
A half folded iPhone Duo has the eclipse in one half and the controls in the other, with nothing on the fold (`reservedRegions(kind: .division)`).
The call covers everything and is held by the shell (`ShellActions.call`), not by the host's page: folding, turning or resizing makes the pages again, and the call goes on.

It goes on with the app in the background or the screen locked (`UIBackgroundModes` has `audio`).
A phone call, or another app that takes the sound, ends it; headphones that come or go do not.

## What is chosen

Edit host › Calls (`HostCallsPage` over `CarrierCore`'s `HostCallSettings`) has who answers, the model, the language, the voice and whether the message box shows as a call opens.
Each choice is a row with the one in force and a screen of its own.
The host keeps each one at once in `call/settings.json` of its Carrier folder, so every device that calls it has the same; it is apart from the calls of the Mac app and of the web page.
A change starts with the next call.

The voices have the names and the character Supertone gives them (`src/audio/models/catalog.ts`).
One can be heard before it is chosen, once the host has its voice model: listening downloads nothing.

## What leaves the phone

What the microphone hears goes to the host, over the connection the app already has with it, and what Carrier says comes back as sound.
Neither is recorded.
The host turns the voice into text, and only the text goes to the provider.

## How it works

`carrier server` joins `/call` to the call service of its machine and starts it when a phone asks ([the server's connection](../cli.md#server-remote-connection)).
The service speaks the protocol of the others, one JSON message a line, and one phone at a time has a call.

| The phone asks | What it does |
| --- | --- |
| `start` | Calls. `locale` is the phone's language, for the words and, when the voice can, for the call. |
| `hear` | A piece of what the microphone hears, at 16,000 Hz and with no echo. |
| `mute`, `write`, `answer`, `hangUp` | Mutes, says something written, allows or rejects what is asked, and ends. |
| `settings`, `change`, `sample` | What is chosen and what there is to choose, a change of it, and a phrase in a voice. |

The service says `state` (the phase and its words, the caption, what it asks), `sound` to play after what waits, `hush` to drop it, and `duck` to lower it while it is not known whether the person takes the word.
Sound travels as base64 of 16-bit mono PCM.

The phone sends one piece at a time, each with all that was heard since the last, so a slow network gets fewer and longer ones, and it drops what is older than eight seconds.
A phone that leaves, for any reason, hangs up.

## Where it lives in the code

- `src/call/`: `host.ts` is the process, `service.ts` the call and who has it, `phone.ts` the phone as a microphone and a speaker, `requests.ts` what a phone may ask and `settings.ts` what is chosen.
- `src/client/call/`: the call, shared with the web page ([its guide](../../src/client/AGENTS.md)).
- `CarrierCore/Call/`: `PhoneCall`, which carries the sound both ways, and `HostCallSettings`.
- `ios/Carrier/Call/`: `CallScreen`, `Eclipse` and `CallSound`, the microphone and the speaker with Apple's echo cancellation.

`--fixture-open call` shows a call with no sound and no host ([fixture mode](fixture-mode.md)), and `CarrierUITests/CallTests.swift` goes through it.

## Limits

- When the network drops, the call ends and has to be made again.
- Not tried yet: a real call on an iPad or an iPhone Duo, over mobile data, and with the headphones' mute gesture.
