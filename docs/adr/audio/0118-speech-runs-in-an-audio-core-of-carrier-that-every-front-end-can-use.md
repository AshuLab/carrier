# 0118 - Speech runs in an audio core of Carrier that every front-end can use

- Status: accepted; amended by [0121](0121-a-call-from-a-phone-runs-on-the-host-and-the-phone-is-its-microphone-and-speaker.md): a phone's sound reaches the core through a call of its host
- Date: 2026-12-26
- Extends: [0023](../dictation/0023-dictation-runs-on-recognizers-with-a-fixed-list-of-downloadable-speech-models.md) and [0068](../server/0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md)

## Context

The macOS app dictates and holds calls with models that run inside it, through FluidAudio and WhisperKit, which only exist for Apple's systems.
The web page and the desktop app have the logic of both and nothing that runs a model.
What was measured is in [the research note](../../research/web-client-speech-engines.md).

## Decision

**Carrier has an audio core: a process of its own that runs the speech models of this machine**, `carrier audio-host`, in TypeScript over `sherpa-onnx`.
It downloads the models, turns sound into text and text into sound.
It never touches a microphone or a speaker: the front-end does, and sends and gets sound.

**It is a service like the others**, with a Unix socket, a lock and an idle exit, so a front-end reaches it as it reaches the sessions service.
It is a separate process because a model takes a gigabyte of memory and native code can crash, and neither may touch the sessions.

**Only this machine reaches it.**
`carrier web` joins its page to it and `carrier server` does not: what a person says is heard where they are.

**The web page and the desktop app use nothing else. The macOS app offers it as one more recognizer** and keeps FluidAudio, WhisperKit and Apple's, which use the chip's Neural Engine and are faster there.

**What runs a model is behind a port** (`src/audio/engines/engine.ts`).
A model is an entry of `src/audio/models/catalog.ts`; a runtime is a folder of `src/audio/engines`.
Nothing else names either.

The first models are Parakeet Ultra, Parakeet TDT v3 and Whisper large v3 turbo to hear, and Supertonic 3 to speak.
Kokoro and Qwen3 stay in the macOS app for now: the first needs a pronunciation of Spanish that is not GPL, the second a runtime of its own.

## Alternatives

- **Speech in the page**, with WebGPU or WebAssembly: each front-end has its own, a browser may delete a gigabyte of models, and it was slower.
- **Speech in Electron**: the browser has none, and Electron would hold native code of Carrier ([0116](../server/0116-the-desktop-app-shows-the-web-page-over-a-carrier-web-of-its-own.md) keeps it out).
- **Inside the sessions service**: a crash of the runtime would end every session.
- **One core for the macOS app too, without FluidAudio**: it loses the Neural Engine, which is several times faster and frees the processor. Through `sherpa-onnx`, Core ML did worse than the processor.

## Consequences

- A release carries the native library of each system, some 36 MB, beside the executable.
- A model that the macOS app has for FluidAudio and for the core is on the disk twice: the files are different.
- Sound travels as base64 in lines of JSON, a third more bytes, so the core has the protocol of the others. It is 43 KB a second.
