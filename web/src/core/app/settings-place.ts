import { remember } from '../base/memory.ts';
import { store } from '../../../../src/client/base/store.ts';

const SETTINGS = 'carrier.settings';
const MOST = 50;
/** `path` is the page and what is open in it (`settingsPath`), kept while Settings is closed for the next time. */
type SettingsPlace = { isOpen: boolean; path?: string };

function keptIn(tab: Pick<Storage, 'getItem'>): SettingsPlace {
  try {
    const { isOpen, path } = JSON.parse(tab.getItem(SETTINGS) ?? '{}');
    return { isOpen: isOpen === true, ...(typeof path === 'string' && { path }) };
  } catch {
    return { isOpen: false };
  }
}

/** Settings, over whatever the person looks at, with a way back of its own through its pages, as in the Mac app. */
export function settingsPlace(tab: Pick<Storage, 'getItem' | 'setItem'>) {
  const { state, set, subscribe } = store<SettingsPlace>(keptIn(tab));
  subscribe(() => remember(tab, SETTINGS, JSON.stringify(state())));
  let [behind, ahead]: [(string | undefined)[], (string | undefined)[]] = [[], []];
  const step = (from: typeof behind, to: typeof behind) => {
    if (from.length === 0) return;
    to.push(state().path);
    set({ isOpen: true, path: from.pop() });
  };
  return {
    state,
    subscribe,
    /** With no page, the one it was on. */
    show: (path = state().path) => {
      if (state().isOpen && path !== state().path) [behind, ahead] = [[...behind, state().path].slice(-MOST), []];
      set({ isOpen: true, path });
    },
    close: () => {
      if (state().isOpen === false) return;
      [behind, ahead] = [[], []];
      set({ ...state(), isOpen: false });
    },
    hasBack: () => behind.length > 0,
    hasForward: () => ahead.length > 0,
    back: () => step(behind, ahead),
    forward: () => step(ahead, behind),
  };
}
