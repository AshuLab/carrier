import type { SessionsReplies } from '../../connection/protocol.ts';
import { store } from '../base/store.ts';
import type { FileReadings } from './readings.ts';

export type FileLink = SessionsReplies['sessionLinks']['links'][number];
/** The most names the host takes at once. */
const BATCH = 200;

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
