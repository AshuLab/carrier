import type { Detector, Ear, Engine, Mouth, TimedWord } from './engines/engine.ts';
import { catalog } from './models/catalog.ts';
import type { ModelState } from './models/model.ts';
import type { ModelStore } from './models/store.ts';
import { AudioRefused } from './refused.ts';

// The doubles of the audio core's ports, for tests.

/** Writes the words it is told to, and keeps the size of each pass and how many ran at once. */
export class FakeEar implements Ear {
  passes: number[] = [];
  words: TimedWord[] = [{ text: 'hola', start: 0, end: 0.4 }, { text: 'mundo', start: 0.5, end: 0.9 }];
  failing = false;
  /** While set, passes wait for it. */
  gate: Promise<void> | undefined;
  mostAtOnce = 0;
  released = false;
  private running = 0;

  async write(samples: Float32Array) {
    this.passes.push(samples.length);
    this.mostAtOnce = Math.max(this.mostAtOnce, ++this.running);
    await this.gate;
    this.running--;
    if (this.failing) throw new Error('the model broke');
    return this.words;
  }

  release() {
    this.released = true;
  }
}

/** Says a second and a bit of sound for any text. */
export class FakeMouth implements Mouth {
  rate = 1000;
  said: string[] = [];
  gate: Promise<void> | undefined;
  released = false;

  async say({ text }: { text: string }, made: (samples: Float32Array) => void) {
    this.said.push(text);
    await this.gate;
    made(new Float32Array(1200));
  }

  release() {
    this.released = true;
  }
}

export const fakeEngine = (ear = new FakeEar(), mouth = new FakeMouth()) => {
  const loads: string[] = [];
  const engine: Engine = {
    ear: async (model) => (loads.push(model.id), ear),
    mouth: async (model) => (loads.push(model.id), mouth),
  };
  return { ear, mouth, loads, engines: { sherpa: engine } };
};

/** Speech is any block with sound in it. */
export const fakeDetector = (): Detector => ({ isSpeech: (block) => block.some((sample) => Math.abs(sample) > 0.01), reset: () => {} });

/** The catalog with every model on the disk, unless `states` says otherwise. */
export class FakeStore implements ModelStore {
  states: Record<string, ModelState> = {};
  removed: string[] = [];
  private listeners = new Set<() => void>();

  list: ModelStore['list'] = () => catalog.map(({ files, engine: _, ...model }) => ({ ...model, bytes: files.reduce((sum, file) => sum + file.bytes, 0), state: this.states[model.id] ?? { is: 'ready' }, inUse: false }));
  find(id: string) {
    const model = catalog.find((known) => known.id === id);
    if (model === undefined) throw new AudioRefused('audio.unknownModel', `There is no model named ${id}`, { model: id });
    return model;
  }
  folder(id: string) {
    const model = this.find(id);
    if ((this.states[id]?.is ?? 'ready') !== 'ready') throw new AudioRefused('audio.notDownloaded', `${model.name} is not downloaded`, { model: model.name });
    return `/models/${id}`;
  }
  detector = () => '/models/silero_vad.onnx';
  download(id: string) {
    this.change(id, { is: 'downloading', part: 0 });
  }
  cancel(id: string) {
    this.change(id, { is: 'absent' });
  }
  remove(id: string) {
    this.removed.push(id);
    this.change(id, { is: 'absent' });
  }
  subscribe(changed: () => void) {
    this.listeners.add(changed);
    return () => void this.listeners.delete(changed);
  }
  close() {}
  change(id: string, state: ModelState) {
    this.states[id] = state;
    this.listeners.forEach((listener) => listener());
  }
}
