import { z } from 'zod';
import { defineTool } from '../mcp.ts';
import type { AllowedHost } from '../allowed-hosts.ts';
import type { AskHost, OtherHosts } from '../other-hosts.ts';
import { ChatRefused } from '../runner.ts';

/** The `host` of the tools that take one: a name or an id of `host_list`. */
export const hostInput = z.string().min(1).max(200).optional();

/** For the tools that do not reach another host yet. */
export function ownHostOnly(host: string | undefined, hosts: OtherHosts): void {
  if (hosts.isOwn(host) === false) throw new ChatRefused('session.host.notReachable', `Sessions on another host cannot be listed or created yet: leave host out, or name this one, "${hosts.name}", not "${host}"`, { host: host!, own: hosts.name });
}

const offers = z.object({ agents: z.array(z.object({ name: z.string().max(200), harness: z.string().max(100), found: z.boolean() })).max(1000) });

/** The accounts another host offers, as this one lists its own. */
export const remoteAccounts = async (ask: AskHost) => (await ask('offers', offers)).agents;

export const hostList = defineTool({
  name: 'host_list',
  description:
    'Lists this host (thisHost) and the other hosts the person allowed it to use, each with its name, id, answers, versionFits and accounts (name, harness, found: whether its program is there); one that cannot be used says why in problem, and a problem beside hosts says that the list of the others cannot be read. ' +
    'Use it when a request names a host, or needs what this one may lack (another system, account or project): check the whole request before you start any of it, with account_list and project_list and their host for that host\'s models and projects. ' +
    'session_create does not take another host yet. A host that is not listed is allowed by the person naming it with @.',
  access: 'readsAsSession',
  delegation: true,
  input: z.strictObject({}),
  handler: async (_args, { sessions }) => {
    const own = { name: sessions.host, thisHost: true, answers: true, versionFits: true, accounts: sessions.agents().map(({ name, harness, found }) => ({ name, harness, found })) };
    let allowed: AllowedHost[];
    try {
      allowed = sessions.hosts.allowed();
    } catch (error) {
      if (error instanceof ChatRefused === false) throw error;
      return { hosts: [own], problem: error.message };
    }
    // all at once, each with its own bound, so a slow one holds up nothing
    const others = allowed.map(async (other) => {
      const host = { name: other.name, id: other.serverId };
      try {
        return { ...host, answers: true, versionFits: true, accounts: await sessions.hosts.ask(other, remoteAccounts) };
      } catch (error) {
        if (error instanceof ChatRefused === false) throw error;
        const answers = error.code !== 'host.unreachable' && error.code !== 'host.down';
        return { ...host, answers, ...(error.code === 'host.incompatible' && { versionFits: false }), problem: error.message };
      }
    });
    return { hosts: [own, ...(await Promise.all(others))] };
  },
});
