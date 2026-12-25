import type { Ask } from '../connection/service.ts';
import type { SessionsReplies, SessionsRequest } from '../connection/protocol.ts';
import type { HostConnection } from './host.ts';
import { resource } from './resource.ts';
import { store } from './store.ts';

/** What Fleet did with a file that was saved: it reads it now, will read it when it starts, or goes on with what it had, and why. */
export type FleetAnswer = { engine: 'applied' | 'notRunning' } | { engine: 'refused'; reason: { code?: string; params: Record<string, string | number>; error: string } };

/** The two shapes the host says it in, as one; undefined for a change that is not Fleet's. */
export function fleetAnswer(reply: unknown): FleetAnswer | undefined {
  const { engine, reason, engineReason } = (reply ?? {}) as { engine?: FleetAnswer['engine']; reason?: object; engineReason?: object };
  if (engine === undefined) return undefined;
  return (engine === 'refused' ? { engine, reason: reason ?? engineReason } : { engine }) as FleetAnswer;
}

export type SavingState = {
  /** The changes on their way, by the key the screen gave each: a field, a row. */
  saving: string[];
  /** Why the last change of each key was not saved. */
  problems: Record<string, Error>;
  /** What Fleet did with the last change that was its own. */
  fleet?: FleetAnswer;
};

/** The changes a screen asks the host for, each under a key, so that the row that made it shows how it goes. The host checks every value and writes nothing it refuses. */
export function saver(saved: () => void = () => {}) {
  const { state, set, subscribe } = store<SavingState>({ saving: [], problems: {} });
  return {
    state,
    subscribe,
    /** What the host answered; undefined when it did not save it, or while the same key is being saved. */
    save: async <Reply>(key: string, ask: () => Promise<Reply>): Promise<Reply | undefined> => {
      if (state().saving.includes(key)) return undefined;
      const { [key]: _, ...problems } = state().problems;
      set({ saving: [...state().saving, key], problems });
      try {
        const reply = await ask();
        const fleet = fleetAnswer(reply);
        if (fleet !== undefined) set({ fleet });
        return reply;
      } catch (error) {
        set({ problems: { ...state().problems, [key]: error as Error } });
        return undefined;
      } finally {
        set({ saving: state().saving.filter((other) => other !== key) });
        saved(); // after a problem too: it can be that what is on screen is old
      }
    },
    clearProblem: (key: string) => {
      const { [key]: _, ...problems } = state().problems;
      set({ problems });
    },
  };
}
export type Saver = ReturnType<typeof saver>;

/** The requests that change a setting, each with the fields of its own. */
export type SettingChange = Extract<
  SessionsRequest['cmd'],
  | 'editSessionsSettings' | 'setAccounts' | 'addAccount' | 'editAccount' | 'removeAccount' | 'setTextGenerator'
  | 'createEngineConfig' | 'setWatchedRepos' | 'watchProject' | 'unwatchProject' | 'editBehavior'
  | 'editRole' | 'editRepoRole' | 'editPersona' | 'editFailover' | 'setLeadReviewer' | 'setOrchestratorProfile' | 'addExtraReviewer' | 'removeExtraReviewer' | 'setRepoExtraReviewers'
  | 'editSkills' | 'createSkill'
>;

/** The settings of a host. Each part is read while a screen shows it; `change` saves one and what is shown is read again. */
export function settingsStore(host: HostConnection) {
  const onFleet = (read: () => void) => host.follow('engineConfig', read);
  const onAccounts = (read: () => void) => host.follow('offers', read);
  const readings = {
    /** Fleet's: `exists` false on a host where it is not set up. */
    fleet: resource(onFleet, () => host.ask('getEngineConfig', {})),
    watched: resource(onFleet, () => host.ask('listWatchedRepos', {})),
    /** The accounts, the agents found with no account and the local servers. */
    accounts: resource(onAccounts, () => host.ask('providers', {})),
    /** The ones of sessions. The host does not say when they change, so another client's change shows when the screen opens again. */
    sessions: resource(onAccounts, () => host.ask('getSessionsSettings', {})),
    /** Who a role can sign as: the bots of Agent Forge. */
    bots: resource(onFleet, () => host.ask('listForgeAgents', {})),
    /** What the first setup of Fleet has to offer. */
    setup: resource(onFleet, () => host.ask('getEngineSetup', {})),
  };
  const shown = new Set<{ refresh(): unknown }>();
  for (const reading of Object.values(readings)) {
    const { start, stop } = reading;
    reading.start = () => {
      shown.add(reading);
      start();
    };
    reading.stop = () => {
      shown.delete(reading);
      stop();
    };
  }
  const changes = saver(() => {
    for (const reading of shown) reading.refresh();
  });
  return {
    ...readings,
    changes,
    change: <Command extends SettingChange>(key: string, cmd: Command, fields: Parameters<typeof host.ask<Command>>[1]) =>
      changes.save(key, () => (host.ask as Ask)(cmd, fields)) as Promise<SessionsReplies[Command] | undefined>,
    /** The skills the account of a role runs; `fresh` looks again now. */
    skills: (role: Extract<SessionsRequest, { cmd: 'listSkills' }>['role'], fresh = false) => host.ask('listSkills', { role, ...(fresh && { fresh }) }),
    /** The models a role of that agent can have. */
    models: (harness: Extract<SessionsRequest, { cmd: 'harnessModels' }>['harness']) => host.ask('harnessModels', { harness }),
  };
}
export type Settings = ReturnType<typeof settingsStore>;
