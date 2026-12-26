import type { Reference } from '../../connection/protocol.ts';
import { store } from '../base/store.ts';
import type { AttachedFile, Attachments, LocalFile } from './attachments.ts';
import { quoted, referencesIn } from './composing.ts';

/** A message put aside to write another; `origin` is where it was written, as the person knows it. */
export type AsideMessage = { id: string; text: string; references: Reference[]; files: string[]; origin: string; at: number };
/** Keeps files between visits, which the memory of the page cannot. */
export type KeptFiles = { put(id: string, files: LocalFile[]): Promise<void>; take(id: string): Promise<LocalFile[]>; remove(id: string): Promise<void> };
type Box = {
  state(): { text: string; quote?: string; references: Reference[]; files: AttachedFile[] };
  files: Pick<Attachments, 'attach' | 'sources'>;
  /** Puts this in the box in the place of all it has. */
  replace(content: { text: string; references: Reference[] }): void;
};
export const ASIDE_KEY = 'carrier.asideMessages';

/** A file that is only on the host cannot be kept here: nothing is put aside, and nothing is lost. */
export class FilesNotKept extends Error {}

/** The messages put aside, one list for every box of the app. */
export function asideMessages(memory: Pick<Storage, 'getItem' | 'setItem'>, kept: KeptFiles) {
  const read = (): AsideMessage[] => {
    try {
      const all: unknown = JSON.parse(memory.getItem(ASIDE_KEY) ?? '[]');
      return Array.isArray(all) ? (all as AsideMessage[]) : [];
    } catch {
      return [];
    }
  };
  const { state, set, subscribe } = store({ messages: read() });
  const write = (messages: AsideMessage[]) => {
    memory.setItem(ASIDE_KEY, JSON.stringify(messages)); // a full storage throws here, before anything leaves the box
    set({ messages });
  };
  const without = (id: string) => read().filter((one) => one.id !== id); // read again: another tab can have changed it

  return {
    state,
    subscribe,
    /** Another tab changed them. */
    refresh: () => set({ messages: read() }),
    put: async (box: Box, origin: string): Promise<void> => {
      const { text: words, quote, references, files } = box.state();
      const text = quoted(quote, words);
      if (text.trim() === '' && files.length === 0) return;
      const sources = box.files.sources();
      if (sources.length < files.length) throw new FilesNotKept('a file is only on the host');
      const id = crypto.randomUUID();
      if (sources.length > 0) await kept.put(id, sources);
      write([{ id, text, references: referencesIn(text, references), files: files.map(({ name }) => name), origin, at: Date.now() }, ...read()]);
      box.replace({ text: '', references: [] });
    },
    /** Puts one back in a box, over nothing: it is for an empty one. */
    take: async (id: string, box: Box): Promise<void> => {
      const message = read().find((one) => one.id === id);
      if (message === undefined) return;
      const files = message.files.length > 0 ? await kept.take(id) : [];
      box.replace(message);
      if (files.length > 0) box.files.attach(files);
      write(without(id));
      if (files.length > 0) await kept.remove(id);
    },
    remove: async (id: string): Promise<void> => {
      write(without(id));
      await kept.remove(id);
    },
  };
}
export type AsideMessages = ReturnType<typeof asideMessages>;
