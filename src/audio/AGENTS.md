# src/audio

The audio core ([0118](../../docs/adr/audio/0118-speech-runs-in-an-audio-core-of-carrier-that-every-front-end-can-use.md)): `carrier audio-host`, which hears and speaks with the models of this machine.
The words are in [the glossary](../../docs/glossary/audio.md).
Clients are the web page (`web/`, and the desktop app around it) through `carrier web`, and the macOS app through the socket; never another machine.

- `requests.ts`, `replies.ts`: the whole protocol. `refused.ts`: every reason to say no, each with its words in `design/copy` (`text.audio.*`).
- `models/`: the fixed list (`catalog.ts`), its shapes (`model.ts`) and the disk (`store.ts` is the port: download, check, remove).
- `engines/`: what runs a model, behind the port of `engine.ts`; `index.ts` lists them.
- `hearing/`: from sound to text over any engine: a dictation that grows, the turns of a call.
- `speaking/`: from text to sound.

## To add something

- **A model an engine here can run**: an entry in `catalog.ts`, with its revision, sizes and checksums.
- **An engine**: a folder in `engines/` that gives an `Engine`, and a line in its `index.ts`.
- **A request**: `requests.ts`, its answer in `replies.ts`, its handler in the server, and the clients that need it.

## Rules

- What a person says or is told never reaches a log or an error, nor does its sound.
- Nothing outside `engines/` imports a runtime, and nothing outside `models/` writes in the models' folder.
- Tests use a fake engine and a local file server; the real models only behind `CARRIER_IT_AUDIO`.
