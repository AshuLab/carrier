import { z } from 'zod';
import { defineTool } from '../mcp.ts';

/** What the calling session is: its own row and live options. The agents are `agents`'s. Nothing here says where a binary or a login lives. */
export const capabilities = defineTool({
  name: 'capabilities',
  description: 'The current chat session (id, agent, harness, folder, model, options). The agents are listed by the agents tool.',
  access: 'readsAsSession',
  input: z.strictObject({}),
  handler: async (_args, { sessionId, sessions }) => {
    return { session: sessions.snapshot(sessionId) };
  },
});
