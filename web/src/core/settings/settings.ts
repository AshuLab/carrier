import type { Ask } from '../../../../src/client/connection/service.ts';
import type { SessionsReplies, SessionsRequest } from '../../../../src/client/connection/protocol.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import { resource } from '../base/resource.ts';
import { saver } from '../../../../src/client/base/saver.ts';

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
    /** Has the text generator title the sessions from before whose title is still their first line. How many it will. */
    regenerateTitles: () => changes.save('titles', () => host.ask('regenerateTitles', {})),
    /** The skills the account of a role runs; `fresh` looks again now. */
    skills: (role: Extract<SessionsRequest, { cmd: 'listSkills' }>['role'], fresh = false) => host.ask('listSkills', { role, ...(fresh && { fresh }) }),
    /** The models a role of that agent can have. */
    models: (harness: Extract<SessionsRequest, { cmd: 'harnessModels' }>['harness']) => host.ask('harnessModels', { harness }),
  };
}
export type Settings = ReturnType<typeof settingsStore>;
