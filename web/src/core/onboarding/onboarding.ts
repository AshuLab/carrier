import { store } from '../../../../src/client/base/store.ts';
import type { Checks } from '../machine/checks.ts';
import type { Preferences, PreferencesStore } from '../../../../src/client/preferences/preferences.ts';

// The first run, the rules of the Mac app's (docs/macos/onboarding.md): five steps that take the whole window, until the person ends or skips them.

export const onboardingSteps = ['welcome', 'agents', 'access', 'look', 'permissions'] as const;
export type OnboardingStep = (typeof onboardingSteps)[number];

/** The last two are for what an agent does, which Carrier does without. */
export type PermissionName = 'microphone' | 'accessibility' | 'notifications' | 'fullDiskAccess' | 'screenRecording';
/** `unknown` is one the system does not tell of. */
export type PermissionState = 'allowed' | 'notAsked' | 'denied' | 'unknown';
/** What this place can say of them and do; one it does not name is not shown. */
export type Permissions = {
  look: () => Promise<Partial<Record<PermissionName, PermissionState>>>;
  /** Asks the system, which asks the person. */
  ask: (name: PermissionName) => Promise<unknown>;
  /** Where the person allows it, in the system's own settings. */
  openSettings?: (name: PermissionName) => void;
  /** Takes the app out of the list of Accessibility and asks again. */
  reset?: () => void;
};
/** What a row offers; `nothing` when it can only be changed from outside. */
export type PermissionOffer = 'allowed' | 'ask' | 'openSettings' | 'nothing';
export type PermissionRow = { name: PermissionName; is: PermissionState; offer: PermissionOffer };

/** The ones in the way of something the person turned on. */
export function permissionsInTheWay(rows: PermissionRow[] = [], { 'dictation.enabled': dictates, 'dictation.global': anywhere }: Pick<Preferences, 'dictation.enabled' | 'dictation.global'>): PermissionName[] {
  const wanted: Partial<Record<PermissionName, boolean>> = { microphone: dictates, accessibility: dictates && anywhere, notifications: true };
  return rows.filter(({ name, is }) => is === 'denied' && wanted[name]).map(({ name }) => name);
}

export type OnboardingState = { showing: boolean; step: OnboardingStep; permissions?: PermissionRow[] };

export function onboarding({ preferences, checks, permissions, land }: { preferences: PreferencesStore; checks: Pick<Checks, 'start' | 'stop' | 'look'>; permissions: Permissions; /** Where the person starts working, after the one that opened by itself. */ land(): void }) {
  const { state, set, subscribe } = store<OnboardingState>({ showing: preferences.state()['onboarding.completed'] === false, step: 'welcome' });
  let isFirst = state().showing;
  const offerOf = (is: PermissionState): PermissionOffer => (is === 'allowed' ? 'allowed' : is === 'notAsked' ? 'ask' : permissions.openSettings ? 'openSettings' : 'nothing');
  const lookAtPermissions = async () => {
    const found = await permissions.look();
    set({ permissions: Object.entries(found).map(([name, is]) => ({ name: name as PermissionName, is, offer: offerOf(is) })) });
  };
  const look = () => {
    void lookAtPermissions();
    if (state().showing) void checks.look();
  };
  const begin = () => {
    void lookAtPermissions();
    checks.start(); // before its step, so that its rows are answered by then
  };
  const move = (by: 1 | -1) => {
    const step = onboardingSteps[onboardingSteps.indexOf(state().step) + by];
    if (step !== undefined) set({ step });
  };
  return {
    state,
    subscribe,
    start: () => (state().showing ? begin() : void lookAtPermissions()),
    next: () => move(1),
    back: () => move(-1),
    /** Ending and skipping are the same: the person has seen it. */
    finish: () => {
      preferences.set('onboarding.completed', true);
      checks.stop();
      if (isFirst) land();
      isFirst = false;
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
    resetAccessibility: permissions.reset,
  };
}
export type Onboarding = ReturnType<typeof onboarding>;
