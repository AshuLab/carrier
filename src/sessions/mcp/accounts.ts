import { z } from 'zod';
import { childOptions, harnessLabel, isScaleHarness, levelOf } from '../levels.ts';
import { defineTool } from '../mcp.ts';
import { hostInput, remoteAccounts } from './host.ts';
import { createScopedLogger } from '@ashulab/universal-logger';

const log = createScopedLogger('sessions');

const options = z.object({ options: z.array(z.object({ id: z.string().max(100), values: z.array(z.object({ id: z.string().max(200), label: z.string().max(500) })).max(1000) })).max(100) });

/** The configured accounts (the agents of `sessions.json`), the level each would have as a provider run of the calling session and, when asked, what each one's harness lists as models and reasoning efforts. */
export const accountList = defineTool({
  name: 'account_list',
  description:
    'Lists the accounts work can go to: each one\'s name, harness, whether it is found, and runLevel, the permission level (0 reads only, 1 changes and asks before each change, 2 edits without asking, 3 acts with no check, the auto mode of Claude only) it would run at as a provider run of this session. ' +
    'When this session may not start provider runs (its options are off the permission scale, or its harness is too old), or an account runs on a harness with no permission levels (Antigravity), notOffered says why and there is no runLevel. ' +
    'Pass models: true to also get each account\'s models and reasoning efforts; it starts each one briefly, so it is slower. host is optional: an allowed host of host_list (its name, or its id when two share it) lists that host\'s accounts, with no runLevel, as a provider run never crosses hosts.',
  access: 'readsAsSession',
  input: z.strictObject({ models: z.boolean().optional(), host: hostInput }),
  handler: async ({ models = false, host }, { sessionId, sessions }) => {
    const other = sessions.hosts.find(host);
    if (other !== undefined) {
      const accounts = await sessions.hosts.ask(
        other,
        async (ask) => {
          // a probe starts the agent over there; one that hangs leaves only its own account without models
          const offer = async (agent: string) => (await ask('agentOptions', options, { agent }, 30_000)).options;
          return Promise.all((await remoteAccounts(ask)).map(async (account) => ({ ...account, ...(models && (await listModels(offer, account.name, account.found, 'that host'))) })));
        },
        models ? 45_000 : undefined,
      );
      return { accounts };
    }
    const caller = sessions.snapshot(sessionId);
    const notOffered = sessions.delegationRefusal(sessionId);
    const callerLevel = notOffered === undefined && isScaleHarness(caller.harness) ? levelOf(caller.harness, caller.options) : undefined;
    return {
      accounts: await Promise.all(
        sessions.agents().map(async ({ name, harness, found }) => {
          const level = callerLevel !== undefined && isScaleHarness(harness) ? childOptions(harness, sessions.agentOptions(name), callerLevel).level : undefined;
          const offered = models ? await listModels(sessions.offer, name, found, 'this machine') : {};
          return { name, harness, found, ...(level !== undefined && { runLevel: level }), ...(notOffered !== undefined && { notOffered }), ...(notOffered === undefined && !isScaleHarness(harness) && { notOffered: `Sessions on ${harnessLabel(harness)} cannot start provider runs` }), ...offered };
        }),
      ),
    };
  },
});

/** What the option probe lists for one account; a probe that fails, or an account that is not found, leaves them out and says so (the cause stays in the log). */
async function listModels(offer: (name: string) => Promise<{ id: string; values: { id: string; label: string }[] }[]>, name: string, found: boolean, where: string) {
  if (found === false) return { modelsUnavailable: `This account is not found on ${where}` };
  try {
    const options = await offer(name);
    return { models: options.find((option) => option.id === 'model')?.values.map(({ id, label }) => ({ id, label })) ?? [], efforts: options.find((option) => option.id === 'effort')?.values.map(({ id }) => id) ?? [] };
  } catch (error) {
    log.error(`listing the models of the account ${name} failed`, error);
    return { modelsUnavailable: 'The models of this account could not be listed' };
  }
}
