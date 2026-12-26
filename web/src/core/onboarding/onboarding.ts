import { store } from '../base/store.ts';
import type { Checks } from '../machine/checks.ts';
import type { PreferencesStore } from '../preferences/preferences.ts';

// The first run, the rules of the Mac app's (docs/macos/onboarding.md): five steps that take the whole window, until the person ends or skips them.

export const onboardingSteps = ['welcome', 'look', 'tools', 'permissions', 'done'] as const;
export type OnboardingStep = (typeof onboardingSteps)[number];

/** The first is for Carrier and the rest for what an agent does, which Carrier does without. The microphone and Accessibility come with the speech engine. */
export type PermissionName = 'notifications' | 'fullDiskAccess' | 'screenRecording';
/** `unknown` is one the system does not tell of. */
export type PermissionState = 'allowed' | 'notAsked' | 'denied' | 'unknown';
/** What this place can say of them and do; one it does not name is not shown. */
export type Permissions = {
  look: () => Promise<Partial<Record<PermissionName, PermissionState>>>;
  /** Asks the system, which asks the person. */
  ask: (name: PermissionName) => Promise<unknown>;
  /** Where the person allows it, in the system's own settings. */
  openSettings?: (name: PermissionName) => void;
};
/** What a row offers; `nothing` when it can only be changed from outside. */
export type PermissionOffer = 'allowed' | 'ask' | 'openSettings' | 'nothing';
export type PermissionRow = { name: PermissionName; offer: PermissionOffer };

export type OnboardingState = { showing: boolean; step: OnboardingStep; permissions?: PermissionRow[] };

export function onboarding({ preferences, checks, permissions }: { preferences: PreferencesStore; checks: Pick<Checks, 'start' | 'stop' | 'look'>; permissions: Permissions }) {
  const { state, set, subscribe } = store<OnboardingState>({ showing: preferences.state()['onboarding.completed'] === false, step: 'welcome' });
  const offerOf = (is: PermissionState): PermissionOffer => (is === 'allowed' ? 'allowed' : is === 'notAsked' ? 'ask' : permissions.openSettings ? 'openSettings' : 'nothing');
  const lookAtPermissions = async () => {
    const found = await permissions.look();
    set({ permissions: Object.entries(found).map(([name, is]) => ({ name: name as PermissionName, offer: offerOf(is) })) });
  };
  const look = () => {
    if (state().showing === false) return;
    void checks.look();
    void lookAtPermissions();
  };
  const begin = () => {
    checks.start(); // before its step, so that its rows are answered by then
    void lookAtPermissions();
  };
  const move = (by: 1 | -1) => {
    const step = onboardingSteps[onboardingSteps.indexOf(state().step) + by];
    if (step !== undefined) set({ step });
  };
  return {
    state,
    subscribe,
    start: () => void (state().showing && begin()),
    next: () => move(1),
    back: () => move(-1),
    /** Ending and skipping are the same: the person has seen it. */
    finish: () => {
      preferences.set('onboarding.completed', true);
      checks.stop();
      set({ showing: false, step: 'welcome' });
    },
    /** Again, because the person asks. */
    show: () => {
      set({ showing: true, step: 'welcome' });
      begin();
    },
    /** The person installs and allows things somewhere else, so it looks again when they come back. */
    look,
    ask: async (name: PermissionName) => {
      await permissions.ask(name);
      await lookAtPermissions();
    },
    openSettings: (name: PermissionName) => permissions.openSettings?.(name),
  };
}
export type Onboarding = ReturnType<typeof onboarding>;
