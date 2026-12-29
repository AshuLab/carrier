import { shownHosts, type Host, type Hosts } from './hosts.ts';
import { serverIdOf, takesHosts } from './named-hosts.ts';

// Who may use a host (docs/adr/server/0126), the rules of the apps' (`HostUsers.swift`).

/** The hosts whose agents may use one, and those that could not be asked. */
export type HostUsers = { allowed: Host[]; unasked: Host[] };

/** Asks every host but the one it is about, all at once. One that takes no other hosts was never given one: it is in neither list. */
async function askServers<Reply>(hosts: Host[], serverId: string, ask: (host: Host) => Promise<Reply>) {
  const servers = shownHosts(hosts).filter((host) => serverIdOf(host) !== serverId && takesHosts(host) !== false);
  const replies = await Promise.allSettled(servers.map(ask));
  return {
    answered: replies.flatMap((reply, at) => (reply.status === 'fulfilled' ? [{ host: servers[at]!, reply: reply.value }] : [])),
    unasked: servers.filter((_, at) => replies[at]!.status === 'rejected'),
  };
}

export async function usersOf(hosts: Host[], serverId: string): Promise<HostUsers> {
  const { answered, unasked } = await askServers(hosts, serverId, (host) => host.connection.ask('allowedHosts', {}));
  return { allowed: answered.filter(({ reply }) => reply.hosts.some((one) => one.serverId === serverId)).map(({ host }) => host), unasked };
}

/** Takes from one host the permission to use another. */
export const disallow = (host: Host, serverId: string) => host.connection.ask('removeAllowedHost', { serverId });

/** Removes a host, then takes the permission to use it from every other, which can take as long as the slowest: `kept` are those that did not answer. Undefined when it was not removed. */
export async function removeHost(hosts: Pick<Hosts, 'state' | 'remove'>, host: Host): Promise<{ kept: Promise<Host[]> } | undefined> {
  const serverId = serverIdOf(host);
  if ((await hosts.remove(host.id)) === undefined) return undefined;
  const others = hosts.state().hosts.filter(({ id }) => id !== host.id);
  // the same server under another entry is still one of the hosts
  if (serverId === undefined || others.some((other) => serverIdOf(other) === serverId)) return { kept: Promise.resolve([]) };
  return { kept: askServers(others, serverId, (other) => disallow(other, serverId)).then(({ unasked }) => unasked) };
}
