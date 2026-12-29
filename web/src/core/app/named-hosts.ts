import type { Reference } from '../../../../src/client/connection/protocol.ts';
import { Refused } from '../../../../src/client/connection/service.ts';
import { shownHosts, type Host, type Hosts } from './hosts.ts';

// Another host named in a message (docs/adr/server/0126), the rules of the apps' (`HostReferences.swift`): which ones the `@` list offers, and what naming one asks before the message goes.

type HostReference = Extract<Reference, { kind: 'host' }>;
export type NamedHost = { serverId: string; name: string; icon?: string; answers: boolean };

/** The id a host says of itself, or said last; none for one that never answered. */
export const serverIdOf = ({ catalog, record }: Host): string | undefined => catalog.state().info?.serverId ?? record?.serverId;

/** Whether a host can be given others to use; undefined while it has not said. */
export const takesHosts = ({ catalog }: Host): boolean | undefined => {
  const { offers } = catalog.state();
  return offers && offers.allowedHosts === true;
};

/** The hosts a box of `on` offers: neither itself nor this machine, which has no address for another. One that does not answer is listed, not to be picked. */
export function namedHosts(hosts: Host[], on: string): NamedHost[] {
  const own = hosts.find(({ id }) => id === on);
  if (own === undefined || takesHosts(own) !== true) return [];
  return shownHosts(hosts).flatMap((host) => {
    const serverId = serverIdOf(host);
    const answers = host.connection.state().status === 'connected';
    if (host.record === undefined || host.id === on || serverId === undefined || serverId === serverIdOf(own) || (answers ? takesHosts(host) !== true : takesHosts(host) === false)) return [];
    return [{ serverId, name: host.record.name, icon: host.record.icon, answers }];
  });
}

/** The host with this id among the ones of this client, to open what is there. */
export const hostWith = (hosts: Host[], serverId: string): Host | undefined => shownHosts(hosts).find((host) => serverIdOf(host) === serverId);

export type Missed = { host: string; reason: Error };
/** What the person says of a host that is not allowed yet. */
export type Said = 'allow' | 'without' | 'cancel';

/**
 * Gives the server of a box each host its message names, asking the person first for one it may not use yet. `go` is whether the message is to be sent.
 * One that is allowed already is given again, since its token may have been renewed.
 */
export async function giveHosts(hosts: Pick<Hosts, 'state' | 'allow'>, on: string, named: HostReference[], ask: (host: string) => Promise<Said>): Promise<{ go: boolean; missed: Missed[] }> {
  const missed: Missed[] = [];
  const server = hosts.state().hosts.find(({ id }) => id === on);
  // the send says what is wrong with a server that does not answer
  const allowed = await server?.connection.ask('allowedHosts', {}).then((reply) => reply.hosts, () => undefined);
  if (allowed === undefined) return { go: true, missed };
  for (const { serverId } of named) {
    const host = shownHosts(hosts.state().hosts).find((one) => one.record !== undefined && one.id !== on && serverIdOf(one) === serverId);
    if (host?.record === undefined) continue;
    const { name, url, hasToken } = host.record;
    const kept = allowed.find((one) => one.serverId === serverId);
    if (kept !== undefined && hasToken === false && kept.address === url) continue;
    const said = kept === undefined ? await ask(name) : 'allow';
    if (said === 'cancel') return { go: false, missed };
    if (said === 'without') continue;
    try {
      await hosts.allow(on, host.id, serverId);
    } catch (error) {
      // one allowed before still is: only a token the person can renew is worth telling then
      if (kept === undefined || (error instanceof Refused && error.code === 'host.token')) missed.push({ host: name, reason: error as Error });
    }
  }
  return { go: true, missed };
}

type Held = {
  hosts: Pick<Hosts, 'state' | 'allow'>;
  on: string;
  /** What the box holds, to tell whether it changed, and the hosts it names. */
  read(): { named: HostReference[]; all: string };
  ask(host: string): Promise<Said>;
  /** Whether the box is still on screen. */
  isHere(): boolean;
};

/**
 * Sends a message that names hosts once they have answered, unless its box holds something else by then or is gone: what is written stays in it.
 * Answers the hosts that could not be given, for the person to be told. A box that is gone asks nothing and gives nothing.
 */
export async function sendNaming({ hosts, on, read, ask, isHere }: Held, deliver: () => void): Promise<Missed[]> {
  const asked = read();
  const { go, missed } = await giveHosts(hosts, on, asked.named, async (host) => {
    const said = isHere() ? await ask(host) : 'cancel';
    return isHere() ? said : 'cancel';
  });
  if (isHere() === false) return [];
  if (go && read().all === asked.all) deliver();
  return missed;
}
