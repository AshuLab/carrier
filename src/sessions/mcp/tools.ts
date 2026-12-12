import { agents } from './agents.ts';
import { capabilities } from './capabilities.ts';
import { delegateStart, delegateWait } from './delegate.ts';
import { history } from './history.ts';

/** Every tool of the sessions MCP: what the host serves, and what `../instructions.ts` has to name. */
export const mcpTools = [capabilities, history, agents, delegateStart, delegateWait];
