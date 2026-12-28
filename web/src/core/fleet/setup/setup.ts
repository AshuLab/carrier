import { Refused } from '../../../../../src/client/connection/service.ts';
import { store } from '../../../../../src/client/base/store.ts';
import type { Catalog } from '../../../../../src/client/host/catalog.ts';
import type { Settings } from '../../settings/settings.ts';
import { creationOf, firstDraft, identitiesFor, reconciled, type Mode, type SetupDraft } from './draft.ts';
import { setupFacts, type SetupFacts } from './facts.ts';

export type SetupStep = 'who' | 'identities' | 'accounts' | 'repos' | 'summary';
export type SetupOutcome =
  | { is: 'created' }
  /** Somebody made the file meanwhile; it was not touched. */
  | { is: 'alreadySetUp' }
  | { is: 'refused'; /** The part of the file. */ path: string; problem: string }
  /** The sessions service is older than the page and does not know the request. */
  | { is: 'olderService' }
  | { is: 'failed'; error?: Error };
export type SetupState = { step: SetupStep; /** Both absent until the machine said what it has. */ facts?: SetupFacts; draft?: SetupDraft; creating: boolean; outcome?: SetupOutcome };

export const stepsOf = (mode: Mode): SetupStep[] => ['who', ...(mode === 'bots' ? (['identities'] as const) : []), 'accounts', 'repos', 'summary'];

function outcomeOf(error: Error | undefined): SetupOutcome {
  if (error instanceof Refused === false) return { is: 'failed', error };
  if (error.code === 'request.invalid') return { is: 'olderService' };
  const { path, problem } = error.params;
  if (error.code !== 'config.problem' || path === undefined || problem === undefined) return { is: 'failed', error };
  return path === '(file)' && problem === 'alreadySetUp' ? { is: 'alreadySetUp' } : { is: 'refused', path: String(path), problem: String(problem) };
}

/** The first setup of Fleet, step by step. It makes the file and starts nothing. */
export function fleetSetup(settings: Settings, catalog: Pick<Catalog, 'state' | 'subscribe'>) {
  const { state, set, subscribe } = store<SetupState>({ step: 'who', creating: false });
  const readings = [settings.setup, settings.accounts];
  let leave: (() => void)[] = [];

  const read = () => {
    if (readings.some((reading) => reading.state().value === undefined && reading.state().refused === undefined)) return;
    const facts = setupFacts(settings.setup.state().value, settings.accounts.state().value?.accounts ?? [], catalog.state().projects);
    const { draft } = state();
    set({ facts, draft: draft === undefined ? firstDraft(facts) : reconciled(draft, facts) });
  };
  const change = (fields: Partial<SetupDraft>) => {
    const { draft } = state();
    if (draft !== undefined) set({ draft: { ...draft, ...fields }, outcome: undefined });
  };
  const move = (by: 1 | -1) => {
    const steps = stepsOf(state().draft?.mode ?? 'me');
    set({ step: steps[steps.indexOf(state().step) + by] ?? state().step });
  };

  return {
    state,
    subscribe,
    start: () => {
      if (leave.length > 0) return;
      leave = [...readings, catalog].map((one) => one.subscribe(read));
      for (const reading of readings) reading.start();
      read();
    },
    stop: () => {
      for (const end of leave) end();
      leave = [];
      for (const reading of readings) reading.stop();
    },
    change,
    /** Only on the first step: it decides which ones follow. */
    chooseMode: (mode: Mode) => {
      const { facts, step } = state();
      if (facts !== undefined && step === 'who') change({ mode, identities: identitiesFor(mode, facts) });
    },
    next: () => move(1),
    back: () => move(-1),
    /** Whether the file can be written now, with what was chosen and what would be for the rest. */
    canFinish: () => {
      const { draft, facts, step } = state();
      return step !== 'who' && draft !== undefined && facts !== undefined && creationOf(draft, facts) !== undefined;
    },
    finish: async () => {
      const { draft, facts, creating } = state();
      const creation = draft && facts && creationOf(draft, facts);
      if (creating || creation === undefined) return;
      set({ creating: true, outcome: undefined });
      const created = await settings.change('setup', 'createEngineConfig', creation);
      set({ creating: false, outcome: created === undefined ? outcomeOf(settings.changes.state().problems.setup) : { is: 'created' } });
    },
  };
}
export type FleetSetupStore = ReturnType<typeof fleetSetup>;
