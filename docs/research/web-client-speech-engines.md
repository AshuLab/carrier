# Speech engines for the web client and the desktop app

Measured on 2026-12-26, for dictation and calls outside the Mac app, on macOS and Linux.
The Mac app's engines (SpeechAnalyzer, FluidAudio, WhisperKit) run only on Apple systems, so the web client needs its own.

## The answer

- **Library:** [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) 2.0.4 (`sherpa-onnx-node`, Apache-2.0), with prebuilt binaries for macOS and Linux, arm64 and x64.
- **Recognizer:** Parakeet Ultra int8 (CC-BY-4.0), the model the Mac app uses in calls: the fewest errors on people's recordings and the fastest.
- **Voice:** Supertonic 3 int8: it reads Spanish as written, with no GPL part, and it is the best understood of the three tried.
- **End of speech:** Silero VAD, under 1 MB, the same as the Mac app.

This is a recommendation; the choice is not made yet.

## Where it runs

The library is native code, so it runs in a Carrier process on the machine, and the page sends it the microphone's audio and plays what comes back.
One engine then serves the browser and the desktop app.
The same script heard one clip rightly in Node 26.12.0, in Electron 45.8.2 (as Node) and in Bun 1.5.0.
Inside a Bun single executable the package is not found by name, but its addon loads from an absolute path, which is how `src/storage/native.ts` already loads SQLite.
The binaries of one platform take about 37 MB.

## Recognizers

30 clips (361 s, 783 words) of the test split of [FLEURS](https://huggingface.co/datasets/google/fleurs) `es_419`, read by people, and 6 synthetic sentences (79 words) that mix Spanish and English work terms.
Errors are the word error rate, without case or punctuation.
Time is processing time over audio time on 4 threads of an M2 Max, from a second run of 8 clips; other programs were using the machine in both runs, so it is an upper bound.

| Model (int8 unless said) | On disk | Errors, people | Errors, mixed | Time | Peak memory |
| --- | --- | --- | --- | --- | --- |
| **Parakeet Ultra** | 652 MB | **2.8%** | 8.9% | **0.020** | 1.1 GB |
| Whisper large v3 turbo | 1,011 MB | 3.1% | **6.3%** | 0.234 | 2.6 GB |
| Moonshine base es (quantized) | 63 MB | 4.2% | 17.7% | 0.077 | 0.7 GB |
| Parakeet Redux | 652 MB | 4.7% | 15.2% | 0.027 | 1.1 GB |
| Nemotron 3.5 streaming, 560 ms | 667 MB | 5.7% | 19.0% | 0.086 | 1.3 GB |

- Disk use includes each package's sample audio.
- 783 words are few: the 0.3 points between Parakeet Ultra and Whisper turbo are not a finding, and the tenfold difference in time is.
- Cohere Transcribe 2.0 nano gave empty text with 2.0.4, so it was not measured.
- Nemotron is the only one here that gives partial text by itself; Parakeet is fast enough for the policy of [dictation-chunked-partials](dictation-chunked-partials.md).

## Voices

Nine sentences each, written to files and heard back by Parakeet Ultra.
What it hears wrong includes its own errors, and numbers written as digits count as errors.

| Voice | On disk | Wrong, Spanish | Wrong, mixed | Time | First short sentence |
| --- | --- | --- | --- | --- | --- |
| **Supertonic 3** (5 steps, 10 voices) | 139 MB | 2.4 to 7.3% | 6.3 to 10.1% | 0.13 to 0.16 | about 0.3 s |
| Kokoro 1.0 (`ef_dora`) | 183 MB | 4.9% | 11.4% | 0.58 | 1.3 s |
| Piper `es_AR` daniela, high | 127 MB | 12.2% | 20.3% | 0.18 | 0.2 s |

- Since sherpa-onnx 2, Kokoro and Piper need the pronunciation given to them in Spanish.
  The official package for it, `piper-phonemize-node`, is GPL-3.0-or-later, and Carrier is MIT.
- Supertonic's weights are under OpenRAIL-M, which forbids some uses, and its code is MIT.
  The person downloads the weights, as with the Mac app's models ([ADR 0023](../adr/dictation/0023-dictation-runs-on-recognizers-with-a-fixed-list-of-downloadable-speech-models.md)).
- Qwen3-TTS, the Mac app's second voice, has no sherpa-onnx package.

## Apple's Neural Engine

sherpa-onnx can hand its models to Core ML (`provider: 'coreml'`), from Node as from Electron.
With the int8 models above it did worse than the processor (6 mixed sentences, three times over; the machine was calm):

| | Processor | Core ML |
| --- | --- | --- |
| Listening, time over audio | 0.022 | 0.054 |
| Listening, processor seconds for each second of audio | 0.11 | 0.22 |
| Speaking, time over audio | 0.13 | 0.20 |
| Memory after listening | 0.9 GB | 3.2 GB |

Which part of the chip Core ML used was not looked at.
The way to use it well is the Mac app's own engine (FluidAudio, with models made for Core ML) in a small Swift program that Carrier starts on a Mac; it was not tried.

## Not checked

- Linux, an Intel Mac and a machine with few cores.
- A real microphone, noise, and the echo of the speakers.
- How natural the voices sound: nobody has listened to them.
- English and other languages.
