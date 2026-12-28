import { store } from '../../../../src/client/base/store.ts';
import type { Calls, CallState } from '../../../../src/client/call/call.ts';
import { ANYWHERE, type Delivered, type Dictation } from '../dictation/dictation.ts';
import type { DictationState } from '../dictation/session.ts';
import type { Preferences, PreferencesStore } from '../../../../src/client/preferences/preferences.ts';

export type Floats = 'dictation' | 'call' | undefined;
/** How long it says where the text went; why it was not pasted stays until it is read. */
const SAID_MS: Partial<Record<Delivered, number>> = { pasted: 1500, copied: 4000 };

/** What is shown over the other apps: a dictation in no box, from the press until it said where its text went or its failure is taken away; else a call while the page is out of sight. */
export function whatFloats({ dictation, isTelling, call, isInSight, showsCall }: { dictation?: DictationState; isTelling: boolean; call: CallState['phase']; isInSight: boolean; showsCall: boolean }): Floats {
  if (dictation?.owner === ANYWHERE || dictation?.failure?.owner === ANYWHERE || isTelling) return 'dictation';
  return call !== 'off' && showsCall && isInSight === false ? 'call' : undefined;
}

type Parts = { calls: Calls; dictation: Dictation; preferences: PreferencesStore; /** Whether the person has the page in front, and when that changes. */ sight: { isInSight(): boolean; watch(changed: () => void): void } };
/** The window over the other apps: what is in it, and where the person wants it. */
export function floating({ calls, dictation, preferences, sight }: Parts) {
  const { state, set, subscribe } = store<{ shows: Floats }>({ shows: undefined });
  const { session, anywhere } = dictation;
  let isTelling = false;
  /** The person hid the control in this call. */
  let isCallHidden = false;
  let timer: ReturnType<typeof setTimeout> | undefined;
  const look = () => {
    const { phase } = calls.state();
    if (phase === 'off') isCallHidden = false;
    const showsCall = preferences.state()['call.widget.shown'] && isCallHidden === false;
    const shows = whatFloats({ dictation: session?.state(), isTelling, call: phase, isInSight: sight.isInSight(), showsCall });
    if (shows !== state().shows) set({ shows });
  };
  const forget = () => {
    clearTimeout(timer);
    isTelling = false;
    look();
  };
  let before = anywhere.state().delivered;
  anywhere.subscribe(() => {
    const { delivered } = anywhere.state();
    if (delivered !== before) {
      clearTimeout(timer);
      isTelling = delivered !== undefined;
      const most = delivered === undefined || delivered === 'going' ? undefined : SAID_MS[delivered];
      if (most !== undefined) timer = setTimeout(forget, most);
    }
    before = delivered;
    look();
  });
  for (const one of [calls, preferences, ...(session ? [session] : [])]) one.subscribe(look);
  sight.watch(look);
  look();

  return {
    state,
    subscribe,
    /** What the person chose, and where they dragged it to. */
    place: (chosen: Preferences) =>
      state().shows === 'call' ? { at: chosen['call.widget.position'], spot: chosen['call.widget.spot'] } : { at: chosen['dictation.widget.position'], spot: chosen['dictation.widget.spot'] },
    dragged: (spot: string) => {
      const { shows } = state();
      if (shows !== undefined && spot !== '') preferences.set(`${shows}.widget.spot`, spot);
    },
    hideCall: () => {
      isCallHidden = true;
      look();
    },
    /** Takes away what is left to read. */
    dismiss: () => {
      session?.dismissFailure();
      forget();
    },
  };
}
export type Floating = ReturnType<typeof floating>;
