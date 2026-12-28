# 0121 - A call from a phone runs on the host, and the phone is its microphone and speaker

- Status: accepted
- Date: 2026-12-28
- Amends: [0114](../sessions/0114-a-voice-call-is-a-session-that-speaks-and-the-voice-stays-on-the-mac.md) and [0118](0118-speech-runs-in-an-audio-core-of-carrier-that-every-front-end-can-use.md)

## Context

The person wants to call Carrier from the iPhone and the iPad.
[0114](../sessions/0114-a-voice-call-is-a-session-that-speaks-and-the-voice-stays-on-the-mac.md) keeps the voice on the Mac, and [0118](0118-speech-runs-in-an-audio-core-of-carrier-that-every-front-end-can-use.md) offers the audio core to its own machine only, because what a person says was heard where they were.
A phone that ran the models itself would download and hold hundreds of megabytes, and would need the logic of a call once more, in Swift.

## Decision

**The call runs on the host the phone calls, and the phone only sends what its microphone hears and plays what it is given.**
A service of the host holds it, `carrier call-host`, with the call logic of the web page (`src/client/call`) over the audio core and the sessions service of that machine.

**So the voice does leave the phone, and goes to the person's own host and nowhere else**, over the connection the phone already has with it (Tailscale or an SSH tunnel).
Only text goes to the provider, as before, and no recording is kept on either side.

**`carrier server` offers `/call` and still does not offer `/audio`.**
A phone asks for a call, never for a model: what it may ask is the short list in `src/call/requests.ts`.

**What is chosen for these calls is kept by the host**, in `call/settings.json`: who answers, the model, the language, the voice and the message box.
Every phone that calls that host has the same.

**One phone at a time is in a call with a host.**

## Alternatives considered

- **The models on the phone.** The sound would not travel, for a large download, more battery and a second copy of the rules of a call.
- **The audio core offered to other machines.** The phone would need the logic of a call, and any device with access could run the models.
- **The call inside the sessions service.** A call is a client of the sessions, as the apps are, and a failure of one may not touch them.

## Consequences

- The host needs a version of Carrier that has `/call`, and downloads the models with the first call.
- Code that a service and the web page share lives in `src/client`.
- When the connection drops, the call ends; the phone does not take it up again yet.
- The Mac app's own calls stay as [0114](../sessions/0114-a-voice-call-is-a-session-that-speaks-and-the-voice-stays-on-the-mac.md) says: their sound does not leave the Mac.
