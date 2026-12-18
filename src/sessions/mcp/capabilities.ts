import { z } from 'zod';
import { defineTool } from '../mcp.ts';

/** What the calling session is: its own row and live options. The accounts are `account_list`'s. Nothing here says where a binary or a login lives. */
export const capabilities = defineTool({
  name: 'capabilities',
  description: 'The current chat session (id, agent, harness, folder, model, options) and host, the name of the host it runs on, which is what the host of the other tools takes. The accounts are listed by the account_list tool.',
  access: 'readsAsSession',
  input: z.strictObject({}),
  handler: async (_args, { sessionId, sessions }) => {
    return { session: sessions.snapshot(sessionId), host: sessions.host };
  },
});
