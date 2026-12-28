import { store } from '../../../../src/client/base/store.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { decideAwake, endOf, holds, lengthOf, type AwakeDecision, type ByHand, type Power } from './rules.ts';
import { endedWords, waitingWords } from './words.ts';

const LONGEST_WAIT_MS = 60_000;

type Outside = {
  preferences: PreferencesStore;
  /** Holds the machine, and its screen, or lets go. */
  hold: (what: { system: boolean; screen: boolean }) => void;
  notify: (words: { title: string; body: string }) => void;
  locale: string;
  now?: () => number;
};
export type AwakeState = { decision: AwakeDecision; byHand?: ByHand; /** When it was last looked at, for the time left. */ now: number };

/** Holds this machine awake while the person or the agents ask for it. Nothing asked for by hand outlives the page, so nobody spends a battery without knowing. */
export function keepAwake({ preferences, hold, notify, locale, now = Date.now }: Outside) {
  const { state, set, subscribe } = store<AwakeState>({ decision: {}, now: now() });
  let [working, worked, power]: [boolean, number | undefined, Power] = [false, undefined, { onBattery: false }];
  let held = { system: false, screen: false };
  let timer: ReturnType<typeof setTimeout> | undefined;

  /** `asked` is a change of the person's, which is never told as an end. */
  const look = (asked = false) => {
    const { decision: before, byHand } = state();
    const at = now();
    if (working) worked = at;
    const chosen = preferences.state();
    const kept = byHand?.until !== undefined && byHand.until <= at ? undefined : byHand;
    const decision = decideAwake({ now: at, byHand: kept, preferences: chosen, working, worked, power });
    const next = { system: holds(decision), screen: holds(decision) && chosen['awake.screen'] };
    if (next.system !== held.system || next.screen !== held.screen) hold((held = next));
    set({ decision, byHand: kept, now: at });
    clearTimeout(timer);
    const end = endOf(decision);
    if (end !== undefined) timer = setTimeout(look, Math.min(end - at, LONGEST_WAIT_MS)); // each minute, for the time left
    const ordinary = before.reason?.by !== 'hand' && decision.blocked === undefined; // the agents ended and the while after them too
    if (holds(before) && next.system === false && asked === false && ordinary === false && chosen['awake.notify']) notify(endedWords(decision.blocked, locale));
  };
  const start = (minutes: number) => {
    const length = lengthOf(minutes);
    set({ byHand: { minutes: length, ...(length > 0 && { until: now() + length * 60_000 }) } });
    look(true);
    const { blocked } = state().decision;
    if (blocked !== undefined) notify(waitingWords(blocked, locale));
  };
  const stop = () => {
    set({ byHand: undefined });
    look(true);
  };
  preferences.subscribe(() => look(true));
  return {
    state,
    subscribe,
    start,
    stop,
    toggle: () => (state().decision.reason?.by === 'hand' ? stop() : start(preferences.state()['awake.minutes'])),
    /** Whether an epic or a session of this machine works. */
    setWorking: (now: boolean) => {
      if (now === working) return;
      if (working) look(); // the while after it counts from now
      working = now;
      look();
    },
    setPower: (now: Power) => {
      power = now;
      look();
    },
  };
}
export type KeepAwake = ReturnType<typeof keepAwake>;
