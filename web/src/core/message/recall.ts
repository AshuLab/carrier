import { splitMessage, uploading, type AttachedFile } from '../../../../src/client/message/attachments.ts';

type Content = { text: string; files: AttachedFile[] };
type Box = {
  content(): Content;
  put(content: Content): void;
  /** What was sent, newest first. */
  sent(): string[];
  /** Reads what was sent before that; false when there is no more, or it could not be read. */
  readOlder?(): Promise<boolean>;
};
const sameFiles = (some: AttachedFile[], others: AttachedFile[]) => some.length === others.length && some.every(({ id }, at) => id === others[at]!.id);
/** How much is read for one step: a message that begins with rare words does not read a whole transcript. */
const PAGES = 10;

/**
 * The messages sent before, walked with Up and Down in the box. With something typed, only the ones that begin with it.
 * What was in the box comes back at the end of the walk. Changing the message that is shown ends it too: that is what is being written now, with the files there were before.
 */
export function recall(box: Box) {
  let walk: { at: number; before: Content; shown: Content; start: string } | undefined;
  let reading = false;

  const visited = (start: string) => box.sent().filter((message, at, all) => message.trim() !== '' && message !== all[at - 1] && message.toLowerCase().startsWith(start));
  const show = (at: number, message: string, { before, start }: { before: Content; start: string }) => {
    const content = splitMessage(message);
    walk = { at, before, start, shown: content };
    box.put(content);
  };
  const cancel = () => {
    if (walk === undefined) return;
    const { before } = walk;
    walk = undefined;
    box.put(before);
  };
  return {
    /** Which one is shown, 0 the newest, of how many are read; undefined out of a walk. */
    place: () => walk && { back: walk.at, of: visited(walk.start).length },
    /** What is being written: in a walk, what there was before it. */
    written: (): Content => walk?.before ?? box.content(),
    /** False when there is none before. */
    older: async (): Promise<boolean> => {
      const before = walk?.before ?? box.content();
      if (reading || before.files.some(uploading)) return false;
      const start = walk?.start ?? (before.text.trim() === '' ? '' : before.text.toLowerCase());
      const [wasAt, wasText] = [walk?.at, box.content().text];
      const at = wasAt === undefined ? 0 : wasAt + 1;
      reading = true;
      try {
        for (let page = 0; visited(start)[at] === undefined && page < PAGES; page++) if ((await box.readOlder?.()) !== true) break;
      } finally {
        reading = false;
      }
      const message = visited(start)[at];
      if (message === undefined || walk?.at !== wasAt || box.content().text !== wasText) return false; // the person went on meanwhile
      show(at, message, { before, start });
      return true;
    },
    newer: () => {
      if (walk === undefined) return;
      const message = visited(walk.start)[walk.at - 1];
      if (message === undefined) cancel();
      else show(walk.at - 1, message, walk);
    },
    cancel,
    /** Told of each change of the box. */
    follow: () => {
      const { text, files } = box.content();
      if (walk === undefined || (text === walk.shown.text && sameFiles(files, walk.shown.files))) return;
      const { before } = walk;
      walk = undefined;
      if (before.files.length > 0) box.put({ text, files: [...files, ...before.files] });
    },
  };
}
export type Recall = ReturnType<typeof recall>;
