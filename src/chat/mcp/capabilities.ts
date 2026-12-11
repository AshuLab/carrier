import { z } from 'zod';
import { defineTool } from '../mcp.ts';

/** What the calling session is and what is around it: its own row and live options, and the verdicts of `health` on git and gh. The agents are `agents`'s. Nothing here says where a binary or a login lives. */
export const capabilities = defineTool({
  name: 'capabilities',
  description: 'The current chat session (id, agent, harness, folder, model, options) and whether git and gh are ready. The agents are listed by the agents tool.',
  access: 'readsAsSession',
  input: z.strictObject({}),
  handler: async (_args, { sessionId, sessions }) => {
    const { git, gh } = await sessions.health();
    return { session: sessions.snapshot(sessionId), environment: { git, gh } };
  },
});
