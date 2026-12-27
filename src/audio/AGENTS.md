# src/audio

The audio core ([0118](../../docs/adr/audio/0118-speech-runs-in-an-audio-core-of-carrier-that-every-front-end-can-use.md)): `carrier audio-host`, which hears and speaks with the models of this machine.
The words are in [the glossary](../../docs/glossary/audio.md).
Clients are the web page (`web/`, and the desktop app around it) through `carrier web`, and the macOS app through the socket; never another machine.
The macOS app keeps its own list of the models and reads the replies in Swift (`apple/Sources/CarrierCore/Audio`): `app-contract.test.ts` writes the fixture that holds both to these files (`UPDATE_FIXTURES=1`).

- `requests.ts`, `replies.ts`: the whole protocol. `refused.ts`: every reason to say no, each with its words in `design/copy` (`text.audio.*`).
- `host.ts`: its lifecycle (lock, socket, idle exit, `audio/logs/audio-host.log`); `server.ts`: the socket. Replies leave as they are ready, matched by `id`, so `hear` never waits behind a load or a `speak`.
- `service.ts`: what answers a request for one client, its streams and utterances, which end when it leaves.
- `loaded.ts`: the models in memory: loaded once, one call at a time on each, let go 5 minutes after the last use.
- `fake.ts`: the fake engine, detector and store of the tests.
- `models/`: the fixed list (`catalog.ts`), its shapes (`model.ts`) and the disk (`store.ts` is the port: download, check, remove).
- `engines/`: what runs a model, behind the port of `engine.ts`; `index.ts` lists them.
- `hearing/`: from sound to text over any engine: a dictation that grows (`dictation.ts`, its policy in `chunk-policy.ts`), the turns of a call (`call.ts`).
  Both are ports of the Mac's (`ChunkedPartials.swift`, `CallListener.swift`): a change to the policy goes to both.
- `speaking/`: from text to sound, an utterance in pieces of at most half a second.

## To add something

- **A model an engine here can run**: an entry in `catalog.ts`, with its revision, sizes and checksums.
- **An engine**: a folder in `engines/` that gives an `Engine`, and a line in its `index.ts`.
- **A request**: `requests.ts`, its answer in `replies.ts`, its handler in the server, and the clients that need it.

## Rules

- What a person says or is told never reaches a log or an error, nor does its sound.
- Nothing outside `engines/` imports a runtime, and nothing outside `models/` writes in the models' folder.
- Tests use a fake engine and a local file server; the real models only behind `CARRIER_IT_AUDIO`.
