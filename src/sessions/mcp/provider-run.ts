import { z } from 'zod';
import { defineTool, type ChildReport } from '../mcp.ts';
import { chatCaps } from '../transcript.ts';

const name = z.string().min(1).max(100);

/** What the tools answer of a run: the host's words for it are a child and its agent, the agent's are a run and its account. */
const runOf = ({ childId, agent, ...rest }: Pick<ChildReport, 'childId' | 'agent'> & Partial<ChildReport>) => ({ runId: childId, account: agent, ...rest });

/** Starts a provider run: a child session for another configured account. It needs the `act` capability, which a child never has ([ADR 0033](../../../docs/adr/sessions/0033-an-agent-delegates-to-another-agent-through-child-sessions-and-every-delegation-asks-the-person.md)). */
export const providerRunStart = defineTool({
  name: 'provider_run_start',
  description:
    'Starts a provider run for one of the accounts work can go to (see account_list) with the task as its first message, in this session\'s folder, and answers its runId at once without waiting for it to finish. ' +
    'Hand a task over only when the person asked for another account; it needs no approval of its own. The run takes one task and no message after it, and never has more permission than this session: it runs at the level its account is configured with, capped at this session\'s, and an account configured with no permission takes this session\'s level (account_list says which). ' +
    'Pass model and effort only when the person asked for them (account_list with models: true lists each account\'s). Pass requestId (up to 64 characters) so that a retry after a lost reply returns the same run. At most four runs of a session can be working or waiting for an approval at once. When a run ends, well or not, you are woken once with its answer, as a message from that run\'s agent, unless you were waiting for it with provider_run_wait.',
  access: 'actsAsSession',
  delegation: true,
  input: z.strictObject({ task: z.string().min(1).max(chatCaps.message), account: name, model: name.optional(), effort: name.optional(), requestId: z.string().min(1).max(64).optional() }),
  handler: async ({ account, ...args }, { sessionId, sessions }) => {
    const { childId } = await sessions.startChild(sessionId, { agent: account, ...args });
    return { runId: childId };
  },
});

/** Waits for the caller's runs and reads how each stands. The longest wait is under every MCP timeout found for Claude and Codex ([spec](../../../docs/specs/switch-and-delegate-between-agents.md)). */
export const providerRunWait = defineTool({
  name: 'provider_run_wait',
  description:
    'Waits for runs started with provider_run_start, up to timeoutMs (1000 to 45000, default 30000), and answers as soon as none of them is working; a run that waits for the person to approve something counts as stopped. ' +
    'Each run answers with its state: working, needs_approval (with waitingFor: the tool and command, or the question, of up to four things it waits for the person to approve, and more when there are others), done (with message, its last assistant text up to 4000 characters), error, usage_limit or interrupted. Call again while a run is working.',
  access: 'readsAsSession',
  input: z.strictObject({ runIds: z.array(z.string().max(100)).min(1).max(4), timeoutMs: z.int().min(1000).max(45000).optional() }),
  handler: async ({ runIds, timeoutMs = 30_000 }, { sessionId, sessions }) => ({ runs: (await sessions.waitChildren(sessionId, runIds, timeoutMs)).map(runOf) }),
});

export const providerRunList = defineTool({
  name: 'provider_run_list',
  description: 'Lists the runs this session started with provider_run_start, oldest first, each with its runId, account and state (as provider_run_wait names them). Use it when you no longer have their ids.',
  access: 'readsAsSession',
  input: z.strictObject({}),
  handler: (_args, { sessionId, sessions }) => ({ runs: sessions.listChildren(sessionId).map(runOf) }),
});

export const providerRunStop = defineTool({
  name: 'provider_run_stop',
  description: 'Cuts off a run started with provider_run_start and frees its place among the four. What it already changed stays. A run that had ended stays as it ended.',
  access: 'actsAsSession',
  input: z.strictObject({ runId: z.string().max(100) }),
  handler: async ({ runId }, { sessionId, sessions }) => runOf(await sessions.cancelChild(sessionId, runId)),
});
