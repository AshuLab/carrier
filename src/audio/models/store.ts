import type { Model, ModelStatus } from './model.ts';

/** The models on the disk: where each stands, its download and its removal. */
export type ModelStore = {
  list(): ModelStatus[];
  /** Refuses `audio.unknownModel`. */
  find(id: string): Model;
  /** The folder of a model that is whole; refuses `audio.notDownloaded`. */
  folder(id: string): string;
  /** The file that finds speech; refuses `audio.notDownloaded`. */
  detector(): string;
  /** Starts it, or does nothing when it is on its way or there. */
  download(id: string): void;
  cancel(id: string): void;
  /** Refuses `audio.modelInUse`. */
  remove(id: string): void;
  /** Told each time a status changes. */
  subscribe(changed: () => void): () => void;
  /** Stops the downloads, for the process to end. */
  close(): void;
};
