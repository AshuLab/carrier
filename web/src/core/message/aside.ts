import type { Reference } from '../../../../src/client/connection/protocol.ts';
import { store } from '../../../../src/client/base/store.ts';
import type { AttachedFile, Attachments, LocalFile } from '../../../../src/client/message/attachments.ts';
import { quoted, referencesIn } from '../../../../src/client/message/composing.ts';

/** A message put aside to write another; `origin` is where it was written, as the person knows it. */
export type AsideMessage = { id: string; text: string; references: Reference[]; files: string[]; origin: string; at: number };
/** Keeps files between visits, which the memory of the page cannot. */
export type KeptFiles = { put(id: string, files: LocalFile[]): Promise<void>; take(id: string): Promise<LocalFile[]>; remove(id: string): Promise<void> };
type Box = {
  state(): { text: string; quote?: string; references: Reference[]; files: AttachedFile[] };
  files: Pick<Attachments, 'attach' | 'sources' | 'settle'>;
  /** Puts this in the box in the place of all it has. */
  replace(content: { text: string; references: Reference[] }): void;
};
export const ASIDE_KEY = 'carrier.asideMessages';

/** A file that is only on the host cannot be kept here: nothing is put aside, and nothing is lost. */
export class FilesNotKept extends Error {}
/** The browser dropped files of a message put aside: its words came back, and the message stays in the list. */
export class FilesGone extends Error {}
/** The person went on writing while it was put aside: it stays in the box. */
export class WrittenMeanwhile extends Error {}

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
  /** Moves one message at a time: a second click would move it twice. */
  let moving = false;
  const alone = async (move: () => Promise<void>) => {
    if (moving) return;
    moving = true;
    try {
      await move();
    } finally {
      moving = false;
    }
  };
  const without = (id: string) => read().filter((one) => one.id !== id); // read again: another tab can have changed it

  return {
    state,
    subscribe,
    /** Another tab changed them. */
    refresh: () => set({ messages: read() }),
    put: (box: Box, origin: string): Promise<void> =>
      alone(async () => {
        const { text: words, quote, references, files } = box.state();
        const text = quoted(quote, words);
        if (text.trim() === '' && files.length === 0) return;
        const sources = box.files.sources();
        if (sources.length < files.length) throw new FilesNotKept('a file is only on the host');
        const id = crypto.randomUUID();
        if (sources.length > 0) await kept.put(id, sources);
        const now = box.state();
        if (now.text !== words || now.quote !== quote || now.files.length !== files.length || now.files.some((file, at) => file.id !== files[at]!.id)) {
          await kept.remove(id);
          throw new WrittenMeanwhile('the message changed while it was put aside');
        }
        write([{ id, text, references: referencesIn(text, references), files: files.map(({ name }) => name), origin, at: Date.now() }, ...read()]);
        box.replace({ text: '', references: [] });
      }),
    /** Puts one back in a box that is empty. Until the host has its files it stays in the list too, so a page that closes loses none. */
    take: async (id: string, box: Box): Promise<void> => {
      let names = 0;
      let files: LocalFile[] = [];
      let isBack = false;
      await alone(async () => {
        const message = read().find((one) => one.id === id);
        if (message === undefined) return;
        names = message.files.length;
        if (names > 0) files = await kept.take(id);
        const { text, files: attached } = box.state();
        if (text !== '' || attached.length > 0) return; // the person went on writing
        box.replace(message);
        if (files.length > 0) box.files.attach(files);
        isBack = true;
      });
      if (isBack === false) return;
      if (files.length < names) throw new FilesGone('the browser no longer has all of its files');
      if (names > 0) {
        await box.files.settle();
        if (box.state().files.some(({ copy }) => copy === undefined)) return;
      }
      write(without(id));
      if (names > 0) await kept.remove(id);
    },
    remove: async (id: string): Promise<void> => {
      write(without(id));
      await kept.remove(id);
    },
  };
}
export type AsideMessages = ReturnType<typeof asideMessages>;
