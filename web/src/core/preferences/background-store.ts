import { store } from '../../../../src/client/base/store.ts';
import { presetIn, type Legibility, type Preset } from './background.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import type { Scheme } from './themes.ts';

/** Why a picture was not taken; `reason` is what the browser said when it could not keep it. */
export class PictureRefused extends Error {
  why: 'unreadable' | 'tooLarge' | 'notAnImage' | 'notSaved';
  constructor(why: PictureRefused['why'], reason = '') {
    super(reason);
    this.why = why;
  }
}
/** The pictures of this client. A `source` is an address the page can draw. */
export type Pictures = {
  preset(name: Preset): string;
  /** Keeps a smaller copy and gives its name. It throws `PictureRefused`. */
  keep(file: File): Promise<string>;
  /** Undefined for one that is gone. */
  read(name: string): Promise<string | undefined>;
  remove(name: string): Promise<void>;
  /** Undefined when it cannot be drawn. */
  measure(source: string): Promise<Legibility | undefined>;
};
type Shown = { name: string; source: string; legibility?: Legibility };
const IMAGE = 'appearance.background.image';
const PRESET = 'appearance.background.preset';

/** The picture behind the window: the person's own, or one of ours, which follows the color scheme. */
export function backgroundStore({ preferences, scheme, pictures }: { preferences: PreferencesStore; scheme: { state(): { scheme: Scheme }; subscribe(listener: () => void): void }; pictures: Pictures }) {
  const { state, set, subscribe } = store<{ shown?: Shown; refused?: PictureRefused }>({});
  const chosen = () => ({ own: preferences.state()[IMAGE], preset: presetIn(preferences.state()[PRESET], scheme.state().scheme) });
  let own = chosen().own;
  let wanted: string | undefined;
  const follow = async () => {
    const now = chosen();
    if (own !== undefined && own !== now.own) void pictures.remove(own).catch((error: unknown) => console.error('A background picture could not be removed', error));
    own = now.own;
    const name = now.own ?? now.preset;
    if (name === wanted) return;
    wanted = name;
    const source = now.own === undefined ? now.preset && pictures.preset(now.preset) : await pictures.read(now.own).catch((error: unknown) => void console.error('The background picture could not be read', error));
    const legibility = source === undefined ? undefined : await pictures.measure(source);
    if (wanted === name) set({ shown: name === undefined || source === undefined ? undefined : { name, source, legibility } });
  };
  preferences.subscribe(() => void follow());
  scheme.subscribe(() => void follow());
  void follow();
  const choose = (image?: string, preset?: Preset) => {
    set({ refused: undefined });
    // what is chosen first, so that there is never a moment with none
    if (image === undefined) preferences.set(PRESET, preset);
    preferences.set(IMAGE, image);
    if (image !== undefined) preferences.set(PRESET, undefined);
  };
  return {
    state,
    subscribe,
    /** The picture of a preset, to show it before it is chosen. */
    sourceOf: pictures.preset,
    choosePreset: (preset: Preset) => choose(undefined, preset),
    remove: () => choose(),
    chooseFile: async (file: File) => {
      try {
        choose(await pictures.keep(file));
      } catch (error) {
        set({ refused: error instanceof PictureRefused ? error : new PictureRefused('notSaved', String(error)) });
      }
    },
  };
}
export type Background = ReturnType<typeof backgroundStore>;
