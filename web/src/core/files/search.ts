import { store } from '../../../../src/client/base/store.ts';
import type { FileReadings } from './readings.ts';

const WAIT_MS = 150;
export type FileSearchState = { words: string; paths: string[]; /** There are more than these. */ cut: boolean; searching: boolean; problem?: Error };
const nothing = { paths: [], cut: false, searching: false, problem: undefined };

/** The files of a session found by name as the person types, in the order the host gives them: the filter of the tree, and the quick open. */
export function fileSearch(files: Pick<FileReadings, 'search'>) {
  const { state, set, subscribe } = store<FileSearchState>({ words: '', ...nothing });
  let timer: ReturnType<typeof setTimeout> | undefined;

  const ask = async (words: string) => {
    const isCurrent = () => state().words.trim() === words;
    try {
      const { matches, truncated } = await files.search(words);
      if (isCurrent()) set({ ...nothing, paths: matches.map(({ path }) => path), cut: truncated });
    } catch (error) {
      if (isCurrent()) set({ ...nothing, problem: error as Error });
    }
  };
  return {
    state,
    subscribe,
    /** What was found stays until the answer for the new words comes. */
    type: (words: string) => {
      clearTimeout(timer);
      const wanted = words.trim();
      if (wanted === '') return set({ words, ...nothing });
      set({ words, searching: true });
      timer = setTimeout(() => void ask(wanted), WAIT_MS);
    },
    stop: () => clearTimeout(timer),
  };
}
export type FileSearch = ReturnType<typeof fileSearch>;
