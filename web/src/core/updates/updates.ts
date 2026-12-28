import type { DesktopBridge, DesktopUpdate } from '../../platform/desktop-bridge.ts';
import { store } from '../../../../src/client/base/store.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';

const HOUR_MS = 3_600_000;
const DAY_MS = 24 * HOUR_MS;

/** The days a person can wait for others to try a release first, 0 being none. */
export const updateDelays = [0, 1, 3, 7, 14, 30];

/** Whether a release has been out long enough to be offered by itself; one with no date is. */
export function isOldEnough(released: string | undefined, days: number, now: number): boolean {
  const at = Date.parse(released ?? '');
  return updateDelays.includes(days) === false || Number.isNaN(at) || now - at >= days * DAY_MS;
}

export type UpdatesState = {
  /** What is offered; one the person chose to wait for is none. */
  phase: DesktopUpdate;
  checkedAt?: number;
  /** The last look could not be made. */
  isUnchecked: boolean;
  /** The look the person asked for is being made. */
  isChecking?: boolean;
  /** A version that is out and waits for the delay. */
  held?: string;
};

type Parts = { bridge: Pick<DesktopBridge, 'ask' | 'send' | 'onPick'>; preferences: Pick<PreferencesStore, 'state' | 'subscribe'> };
/** The updates of the desktop app: when to look for one, and which is offered (the Mac app's `UpdateFlow.swift` and `UpdateDelay.swift`). Undefined where the app does not update itself. */
export async function updatesStore({ bridge, preferences }: Parts) {
  const first = await bridge.ask('update');
  if (first === undefined) return undefined;
  const { state, set, subscribe } = store<UpdatesState>({ phase: first, isUnchecked: false });
  /** The person asked for this look: what it finds is not held back. */
  let isAsked = false;

  const take = (now: DesktopUpdate) => {
    const chosen = preferences.state();
    const isHeld = now.is === 'available' && isAsked === false && isOldEnough(now.date, chosen['updates.delayDays'], Date.now()) === false;
    set({ isChecking: false, held: isHeld ? now.version : undefined, phase: isHeld ? { is: 'none', isByHand: now.isByHand } : now, ...('checkedAt' in now && { checkedAt: now.checkedAt, isUnchecked: 'isUnchecked' in now && now.isUnchecked === true }) });
    if (state().phase.is === 'available' && chosen['updates.install'] && now.isByHand !== true) bridge.send({ do: 'update', step: 'download' });
  };
  const look = () => {
    if (preferences.state()['updates.check'] === false || ['none', 'available'].includes(state().phase.is) === false) return;
    isAsked = false;
    bridge.send({ do: 'update', step: 'check' });
  };
  bridge.onPick((id) => id === 'update' && void bridge.ask('update').then((now) => now && take(now)));
  const every = setInterval(look, HOUR_MS);
  take(first);
  look();

  return {
    state,
    subscribe,
    checkNow: () => {
      isAsked = true;
      set({ isChecking: true });
      bridge.send({ do: 'update', step: 'check' });
    },
    /** The one button of an update: gets it, restarts into it or tries again. */
    press: () => {
      const { is } = state().phase;
      if (is === 'available' || is === 'failed') bridge.send({ do: 'update', step: 'download' });
      if (is === 'ready') bridge.send({ do: 'update', step: 'install' });
    },
    stop: () => clearInterval(every),
  };
}
export type Updates = NonNullable<Awaited<ReturnType<typeof updatesStore>>>;

/** What the pill of the sidebar says of an update to who points at it. */
export function updateHelp(phase: Exclude<DesktopUpdate, { is: 'none' }>, locale: string): string {
  if (phase.is === 'installing') return copy.updatesHelpRestarting(locale);
  if (phase.is === 'downloading') return copy.updatesHelpDownloading(locale, phase);
  return { available: copy.updatesHelpAvailable, ready: copy.updatesHelpRestart, failed: copy.updatesHelpFailed }[phase.is](locale, phase);
}

/** What is said of an update on its way, and the button that moves it; undefined with nothing new. `isWorking` is a step that runs. */
export function updateWords(phase: DesktopUpdate, locale: string): { says: string; button: string; isWorking: boolean } | undefined {
  switch (phase.is) {
    case 'none': return undefined;
    case 'available': return phase.isByHand
      ? { says: copy.updatesAvailableByHand(locale, phase), button: copy.updatesActionDownload(locale), isWorking: false }
      : { says: copy.updatesAvailable(locale, phase), button: copy.updatesActionUpdate(locale), isWorking: false };
    case 'downloading': return { says: copy.updatesDownloading(locale, phase), button: copy.updatesActionUpdate(locale), isWorking: true };
    case 'ready': return { says: copy.updatesDownloaded(locale, phase), button: copy.updatesActionRestart(locale), isWorking: false };
    case 'installing': return { says: copy.updatesRestarting(locale), button: copy.updatesActionRestart(locale), isWorking: true };
    case 'failed': return { says: copy.updatesFailed(locale, phase), button: copy.updatesActionRetry(locale), isWorking: false };
  }
}
