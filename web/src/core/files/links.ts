import type { SessionsReplies } from '../../../../src/client/connection/protocol.ts';
import { store } from '../../../../src/client/base/store.ts';
import type { FileReadings } from './readings.ts';

export type FileLink = SessionsReplies['sessionLinks']['links'][number];
/** The most names the host takes at once. */
const BATCH = 200;

/** What a click on a file does: it opens in the Files panel, in the program this machine has for it, or is shown in its folder. */
export type LinkAction = { do: 'reveal'; path: string; line?: number; isFolder: boolean } | { do: 'open' | 'show'; path: string };

/** `folder` is the session's, when its files are on this machine: only those can be opened or shown there, the first with ⌘ or Ctrl and the second with ⌥ or Alt. Undefined does nothing. */
export function linkAction({ path, line, inside, kind }: FileLink, folder: string | undefined, { mod = false, alt = false }: { mod?: boolean; alt?: boolean } = {}): LinkAction | undefined {
  const here = folder && (inside ? `${folder}${path === '' ? '' : `/${path}`}` : path);
  if (here && alt) return { do: 'show', path: here };
  if (here && mod) return { do: 'open', path: here };
  if (inside) return { do: 'reveal', path, line, isFolder: kind === 'folder' };
  return here ? { do: 'show', path: here } : undefined;
}

/** Which of the names an agent wrote are files, asked once for each and together for the ones that show at once. */
export function fileLinks(files: Pick<FileReadings, 'links'>) {
  const { state, set, subscribe } = store<{ found: Record<string, FileLink> }>({ found: {} });
  const asked = new Set<string>();
  const absent = new Set<string>();
  let queue: string[] = [];

  const flush = async () => {
    const names = queue;
    queue = [];
    for (let from = 0; from < names.length; from += BATCH) {
      const batch = names.slice(from, from + BATCH);
      const links = await files.links(batch).then((reply) => reply.links, () => []); // a name with no answer is only text, and is asked again when the turn ends
      const found = { ...state().found, ...Object.fromEntries(links.map((link) => [link.name, link])) };
      for (const name of batch) if (Object.hasOwn(found, name) === false) absent.add(name);
      if (links.length > 0) set({ found });
    }
  };
  const want = (names: string[]) => {
    if (names.length === 0) return;
    if (queue.length === 0) queueMicrotask(() => void flush());
    queue.push(...names);
  };
  return {
    state,
    subscribe,
    ask: (names: string[]) => {
      const fresh = [...new Set(names)].filter((name) => asked.has(name) === false);
      for (const name of fresh) asked.add(name);
      want(fresh);
    },
    /** The agent can have made the files that were not there. */
    turnEnded: () => {
      const again = [...absent];
      absent.clear();
      want(again);
    },
  };
}
export type FileLinks = ReturnType<typeof fileLinks>;
