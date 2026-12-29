import { z } from 'zod';
import { defineTool } from '../mcp.ts';
import { type AllowedHost, unreachableRefusals } from '../allowed-hosts.ts';
import type { AskHost, OtherHosts } from '../other-hosts.ts';
import { harnessLabel, isScaleHarness } from '../levels.ts';
import { ChatRefused } from '../runner.ts';

/** The `host` of the tools that take one: a name or an id of `host_list`. */
export const hostInput = z.string().min(1).max(200).optional();

/** For the tools that do not reach another host yet. */
export function ownHostOnly(host: string | undefined, hosts: OtherHosts): void {
  if (hosts.isOwn(host) === false) throw new ChatRefused('session.host.notReachable', `Only the sessions of this host are listed: leave host out, or name this one, "${hosts.name}", not "${host}"`, { host: host!, own: hosts.name });
}

/** What of another host's `offers` is read here; one that leaves `createSession` out takes no session from another host. */
export const offersShape = z.object({ createSession: z.boolean().optional(), agents: z.array(z.object({ name: z.string().max(200), harness: z.string().max(100), found: z.boolean() })).max(1000) });

/** An account as `host_list` says it: `notOffered` when no other session can give it work (`driveable`). */
const asListed = ({ name, harness, found }: { name: string; harness: string; found: boolean }) => ({ name, harness, found, ...(!isScaleHarness(harness) && { notOffered: `Sessions on ${harnessLabel(harness)} take no work from another session` }) });

/** The accounts another host offers, as this one lists its own. */
export const remoteAccounts = async (ask: AskHost) => (await ask('offers', offersShape)).agents.map(asListed);

export const hostList = defineTool({
  name: 'host_list',
  description:
    'Lists this host (thisHost) and the other hosts the person allowed it to use, each with its name, id, answers, versionFits and accounts (name, harness, found: whether its program is there, notOffered: why it takes no work from another session); one that cannot be used says why in problem, and a problem beside hosts says that the list of the others cannot be read. ' +
    'Use it when a request names a host, or needs what this one may lack (another system, account or project): check the whole request before you start any of it, with account_list and project_list and their host for that host\'s models and projects. ' +
    'session_create takes one of them as host, when its versionFits is true. A host that is not listed is allowed by the person naming it with @.',
  access: 'readsAsSession',
  delegation: true,
  input: z.strictObject({}),
  handler: async (_args, { sessions }) => {
    const own = { name: sessions.host, thisHost: true, answers: true, versionFits: true, accounts: sessions.agents().map(asListed) };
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
        const offers = await sessions.hosts.ask(other, (ask) => ask('offers', offersShape));
        // a host of the same protocol from before this request is one whose version does not fit
        if (offers.createSession !== true) throw unreachableRefusals.incompatible();
        return { ...host, answers: true, versionFits: true, accounts: offers.agents.map(asListed) };
      } catch (error) {
        if (error instanceof ChatRefused === false) throw error;
        const answers = error.code !== 'host.unreachable' && error.code !== 'host.down';
        return { ...host, answers, ...(error.code === 'host.incompatible' && { versionFits: false }), problem: error.message };
      }
    });
    return { hosts: [own, ...(await Promise.all(others))] };
  },
});
