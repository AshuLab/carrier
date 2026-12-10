import { z } from 'zod';
import { defineTool } from '../mcp.ts';

/** What the calling session is and what is around it: its own row and live options, and the configured agents. Nothing here says where a binary or a login lives. */
export const capabilities = defineTool({
  name: 'capabilities',
  description: 'The current chat session (id, agent, harness, folder, model, options), and the configured chat agents with whether each is found.',
  access: 'readsAsSession',
  input: z.strictObject({}),
  handler: async (_args, { sessionId, sessions }) => {
    return { session: sessions.snapshot(sessionId), agents: sessions.agents() };
  },
});
