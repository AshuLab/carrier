import { existsSync, realpathSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';

// The part of sherpa-onnx's addon this engine calls, loaded without the package's JavaScript.

export type Handle = object;
export type Native = {
  createOfflineRecognizerAsync(config: object): Promise<Handle>;
  offlineRecognizerSetConfig(recognizer: Handle, config: object): void;
  createOfflineStream(recognizer: Handle): Handle;
  acceptWaveformOffline(stream: Handle, wave: { samples: Float32Array; sampleRate: number }): void;
  /** JSON of `{ text, tokens, timestamps, durations? }`. */
  decodeOfflineStreamAsync(recognizer: Handle, stream: Handle): Promise<string>;
  createOfflineTtsAsync(config: object): Promise<Handle>;
  getOfflineTtsSampleRate(tts: Handle): number;
  offlineTtsGenerateAsyncWithConfig(
    tts: Handle,
    request: { text: string; enableExternalBuffer: false; generationConfig: object; callback(info: { samples: Float32Array }): 0 | 1 },
  ): Promise<unknown>;
  createVoiceActivityDetector(config: object, bufferSeconds: number): Handle;
  voiceActivityDetectorAcceptWaveform(detector: Handle, samples: Float32Array): void;
  voiceActivityDetectorIsDetected(detector: Handle): boolean;
  voiceActivityDetectorIsEmpty(detector: Handle): boolean;
  voiceActivityDetectorPop(detector: Handle): void;
  voiceActivityDetectorReset(detector: Handle): void;
};

// joined at run time, or Bun puts a second copy of the libraries inside its executable
const named = (...rest: string[]) => ['sherpa', 'onnx', ...rest].join('-');

function path(): string {
  // only Bun's executable carries the addon beside it, with its two libraries (as sqlite.node, ADR 0108)
  if ('bun' in process.versions) {
    const beside = join(dirname(realpathSync(process.execPath)), 'sherpa-onnx.node');
    if (existsSync(beside)) return beside;
  }
  const platform = process.platform === 'win32' ? 'win' : process.platform;
  // the platform package is a dependency of sherpa-onnx-node, not of ours: it is resolved from there
  const wrapper = createRequire(import.meta.url).resolve(named('node'));
  return createRequire(wrapper).resolve(`${named(platform, process.arch)}/sherpa-onnx.node`);
}

let loaded: Native | undefined;

export function native(): Native {
  return (loaded ??= createRequire(import.meta.url)(path()) as Native);
}
