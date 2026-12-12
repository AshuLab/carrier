import { agents } from './agents.ts';
import { capabilities } from './capabilities.ts';
import { delegateCancel, delegateList, delegateStart, delegateWait } from './delegate.ts';
import { sessionRead } from './read.ts';
import { sessionCreate, sessionSend, sessionsList, sessionStop } from './sessions.ts';

/** Every tool of the sessions MCP: what the host serves, and what `../instructions.ts` has to name. */
export const mcpTools = [capabilities, sessionRead, agents, delegateStart, delegateWait, delegateList, delegateCancel, sessionsList, sessionCreate, sessionSend, sessionStop];
