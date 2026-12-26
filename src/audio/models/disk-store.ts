import { existsSync, rmSync, writeFileSync } from 'node:fs';
import { mkdir, statfs } from 'node:fs/promises';
import { join } from 'node:path';
import { AudioRefused } from '../refused.ts';
import { downloadFile, sizeOf } from './download.ts';
import type { Model, ModelFile, ModelState, ModelStatus } from './model.ts';
import type { ModelStore } from './store.ts';

export type DiskModels = {
  models: Model[];
  detector: ModelFile;
  /** `audioPlacesOf(home).models`. */
  folder: string;
  inUse: (id: string) => boolean;
  /** Free bytes on the disk of a folder. */
  free?: (folder: string) => Promise<number>;
  /** Only for a test's local server. */
  allowHttp?: boolean;
};

const DETECTOR = 'silero-vad';
const MARKER = 'complete';

type Job = { abort: AbortController; part: number; done: Promise<void> };

const freeOnDisk = async (folder: string): Promise<number> => {
  const disk = await statfs(folder);
  return disk.bavail * disk.bsize;
};

export function diskModelStore({ models, detector, folder, inUse, free = freeOnDisk, allowHttp = false }: DiskModels): ModelStore {
  const jobs = new Map<string, Job>();
  const failures = new Map<string, ModelState>();
  const subscribers = new Set<() => void>();
  // two models that hear share the detector: its downloads go one after another
  let detectorTurn: Promise<unknown> = Promise.resolve();

  const changed = () => subscribers.forEach((tell) => tell());
  const find = (id: string): Model => {
    const model = models.find((each) => each.id === id);
    if (!model) throw new AudioRefused('audio.unknownModel', `There is no model named ${id}`, { model: id });
    return model;
  };
  const marked = (id: string) => existsSync(join(folder, id, MARKER));
  const detectorFile = join(folder, DETECTOR, detector.path);
  const detectorWhole = () => marked(DETECTOR) && existsSync(detectorFile);
  const ready = (model: Model) => marked(model.id) && (model.does !== 'hears' || detectorWhole());
  const running = (id: string) => {
    const job = jobs.get(id);
    return job && !job.abort.signal.aborted ? job : undefined;
  };
  const stateOf = (model: Model): ModelState => {
    const job = running(model.id);
    if (job) return { is: 'downloading', part: job.part };
    if (ready(model)) return { is: 'ready' };
    return failures.get(model.id) ?? { is: 'absent' };
  };

  /** Downloads the files of one folder that are not whole, then marks it. */
  const fill = async (name: string, files: ModelFile[], signal: AbortSignal, got: (file: ModelFile, bytes: number) => void) => {
    const into = join(folder, name);
    for (const file of files) {
      const target = join(into, file.path);
      await mkdir(join(target, '..'), { recursive: true });
      await downloadFile(file, target, { signal, allowHttp, got: (bytes) => got(file, bytes) });
    }
    signal.throwIfAborted();
    writeFileSync(join(into, MARKER), '');
  };

  const run = async (model: Model, job: Job) => {
    const { signal } = job.abort;
    const needsDetector = model.does === 'hears' && !detectorWhole();
    const wanted = [
      ...(needsDetector ? [{ name: DETECTOR, file: detector }] : []),
      ...model.files.map((file) => ({ name: model.id, file })),
    ];
    const total = wanted.reduce((sum, { file }) => sum + file.bytes, 0);
    const have = new Map<ModelFile, number>();
    const got = (file: ModelFile, bytes: number) => {
      have.set(file, bytes);
      const part = Math.floor(([...have.values()].reduce((sum, each) => sum + each, 0) * 100) / total) / 100;
      if (part === job.part || signal.aborted) return;
      job.part = part;
      changed();
    };

    await mkdir(folder, { recursive: true });
    let missing = 0;
    for (const { name, file } of wanted) {
      const target = join(folder, name, file.path);
      missing += file.bytes - Math.min(file.bytes, (await sizeOf(target)) || (await sizeOf(`${target}.part`)));
    }
    if (missing > (await free(folder))) throw new AudioRefused('audio.noSpace', 'There is not enough space on the disk');

    if (needsDetector) {
      const turn = detectorTurn.then(async () => {
        signal.throwIfAborted();
        if (!detectorWhole()) await fill(DETECTOR, [detector], signal, got);
      });
      detectorTurn = turn.catch(() => {});
      await turn;
      got(detector, detector.bytes);
    }
    await fill(model.id, model.files, signal, got);
  };

  const failureOf = (error: unknown): ModelState => {
    const detail = error instanceof Error ? error.message : String(error);
    const refused =
      error instanceof AudioRefused ? error
      : (error as NodeJS.ErrnoException).code === 'ENOSPC' ? new AudioRefused('audio.noSpace', 'There is not enough space on the disk')
      : new AudioRefused('audio.downloadFailed', `The model could not be downloaded: ${detail}`, { detail });
    return { is: 'failed', error: refused.message, code: refused.code, params: refused.params };
  };

  const cancel = (id: string) => {
    find(id);
    const job = running(id);
    if (!job) return;
    job.abort.abort();
    changed();
  };

  return {
    list: (): ModelStatus[] =>
      models.map((model) => {
        const { files, engine: _, ...told } = model;
        return { ...told, bytes: files.reduce((sum, file) => sum + file.bytes, 0), state: stateOf(model), inUse: inUse(model.id) };
      }),
    find,
    folder(id) {
      const model = find(id);
      if (!ready(model)) throw new AudioRefused('audio.notDownloaded', `${model.name} is not downloaded`, { model: model.name });
      return join(folder, model.id);
    },
    detector() {
      if (!detectorWhole()) throw new AudioRefused('audio.notDownloaded', 'The speech detector is not downloaded', { model: DETECTOR });
      return detectorFile;
    },
    download(id) {
      const model = find(id);
      if (running(id) || ready(model)) return;
      failures.delete(id);
      // one that was cancelled may still be closing its file
      const before = jobs.get(id)?.done;
      const job: Job = { abort: new AbortController(), part: 0, done: Promise.resolve() };
      jobs.set(id, job);
      job.done = Promise.resolve(before)
        .then(() => {
          job.abort.signal.throwIfAborted();
          return run(model, job);
        })
        .catch((error: unknown) => {
          if (!job.abort.signal.aborted) failures.set(id, failureOf(error));
        })
        .then(() => {
          if (jobs.get(id) !== job) return;
          jobs.delete(id);
          if (!job.abort.signal.aborted) changed();
        });
      changed();
    },
    cancel,
    remove(id) {
      const model = find(id);
      if (inUse(id)) throw new AudioRefused('audio.modelInUse', `${model.name} is being used now`, { model: model.name });
      jobs.get(id)?.abort.abort();
      failures.delete(id);
      rmSync(join(folder, model.id), { recursive: true, force: true });
      changed();
    },
    subscribe(tell) {
      subscribers.add(tell);
      return () => void subscribers.delete(tell);
    },
    close() {
      subscribers.clear();
      for (const job of jobs.values()) job.abort.abort();
    },
  };
}
