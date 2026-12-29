import { splitMessage } from '../../../../src/client/message/attachments.ts';
import { withoutPastes } from '../message/pasted.ts';

const KEY = 'carrier.newSessionPrompts';
const LIMIT = 50;
/** One that is longer is not kept: cut, it would come back as another message. */
const LONGEST = 4000;

/** The first messages of the sessions started here, for the box of a new one, which has no conversation to walk. Only what was typed is kept. */
export function newSessionPrompts(memory: Pick<Storage, 'getItem' | 'setItem'>) {
  /** Newest first. */
  const recent = (): string[] => {
    try {
      const kept: unknown = JSON.parse(memory.getItem(KEY) ?? '[]');
      return Array.isArray(kept) ? kept.filter((one) => typeof one === 'string') : [];
    } catch {
      return [];
    }
  };
  return {
    recent,
    remember: (message: string) => {
      const typed = withoutPastes(splitMessage(message).text);
      if (typed === '' || typed.length > LONGEST) return;
      try {
        memory.setItem(KEY, JSON.stringify([typed, ...recent().filter((one) => one !== typed)].slice(0, LIMIT)));
      } catch {
        // a full storage: the session was started all the same
      }
    },
  };
}
