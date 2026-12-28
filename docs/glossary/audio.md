# Audio

**Audio core** - The service that runs the speech models of this machine for any front-end: it turns sound into text and text into sound, and keeps the models it downloads. It never opens a microphone or a speaker ([0118](../adr/audio/0118-speech-runs-in-an-audio-core-of-carrier-that-every-front-end-can-use.md)).
_Avoid_: speech server, voice engine, recognizer (that is one of the choices of a front-end; in the macOS app the core is one of them).

**Speech engine** - What runs a model inside the audio core, behind one port. The first is `sherpa-onnx`.
_Avoid_: engine alone (that is Carrier's orchestrator).

**Stream** - The sound of one dictation or one call on its way to the audio core, and what is heard in it. The front-end names it, and it is of one connection.
_Avoid_: session (that is the chat's), recording.

**Utterance** - One text said by a voice model, and its sound on the way back.
_Avoid_: message, clip.
